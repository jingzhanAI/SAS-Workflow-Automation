"""Independent school statistics and fail-closed validation (Python 3.10+)."""
import csv
import hashlib
import json
import math
import statistics
import sys
from pathlib import Path

PINS = {
    "expected/ci_2026.csv": "e04aebc534df2122a6fb19e5ccefccb2384373662c004eeaf43c1537b3d5bf3c",
    "config/stat_tolerance.csv": "a831bfda339b75522a913c73d70cddd98f5556d678f1ad245aa91113d12f375a",
}
METRICS = ("n", "mean_score", "std_score", "intercept", "slope", "r_squared")


def trusted(root):
    for name, digest in PINS.items():
        text = (root / name).read_text(encoding="utf-8").strip()
        if hashlib.sha256(text.encode()).hexdigest() != digest:
            raise ValueError(f"Unapproved reference or tolerance: {name}")


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as file:
        reader = csv.DictReader(file)
        keys = [key.lower() for key in reader.fieldnames]
        if len(set(keys)) != len(keys):
            raise ValueError("Duplicate columns")
        return [{k.lower(): v for k, v in row.items()} for row in reader]


def number(value):
    x = float(value)
    if not math.isfinite(x):
        raise ValueError("Non-finite statistic")
    return x


def recompute(data):
    x = [number(r["avg_score"]) for r in data]
    y = [number(r["pass_rate"]) for r in data]
    if len(x) < 3 or len(set(x)) < 2 or len(set(y)) < 2:
        raise ValueError("Undefined regression or R squared")
    fit = statistics.linear_regression(x, y)
    return dict(zip(METRICS, (len(x), statistics.mean(x), statistics.stdev(x),
                              fit.intercept, fit.slope, statistics.correlation(x, y)**2)))


def validate(root, run, baseline):
    trusted(root)
    config, = rows(root / "config/stat_tolerance.csv")
    tol = number(config["absolute"])
    sas, = rows(run / "stat_sas.csv")
    if number(sas["tolerance"]) != tol:
        raise ValueError("SAS and Python tolerances differ")
    code = int(sas["sysinfo"])
    expected = {}
    if baseline:
        expected, = rows(root / "expected/ci_2026.csv")
    python = recompute(rows(run / "data.csv"))
    checks = []
    for key in METRICS:
        limit = 0 if key == "n" else tol
        value, independent = number(sas[key]), number(python[key])
        reference = number(expected[key]) if baseline else None
        delta = abs(value - independent)
        passed = delta <= limit
        if baseline:
            passed &= max(abs(value-reference), abs(independent-reference)) <= limit
        checks.append(dict(metric=key, sas=value, python=independent, expected=reference,
                           absolute_error=delta, tolerance=limit, passed=passed))
    return dict(sysinfo=code, checks=checks,
                passed=code == 0 and all(c["passed"] for c in checks))


def main():
    run = Path(sys.argv[1])
    baseline = sys.argv[2] == "yes"
    result = dict(schema_version="1.0", passed=False, run_id=run.name,
                  reference="ci_2026" if baseline else "sas_centered_sql")
    try:
        result["commit"] = json.loads((run / "run.json").read_text(encoding="utf-8-sig"))["commit"]
        result.update(validate(Path.cwd(), run, baseline))
    except (ValueError, KeyError, OSError, ArithmeticError, TypeError, AttributeError, csv.Error) as exc:
        result["error"] = str(exc)
    (run / "stat_result.json").write_text(json.dumps(result, indent=2, allow_nan=False), encoding="utf-8")
    print("Statistical gate", "PASS" if result["passed"] else "FAIL", result.get("error", ""),
          result["reference"], "SYSINFO", result.get("sysinfo", "unknown"))
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
