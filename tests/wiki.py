"""Offline CLI tests against an isolated SQLite file."""
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing

WIKI = Path(__file__).resolve().parents[1] / "skills/ssak-wiki/scripts/wiki"
EVENT = "event:orders/order.created"


class WikiTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.db = Path(temp.name) / "한 글 #%" / "wiki.sqlite"
        self.env = dict(os.environ, SSAK_WIKI_DB=str(self.db))

    def cli(self, *args, status=0):
        result = subprocess.run([sys.executable, str(WIKI), *args], env=self.env,
                                capture_output=True, encoding="utf-8")
        self.assertEqual(result.returncode, status, result.stderr)
        return result

    def save(self, key, *conditions, body="기본 사실", path="billing/src/reader.py"):
        flags = [arg for condition in conditions for arg in ("--when", *condition)]
        self.cli("put", key, "--fact", body, "--path", path, *flags)

    def lookup(self, name, *flags):
        result = self.cli("lookup", name, "--on", "change", *flags)
        return json.loads(result.stdout), json.loads(result.stderr or "null")

    def test_missing_db_and_unrelated_db(self):
        self.assertEqual(self.lookup("unknown"), ([], None))
        self.cli("put", "bad", "--fact", "invalid path", "--when", EVENT, "change",
                 "--path", "../outside", status=2)
        self.assertFalse(self.db.parent.exists())
        self.db.parent.mkdir()
        with closing(sqlite3.connect(self.db)) as db:
            db.execute("CREATE TABLE personal(x)")
        self.cli("aliases", EVENT, "example", status=2)
        self.cli("lookup", EVENT, "--on", "change", status=2)
        with closing(sqlite3.connect(self.db)) as db:
            self.assertEqual(db.execute("SELECT name FROM sqlite_master").fetchall(), [("personal",)])

    def test_replace_rules_and_paths_without_losing_other_consumers(self):
        self.save("billing/amount", (EVENT, "change:amount"), ("project:billing", "overview"))
        self.save("compat", (EVENT, "change"), (EVENT, "change:amount"), body="Replay v1")
        self.cli("aliases", EVENT, "주문 생성", "Created")
        expected = {"fact": "기본 사실", "paths": ["billing/src/reader.py"]}
        self.assertEqual(self.lookup(" 주문  생성 ", "--field", "amount")[0][0], expected)
        self.assertEqual(len(self.lookup("CREATED")[0]), 2)
        self.assertEqual(len(self.lookup("order.created", "--field", "items")[0]), 1)
        self.assertEqual(json.loads(self.cli("lookup", "Billing", "--on", "overview").stdout), [expected])
        self.save("billing/amount", (EVENT, "change:cents"), body="Use cents", path="billing/new.py")
        self.assertEqual(self.lookup(EVENT, "--field", "cents")[0][0],
                         {"fact": "Use cents", "paths": ["billing/new.py"]})
        self.assertEqual(len(self.lookup(EVENT, "--field", "amount")[0]), 1)
        self.assertEqual(json.loads(self.cli("lookup", "billing", "--on", "overview").stdout), [])
        self.cli("put", "billing/amount", "--fact", "bad", "--path", "../bad", "--when",
                 EVENT, "change", status=2)
        self.assertEqual(len(self.lookup(EVENT)[0]), 2)
        self.cli("remove", "billing/amount")
        self.assertEqual([r["fact"] for r in self.lookup("주문 생성")[0]], ["Replay v1"])

    def test_alias_collision_and_replacement(self):
        other = "event:other/order.created"
        for subject in (EVENT, other):
            self.save(subject, (subject, "change"))
            self.cli("aliases", subject, "shared")
        error = self.cli("lookup", "shared", "--on", "change", status=2)
        self.assertFalse(error.stdout)
        for subject in (EVENT, other):
            self.assertIn(subject, error.stderr)
            self.assertEqual(len(self.lookup(subject)[0]), 1)
        self.cli("aliases", other, "other-alias")
        self.assertEqual(len(self.lookup("shared")[0]), 1)
        self.cli("remove", other)
        self.assertEqual(len(self.lookup("order.created")[0]), 1)

    def test_session_serves_live_requests_and_releases_the_database(self):
        expected = {"name": "주문 생성", "on": "change", "field": "amount"}
        with subprocess.Popen([sys.executable, str(WIKI), "session"], env=self.env,
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              encoding="utf-8") as process, ThreadPoolExecutor(max_workers=1) as reader:
            def ask(line):
                process.stdin.write(line + "\n")
                process.stdin.flush()
                return json.loads(reader.submit(process.stdout.readline).result(timeout=10))

            try:
                request = json.dumps(expected, ensure_ascii=False)
                self.assertEqual(ask(request), {"facts": []})
                self.assertFalse(self.db.exists())
                self.save("billing", (EVENT, "change:amount"), body="Before")
                self.cli("aliases", EVENT, "주문 생성")
                self.assertEqual(ask(request)["facts"], self.lookup("주문 생성", "--field", "amount")[0])
                for bad in ("{", '{"command":"remove"}', '[]', '{"name":1,"on":"change"}'):
                    self.assertIn("error", ask(bad))
                self.save("billing", (EVENT, "change:amount"), body="After")
                self.assertEqual(ask(request)["facts"][0]["fact"], "After")
                self.cli("remove", "billing")
                self.assertEqual(ask(request), {"facts": []})
                process.stdin.write("\n")
                process.stdin.flush()
                self.assertEqual(process.wait(timeout=10), 0)
            finally:
                if process.poll() is None:
                    process.kill()

    def test_page_limits_and_read_only_lookup(self):
        for i in range(12):
            self.save(str(i), (EVENT, "change"), body=str(i))
        self.save("large", (EVENT, "change"), body="한" * 2330)
        self.cli("put", "large", "--when", EVENT, "change", "--path", "p/f",
                 "--fact", "한" * 2400, status=2)
        original = self.db.read_bytes()
        cursor = []
        found = []
        for expected_remaining in (7, 1, 0):
            result = self.cli("lookup", EVENT, "--on", "change", *cursor)
            self.assertLessEqual(len(result.stdout.rstrip("\n")), 2400)
            rows = json.loads(result.stdout)
            self.assertLessEqual(len(rows), 6)
            found.extend(r["fact"] for r in rows)
            if expected_remaining:
                meta = json.loads(result.stderr)
                self.assertEqual(meta["remaining"], expected_remaining)
                cursor = ["--after", str(meta["next_after"])]
            else:
                self.assertEqual(result.stderr, "")
        self.assertEqual(found, [str(i) for i in range(12)] + ["한" * 2330])
        self.assertEqual(original, self.db.read_bytes())
        self.assertEqual(list(self.db.parent.iterdir()), [self.db])
        self.save("second-large", (EVENT, "change"), body="나" * 2000)
        rows, meta = self.lookup(EVENT, *cursor)
        self.assertEqual(len(rows), 1)
        self.assertEqual(meta["remaining"], 1)
        offset = int(cursor[1])
        requests = [dict(name=EVENT, on="change", after=value) for value in (offset, meta["next_after"])]
        replies = subprocess.run([sys.executable, str(WIKI), "session"], env=self.env,
                                 input="".join(json.dumps(q) + "\n" for q in requests),
                                 capture_output=True, encoding="utf-8", check=True, timeout=20)
        self.assertEqual([json.loads(line) for line in replies.stdout.splitlines()],
                         [{"facts": rows, "page": meta}, {"facts": [{"fact": "나" * 2000,
                                                                    "paths": ["billing/src/reader.py"]}]}])


if __name__ == "__main__":
    unittest.main()
