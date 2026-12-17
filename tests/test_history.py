import copy
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "ci"))
import history as h


class History(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.db = h.open_db(Path(tmp.name) / "study.sqlite")
        self.addCleanup(self.db.close)
        self.samples = h.read(h.HERE / "baseline.json")
        for sample in self.samples:
            h.record(self.db, sample)

    def test_repeated(self):
        h.record(self.db, self.samples[0])
        self.assertEqual(self.db.execute("select count(*) from runs").fetchone()[0], 4)
        for _ in range(2):
            for study in h.read(h.HERE / "costs.json"):
                h.cost(self.db, study)
        self.assertEqual(self.db.execute("select count(*) from usage").fetchone()[0], 4)

    def test_perf_and_runner_isolation(self):
        for key in ("slow", "incompatible"):
            sample = copy.deepcopy(self.samples[-1])
            sample["run"][0] = key
            sample["run"][2] = "2027-01-01"
            sample["timings"] = {"sql": 0.40}
            if key == "incompatible":
                sample["run"][5] = "another machine"
            h.record(self.db, sample)
        self.assertEqual(self.db.execute("select id from alerts where item='sql'").fetchall(), [("slow",)])

    def test_anomaly(self):
        dq = dict(commit="sha", gate="blocked", critical=1, warning=0, missing_checks=["distinct"],
                  observed=1, required=2, checks=[dict(severity="critical", check_name="bad_score",
                  actual=1, expected=0, status="FAIL")])
        h.record(self.db, h.snapshot("bad", "sha", "ci", "failure", "host", dq))
        self.assertEqual({r[0] for r in self.db.execute("select item from alerts where id='bad'")},
                         {"bad_score", "coverage", "gate", "ci"})
        with self.assertRaises(ValueError):
            h.snapshot("bad", "other", "ci", "failure", "host", dq)

    def test_missing_bundle(self):
        event = h.snapshot("bad", "sha", "production", "failure", "host", None)
        self.assertIn("bundle", event["events"])

    def test_export(self):
        folder = Path(self.db.execute("pragma database_list").fetchone()[2]).parent
        h.export(self.db, folder)
        self.assertEqual(len(h.read(folder / "history.json")["timings"]), 24)
        self.assertNotIn("__HISTORY__", (folder / "dashboard.html").read_text(encoding="utf8"))
