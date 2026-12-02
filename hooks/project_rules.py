"""Read project rules from the Git tree explicitly trusted in this clone."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys


def named_paths(prompt):
    # Quoted paths may contain spaces. Skip prose tokens without a file suffix or slash.
    tokens = re.findall(r"""`([^`\n]+)`|\"([^\"\n]+)\"|'([^'\n]+)'|([^\s\"'`]+)""", prompt)
    for group in tokens:
        token = next(item for item in group if item).rstrip(",;:.)]")
        if '/' in token or '\\' in token or Path(token).suffix:
            yield token


def git(cwd, *args):
    return subprocess.check_output(
        ["git", "--no-replace-objects", "-C", str(cwd), *args],
        stderr=subprocess.DEVNULL,
    )


def trusted_tree(cwd):
    try:
        tree = git(cwd, "config", "--local", "--no-includes", "--get", "ssak.rulesTree").decode().strip()
    except subprocess.CalledProcessError:
        return None
    if not re.fullmatch(r"([0-9a-f]{40}|[0-9a-f]{64})", tree):
        raise ValueError("ssak.rulesTree must contain the full reviewed rules tree ID")
    return tree


def load_rules(cwd, tree):
    import yaml

    for record in git(cwd, "ls-tree", "-rz", tree).split(b"\0"):
        if not record:
            continue
        header, name = record.split(b"\t", 1)
        mode, _, oid = header.split()
        if mode not in (b"100644", b"100755") or not name.endswith(b".md"):
            continue
        body = git(cwd, "cat-file", "blob", oid.decode()).decode("utf-8-sig").replace("\r\n", "\n")
        front = re.match(r"\A---[ \t]*\n(.*?)^---[ \t]*(?:\n|$)", body, re.S | re.M)
        paths = []
        if front:
            meta = yaml.safe_load(front[1]) or {}
            paths = meta.get("paths", [])
            if isinstance(paths, str):
                paths = re.split(r",(?![^{}]*\})", paths)
            if not isinstance(paths, list) or not all(isinstance(p, str) for p in paths):
                raise ValueError("invalid paths in " + os.fsdecode(name))
            paths = [p.strip() for p in paths]
            body = body[front.end():]
        yield os.fsdecode(name), paths, body.strip()


def project_context(cwd, tree, targets, lookup):
    from wcmatch import glob

    root = Path(os.fsdecode(git(cwd, "rev-parse", "--show-toplevel")).strip()).resolve()
    logical_cwd = Path(cwd)
    physical_cwd = logical_cwd.resolve()
    relative = []
    covered = set()
    for target in targets:
        if target.startswith(("//", "\\\\")) or "://" in target:
            continue
        path = Path(os.path.abspath(logical_cwd / target))
        if path.is_relative_to(logical_cwd):
            path = physical_cwd / path.relative_to(logical_cwd)
        elif not Path(target).is_absolute():
            path = Path(os.path.abspath(physical_cwd / target))
        if path.is_relative_to(root):
            relative.append(path.relative_to(root).as_posix())
    parts = []
    scoped = False
    for name, patterns, body in load_rules(cwd, tree):
        scoped |= bool(patterns)
        flags = glob.GLOBSTAR | glob.BRACE | glob.DOTMATCH | glob.FORCEUNIX
        matches = [path for path in relative if patterns and glob.globmatch(path, patterns, flags=flags)]
        covered.update(matches)
        if matches or (not patterns and not lookup):
            scope = ', '.join(matches) if matches else 'project'
            parts.append(f"[.claude/rules/{name} | {scope}]\n{body}")
    if scoped and not lookup:
        interpreter = "python" if os.name == "nt" else "python3"
        if covered:
            parts.append("Rules already resolved for: " + ", ".join(sorted(covered)))
        parts.append(f'For any other target, before composing the first edit to each file, including a new file, '
                     f'run the installed project rule reader from the target workspace and use its output. '
                     f'Pass all intended target paths as separate arguments. Command: '
                     f'{interpreter} -I "{Path(__file__).resolve()}" --paths FILE ...')
    return "\n\n".join(parts)


def main():
    if sys.argv[1:2] == ["--paths"]:
        tree = trusted_tree(Path.cwd())
        if tree:
            print(project_context(Path.cwd(), tree, sys.argv[2:], True))
        return
    event = json.load(sys.stdin.buffer)
    agy = event.get("hookEventName") == "PreInvocation"
    if agy and event.get("invocationNum") != 0:
        print("{}")
        return
    cwd = event["cwd"]
    tree = trusted_tree(cwd)
    prompt = event.get("lastUserInput" if agy else "prompt", "")
    message = project_context(cwd, tree, named_paths(prompt), False) if tree else ""
    if not message:
        print("{}")
    elif agy:
        print(json.dumps({"injectSteps": [{"userMessage": message}]}))
    else:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit",
                                                  "additionalContext": message}}))


if __name__ == "__main__":
    main()
