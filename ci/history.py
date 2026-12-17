"""Persistent aggregate history for trusted SAS main runs and release smoke tests."""
import argparse
import datetime as dt
import json
import math
import os
from pathlib import Path
import sqlite3
from statistics import median
import uuid

HERE = Path(__file__).resolve().parent
METHODS = ("sql", "hash", "merge", "indexed", "filter_yes", "parallel")
DDL = """
CREATE TABLE IF NOT EXISTS runs(
 id TEXT PRIMARY KEY, sha TEXT NOT NULL, stamp TEXT NOT NULL, stage TEXT NOT NULL,
 status TEXT, cohort TEXT, required INTEGER, observed INTEGER, gate TEXT, agent TEXT);
CREATE TABLE IF NOT EXISTS timings(
 id TEXT REFERENCES runs, method TEXT, seconds REAL, baseline REAL, PRIMARY KEY(id,method));
CREATE TABLE IF NOT EXISTS alerts(
 id TEXT REFERENCES runs, kind TEXT, item TEXT, detail TEXT, PRIMARY KEY(id,kind,item));
CREATE TABLE IF NOT EXISTS evaluations(
 version TEXT PRIMARY KEY, suite TEXT, cases INTEGER, recovered INTEGER,
 wrong INTEGER, latency REAL, note TEXT);
CREATE TABLE IF NOT EXISTS usage(
 version TEXT REFERENCES evaluations, role TEXT, model TEXT, calls INTEGER, retries INTEGER,
 input INTEGER, output INTEGER, cache_write INTEGER, cache_read INTEGER, usd REAL, seconds REAL,
 PRIMARY KEY(version,role,model));
"""


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def open_db(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(path, timeout=30)
    db.execute("pragma foreign_keys=ON")
    db.executescript(DDL)
    return db


def cost(db, result):
    v = result["version"]
    db.execute("INSERT OR IGNORE INTO evaluations VALUES(?,?,?,?,?,?,?)",
               (v, result["suite"], result["n"], result["recovered"], result["wrong"],
                result["median_batch"], result["note"]))
    for row in result["roles"]:
        db.execute("INSERT OR IGNORE INTO usage VALUES(?,?,?,?,?,?,?,?,?,?,?)",
                   (v, *[row[k] for k in ("role", "model", "calls", "retries", "input",
                                          "output", "cache_write", "cache_read", "usd", "seconds")]))


def snapshot(key, sha, stage, status, runner, dq, bench=None, agent=""):
    if any(x is not None and x["commit"] != sha for x in (bench, dq)):
        raise ValueError("Cross-commit evidence")
    timings, cohort = {}, ""
    stamp = dt.datetime.now(dt.timezone.utc).isoformat()
    if bench:
        if bench["exact_comparisons"] != 11 * bench["rounds"] or bench["rounds"] < 4:
            raise ValueError("Incomplete performance run")
        stamp = bench["utc"]
        cohort = json.dumps([runner, bench["sas"], bench["logical_cpus"], bench["cohort"]["rows"],
                             bench["seed"], bench["rounds"], bench["config_sha256"]])
        for m in METHODS:
            seconds = bench["median_seconds"][m]
            if not math.isfinite(seconds) or seconds <= 0:
                raise ValueError("Bad benchmark")
            timings[m] = seconds
    events = {}
    if not dq:
        events["bundle"] = "No current quality evidence"
        dq = {}
    else:
        for c in dq["checks"]:
            if c["severity"] in ("critical", "warning") or c["status"] != "PASS":
                events[c["check_name"]] = f"{c['severity']} observed {c['actual']} expected {c['expected']}"
        missing = dq["missing_checks"]
        if missing or dq["required"] != dq["observed"] or dq["observed"] != len(dq["checks"]):
            events["coverage"] = f"{dq['observed']}/{dq['required']} checks. Missing: " + ", ".join(missing)
        if dq["gate"] != "passed" or dq["critical"] or dq["warning"]:
            events["gate"] = f"{dq['gate']}, {dq['critical']} critical, {dq['warning']} warning"
    return dict(run=[key, sha, stamp, stage, status, cohort, dq.get("required"), dq.get("observed"),
                     dq.get("gate", "unknown"), agent], events=events, timings=timings)


def record(db, data):
    key, sha, stamp, stage, status, cohort, *_ = data["run"]
    if not db.execute("INSERT OR IGNORE INTO runs VALUES(?,?,?,?,?,?,?,?,?,?)", data["run"]).rowcount:
        if db.execute("SELECT sha FROM runs WHERE id=?", (key,)).fetchone()[0] != sha:
            raise ValueError("Run ID collision")
        return
    def alert(kind, name, detail):
        db.execute("INSERT INTO alerts VALUES(?,?,?,?)", (key, kind, name, detail))
    for item, detail in data["events"].items():
        alert("quality", item, detail)
    if status != "success":
        alert("pipeline", stage, status)
    for method, seconds in data["timings"].items():
        previous = [x[0] for x in db.execute("""
            SELECT seconds FROM timings JOIN runs USING(id)
            WHERE cohort=? AND method=? AND stamp<? AND status='success' AND stage='ci'
            ORDER BY stamp DESC LIMIT 5""", (cohort, method, stamp))]
        base = median(previous) if len(previous) >= 3 else None
        db.execute("INSERT INTO timings VALUES(?,?,?,?)", (key, method, seconds, base))
        if base and seconds >= base*1.25 and seconds-base >= .05:
            alert("performance", method, f"{seconds:.3f}s vs {base:.3f}s (+{seconds/base-1:.1%})")


def export(db, folder):
    folder.mkdir(exist_ok=True, parents=True)
    db.row_factory = sqlite3.Row
    tables = {t: [dict(r) for r in db.execute(f"SELECT * FROM {t} ORDER BY rowid")]
              for t in ("runs", "timings", "alerts", "evaluations", "usage")}
    db.row_factory = None
    template = (HERE / "trends.html").read_text(encoding="utf8")
    text = json.dumps(tables, allow_nan=False).replace("<", "\\u003c")
    for name, body in [("history.json", text), ("dashboard.html", template.replace("__HISTORY__", text))]:
        tmp = folder / (uuid.uuid4().hex + ".tmp")
        tmp.write_text(body, encoding="utf8")
        tmp.replace(folder / name)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("stage", choices=["ci", "production", "init"])
    p.add_argument("--home", type=Path)
    p.add_argument("--out", type=Path, default=Path("ci_out/history"))
    p.add_argument("--status", default="success")
    p.add_argument("--agent", default="")
    p.add_argument("--usage", type=Path)
    args = p.parse_args()
    home = args.home or Path(os.getenv("PROD_DIR") or r"C:\sas_prod") / "monitoring"
    db = open_db(home / "history.sqlite")
    key = None
    with db:
        for sample in read(HERE / "baseline.json"):
            record(db, sample)
        for result in read(HERE / "costs.json"):
            cost(db, result)
        if args.usage:
            cost(db, read(args.usage))
        if args.stage != "init":
            sha = os.environ["GITHUB_SHA"]
            key = f"{os.environ['GITHUB_RUN_ID']}.{os.environ['GITHUB_RUN_ATTEMPT']}.{args.stage}"
            root = Path("ci_out")
            bench = None
            if args.stage == "ci":
                paths = list((root / "benchmark").glob("*/benchmark.json"))
                if len(paths) == 1:
                    bench = read(paths[0])
                job = os.environ["PRIMARY_JOB"]
            else:
                prod = home.parent
                if args.status == "success" and (prod / "CURRENT.txt").read_text().strip() != sha[:7]:
                    raise ValueError("Unexpected production pointer")
                release = prod / "releases" / sha[:7]
                if not release.exists():
                    release = release.with_name(sha[:7] + "-FAILED")
                root = release / "ci_out"
                job = os.environ["SMOKE_JOB"]
            path = root / "education" / "2026" / job / "dq_result.json"
            quality = read(path) if path.exists() else None
            if quality and quality["run_id"] != job:
                raise ValueError("Unexpected job ID")
            record(db, snapshot(key, sha, args.stage, args.status, os.environ["RUNNER_NAME"],
                                quality, bench, args.agent))
    export(db, home)
    export(db, args.out)
    with sqlite3.connect(args.out / "history.sqlite") as copy:
        db.backup(copy)
    if key:
        for kind, name, detail in db.execute("SELECT kind,item,detail FROM alerts WHERE id=?", (key,)):
            print(f"::warning title=SAS {kind}::{name} {detail}".replace("\n", " ").replace("\r", " "))
        if args.status == "success" and (not quality or quality["gate"] != "passed"
                                        or (args.stage == "ci" and not bench)):
            raise ValueError("Required monitoring evidence missing")
    db.close()


if __name__ == "__main__":
    main()
