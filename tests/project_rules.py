"""Exercise both packaged prompt hooks against the same offline Git fixture."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

PLUGIN = Path(__file__).resolve().parents[1]
READER = PLUGIN / "hooks/project_rules.py"


class ProjectRules(unittest.TestCase):
    def test_first_prompt_and_discovered_targets(self):
        with tempfile.TemporaryDirectory() as temp:
            self.root = Path(temp)
            self.run_git("init", "-q")
            rules = self.root / ".claude/rules"
            (rules / "nested").mkdir(parents=True)
            (rules / "global.md").write_text("GLOBAL")
            scoped = rules / "nested/style.md"
            scoped.write_text("---\npaths: ['src/**/*.{ts,tsx}']\n---\nMATCH")
            (rules / "other.md").write_text("---\npaths: 'docs/**'\n---\nUNRELATED")
            self.run_git("add", ".claude")
            tree = self.run_git("write-tree").strip()
            pinned = self.run_git("rev-parse", tree + ":.claude/rules").strip()
            prompt = 'Create "src/new file.tsx"'
            codex = dict(cwd=temp, hook_event_name="UserPromptSubmit", prompt=prompt)
            agy = dict(cwd=temp, hookEventName="PreInvocation", invocationNum=0, lastUserInput=prompt)
            self.assertEqual(self.hook(codex), {})
            self.run_git("config", "--local", "ssak.rulesTree", pinned)
            scoped.write_text("UNTRUSTED_BRANCH")
            for message in [self.hook(codex)["hookSpecificOutput"]["additionalContext"],
                            self.hook(agy)["injectSteps"][0]["userMessage"]]:
                self.assertIn("GLOBAL", message)
                self.assertIn("MATCH", message)
                self.assertNotIn("UNRELATED", message)
                self.assertNotIn("UNTRUSTED_BRANCH", message)
                self.assertIn("--paths", message)
            self.assertEqual(self.hook(dict(agy, invocationNum=1)), {})
            output = subprocess.check_output([sys.executable, "-I", READER, "--paths", "docs/new.md"],
                                             cwd=temp, text=True)
            self.assertIn("UNRELATED", output)
            self.assertNotIn("MATCH", output)

    def run_git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True)

    def hook(self, event):
        return json.loads(subprocess.check_output([sys.executable, "-I", READER], cwd=self.root,
                                                  input=json.dumps(event), text=True))


if __name__ == "__main__":
    unittest.main()
