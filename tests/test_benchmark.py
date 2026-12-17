"""No SAS or network needed. Malformed measurement evidence must fail closed."""
from unittest import TestCase

from benchmark.run import CHECKS, TIMES, parse


class BenchmarkEvidence(TestCase):
    def setUp(self):
        lines = ["BENCH_COUNTS 1000000 1000000 1075 50 40 15 75", "BENCH_HITS 619"]
        lines += ["INFO: Index district selected for WHERE clause optimization."] * 5
        lines += [f"BENCH_TIME 1 {key} 0.123" for key in TIMES]
        lines += [f"BENCH_CHECK 1 {key} 0" for key in CHECKS]
        self.log = "\n".join(lines)

    def test_valid(self):
        data, cohort = parse(self.log, 1000000, 1)
        self.assertEqual(data[1]["hash"], 0.123)
        self.assertEqual(cohort["tested"], 75)

    def test_nonzero_compare(self):
        with self.assertRaises(ValueError):
            parse(self.log.replace("hash 0\n", "hash 4096\n"), 1000000, 1)

    def test_invalid_counts(self):
        for replacement in ("15 74", "55 35"):
            with self.assertRaises(ValueError):
                parse(self.log.replace("15 75", replacement), 1000000, 1)

    def test_missing_or_extra_round(self):
        with self.assertRaises(ValueError):
            parse(self.log, 1000000, 2)
        with self.assertRaises(ValueError):
            parse(self.log + "\nBENCH_TIME 1 hash 0.5", 1000000, 1)

    def test_unverified_index(self):
        with self.assertRaises(ValueError):
            parse(self.log.replace("selected", "ignored"), 1000000, 1)

    def test_nonfinite(self):
        with self.assertRaises(ValueError):
            parse(self.log.replace("0.123", "NaN"), 1000000, 1)
