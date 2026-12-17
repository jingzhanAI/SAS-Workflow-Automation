"""Exercise crash windows with temporary files and the production SQLite ledger."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from ci import recovery as rec


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        for ctx in [patch.object(rec, "OUT", Path(temp.name)), redirect_stdout(StringIO())]:
            ctx.__enter__()
            self.addCleanup(ctx.__exit__, None, None, None)

    def sealed(self, key, previous=""):
        ledger = rec.Ledger(key * 32, 2026)
        self.addCleanup(ledger.db.close)
        ledger.db.execute("INSERT INTO jobs VALUES(?,?,?,?,?,?,1,NULL)",
                          (ledger.job, 2026, "signature", previous, "running", "sas"))
        ledger.root.mkdir(parents=True)
        for step in rec.STEPS:
            for item in rec.FILES[step]:
                path = ledger.root / item
                path.parent.mkdir(exist_ok=True)
                path.write_text("sample")
            ledger.checkpoint(step)
        return ledger

    def test_resume_after_pointer_replace(self):
        ledger = self.sealed("a")
        rec.atomic(ledger.year / "LATEST.txt", ledger.job)
        ledger.verify()
        ledger.publish()
        self.assertEqual(ledger.row()["status"], "published")

    def test_stale_publication_refused(self):
        job = self.sealed("b")
        rec.atomic(job.year / "LATEST.txt", "c" * 32)
        with self.assertRaises(ValueError):
            job.publish()
        self.assertEqual(rec.current(job.year), "c" * 32)

    def test_corrupt_rollback_target_refused(self):
        old = self.sealed("a")
        old.publish()
        new = self.sealed("b", old.job)
        new.publish()
        (old.root / "data.csv").write_text("changed")
        with self.assertRaises(ValueError):
            new.rollback()
        self.assertEqual(rec.current(new.year), new.job)

    def test_resume_rollback_after_pointer_replace(self):
        old = self.sealed("a")
        old.publish()
        new = self.sealed("b", old.job)
        new.publish()
        new.event("rollback_started", old.job, "reverting")
        rec.atomic(new.year / "LATEST.txt", old.job)
        new.rollback()
        self.assertEqual(new.row()["status"], "rolled_back")

    def test_incomplete_manifest(self):
        ledger = self.sealed("a")
        ledger.db.execute("DELETE FROM checkpoints WHERE step='statistics'")
        with self.assertRaises(ValueError):
            ledger.verify()
