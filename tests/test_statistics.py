"""Exercise both validation paths without SAS or a live service."""
import shutil
import tempfile
import unittest
from pathlib import Path

from ci.stat_validate import PINS, number, recompute, rows, trusted, validate

ROOT = Path(__file__).resolve().parents[1]


class StatisticalGate(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.run = Path(temporary.name)
        for name in PINS:
            (self.run / name).parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT / name, self.run / name)
        shutil.copyfile(ROOT / "data/sample/school_year_2026.csv", self.run / "data.csv")
        self.actual = rows(ROOT / "expected/ci_2026.csv")[0]
        self.actual.update(sysinfo="0", tolerance="1e-8")

    def gate(self, baseline=True):
        (self.run / "stat_sas.csv").write_text(
            ",".join(self.actual) + "\n" + ",".join(self.actual.values()) + "\n")
        return validate(self.run, self.run, baseline)["passed"]

    def test_reference_and_recomputation(self):
        self.assertTrue(self.gate())
        self.assertTrue(self.gate(False))

    def test_absolute_tolerance(self):
        self.actual["slope"] = "0.03334003724558549"
        self.assertTrue(self.gate())
        self.actual["slope"] = "0.03334005224558549"
        self.assertFalse(self.gate())
        self.assertFalse(self.gate(False))

    def test_count_exact(self):
        self.actual["n"] = "50.000000001"
        self.assertFalse(self.gate())

    def test_compare_return_code(self):
        self.actual["sysinfo"] = "32"
        self.assertFalse(self.gate())

    def test_tamper_protection(self):
        for name in PINS:
            path = self.run / name
            path.write_text("changed")
            with self.assertRaises(ValueError):
                trusted(self.run)
            shutil.copyfile(ROOT / name, path)

    def test_nonfinite(self):
        for value in ("nan", "-Inf", ".", ""):
            with self.assertRaises(ValueError):
                number(value)

    def test_singular_model(self):
        with self.assertRaises(ValueError):
            recompute([dict(avg_score=60, pass_rate=0.1)] * 5)

    def test_mismatched_tolerance(self):
        self.actual["tolerance"] = "0.1"
        with self.assertRaises(ValueError):
            self.gate()
