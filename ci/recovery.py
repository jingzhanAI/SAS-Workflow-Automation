"""Local job ledger. One writer per workspace, immutable completed snapshots."""
from contextlib import contextmanager
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import time
import uuid

CI = Path(__file__).resolve().parent
OUT = Path.cwd() / "ci_out"
STEPS = ("sas", "statistics", "reports", "publish")
FILES = {
    "sas": ("run.json", "sas.log", "data.csv", "checks.csv", "dq_report.csv",
            "admissions.csv", "stat_sas.csv", "policies.csv", "fact_totals.csv", "school_history.csv",
            "raw", "stage", "mart", "dw"),
    "statistics": ("stat_result.json",),
    "reports": ("reports/executive.pdf", "reports/dashboard.html", "reports/performance.xlsx"),
    "publish": ("agents", "dq_result.json", "summary.txt", "junit.xml"),
}


def digest(paths):
    h = hashlib.sha256()
    for p in paths:
        entries = sorted(p.rglob("*")) if p.is_dir() else [p]
        files = [f for f in entries if f.is_file()]
        if not files:
            raise ValueError(f"Empty checkpoint input: {p.name}")
        for f in files:
            h.update(str(f.relative_to(p.parent)).encode() + b"\0")
            part = hashlib.sha256()
            with f.open("rb") as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    part.update(chunk)
            h.update(part.digest())
    return h.hexdigest()


def fingerprint(settings):
    paths = [Path(n) for n in ("config", "expected", "macros", "src", "reports", "main.sas")]
    paths += sorted(Path.cwd().glob("[0-9][0-9]_*.sas"))
    paths += sorted(p for p in CI.iterdir() if p.suffix in (".py", ".ps1", ".html", ".txt"))
    if settings["SourceLibrary"]:
        paths.append(Path(settings["SourceLibrary"]))
    if settings["PreviousRun"]:
        paths.append(Path(settings["PreviousRun"]) / "dw")
    identity = [settings, digest(paths), os.getenv("GITHUB_SHA"), os.getenv("FAIL_ON_WARNING")]
    return hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()


@contextmanager
def exclusive():
    import msvcrt
    OUT.mkdir(exist_ok=True)
    with (OUT / "writer.lock").open("a+b") as lock:
        lock.seek(0)
        msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        yield


def atomic(path, value):
    tmp = path.with_name(uuid.uuid4().hex + ".tmp")
    with tmp.open("x", encoding="utf-8") as f:
        f.write(value)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def current(year):
    pointer = year / "LATEST.txt"
    value = pointer.read_text().strip() if pointer.exists() else ""
    if value and not re.fullmatch("[a-f0-9]{32}", value):
        raise ValueError("Invalid annual pointer")
    return value


class Ledger:
    def __init__(self, job, year):
        if not re.fullmatch("[a-f0-9]{32}", job) or not 2000 <= int(year) <= 2100:
            raise ValueError("Invalid recovery key")
        self.job = job
        self.year = OUT / "education" / str(int(year))
        self.root = self.year / job
        self.db = sqlite3.connect(OUT / "control.sqlite")
        self.db.row_factory = sqlite3.Row
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS jobs(
              job_id TEXT PRIMARY KEY, year INTEGER, signature TEXT, previous TEXT,
              status TEXT, step TEXT, attempt INTEGER, updated TEXT);
            CREATE TABLE IF NOT EXISTS checkpoints(
              job_id TEXT, step TEXT, sha256 TEXT, created TEXT, PRIMARY KEY(job_id,step));
            CREATE TABLE IF NOT EXISTS audit(
              seq INTEGER PRIMARY KEY, utc TEXT, job_id TEXT, step TEXT, attempt INTEGER,
              event TEXT, detail TEXT);
        """)

    def row(self):
        return self.db.execute("SELECT * FROM jobs WHERE job_id=?", (self.job,)).fetchone()

    def event(self, action, detail="", status=None, step=None):
        r = self.row()
        now = datetime.now(timezone.utc).isoformat()
        self.db.execute("INSERT INTO audit VALUES(NULL,?,?,?,?,?,?)",
                        (now, self.job, r["step"], r["attempt"], action, detail))
        self.db.execute("UPDATE jobs SET status=?,step=?,updated=? WHERE job_id=?",
                        (status or r["status"], step or r["step"], now, self.job))
        self.db.commit()
        print(f'{self.job} {r["step"]} {action} {detail}', flush=True)

    def checksum(self, step):
        return digest([self.root / p for p in FILES[step]])

    def verify(self):
        entries = self.db.execute("SELECT step,sha256 FROM checkpoints WHERE job_id=?", (self.job,))
        saved = dict(entries)
        r = self.row()
        count = 4 if r["status"] in ("published", "rolled_back", "committing", "reverting") else STEPS.index(r["step"])
        if set(saved) != set(STEPS[:count]) or any(self.checksum(k) != v for k, v in saved.items()):
            raise ValueError("Checkpoint mismatch. Start a fresh job.")

    def checkpoint(self, step):
        r = self.row()
        if r["status"] != "running" or r["step"] != step:
            raise ValueError("Unexpected step transition")
        sha = self.checksum(step)
        self.db.execute("INSERT INTO checkpoints VALUES(?,?,?,?)",
                        (self.job, step, sha, datetime.now(timezone.utc).isoformat()))
        if step == "publish":
            self.event("sealed", sha, "committing")
        else:
            nxt = STEPS[STEPS.index(step)+1]
            self.event("checkpoint", sha, "running", nxt)
            self.event("started")

    def publish(self):
        r = self.row()
        if r["status"] != "committing" or current(self.year) not in (r["previous"], self.job):
            raise ValueError("Annual pointer advanced. Refusing stale publication.")
        if r["previous"]:
            atomic(self.root / "previous-run.txt", r["previous"])
        atomic(self.root / "warehouse.ready", self.job)
        atomic(self.year / "LATEST.txt", self.job)
        self.event("published", r["previous"], "published")

    def rollback(self):
        r = self.row()
        if r["status"] == "rolled_back":
            self.event("rollback_noop")
            return
        if r["status"] not in ("published", "reverting") or not r["previous"]:
            raise ValueError("No previous published job")
        allowed = [self.job] if r["status"] == "published" else [self.job, r["previous"]]
        if current(self.year) not in allowed:
            raise ValueError("Refusing stale rollback")
        prior = Ledger(r["previous"], r["year"])
        try:
            previous = prior.row()
            if not previous or previous["year"] != r["year"] or previous["status"] != "published":
                raise ValueError("Rollback requires a successful Phase 8 predecessor")
            prior.verify()
            if (prior.root / "warehouse.ready").read_text().strip() != prior.job:
                raise ValueError("Invalid rollback marker")
        finally:
            prior.db.close()
        self.event("rollback_started", prior.job, "reverting")
        atomic(self.year / "LATEST.txt", prior.job)
        self.event("rolled_back", prior.job, "rolled_back")

    def archive(self, step):
        # Preserve previous evidence without deleting any output.
        paths = {"sas": [self.root], "statistics": [self.root / "stat_result.json"],
                 "reports": [self.root / p for p in ("draft","reports","sasuser","reports.log","metrics.csv")],
                 "publish": []}[step]
        if step != "sas":
            paths += [self.root / p for p in FILES["publish"]]
        dest = OUT / "history" / self.job / str(self.row()["attempt"])
        for path in paths:
            if path.exists():
                dest.mkdir(parents=True, exist_ok=True)
                path.rename(dest / path.name)

    def execute(self, settings, retries, inject):
        signature = fingerprint(settings)
        r = self.row()
        if not r:
            if self.root.exists():
                raise ValueError("Untracked snapshot already exists")
            self.db.execute("INSERT INTO jobs VALUES(?,?,?,?,?,?,0,NULL)",
                            (self.job, settings["Year"], signature, current(self.year), "new", "sas"))
            self.event("created")
        elif r["signature"] != signature:
            raise ValueError("Job configuration, input or code changed. Use a new JobId.")
        elif r["status"] in ("rolled_back","reverting"):
            raise ValueError("Cannot restart a reverted job")
        self.verify()
        if self.row()["status"] == "published":
            if (self.root / "warehouse.ready").read_text().strip() != self.job:
                raise ValueError("Invalid publication marker")
            self.event("duplicate_noop")
            return 0
        if self.row()["status"] == "committing":
            self.publish()
            return 0
        if current(self.year) != self.row()["previous"]:
            raise ValueError("A newer snapshot was published. Start a new job.")
        if self.row()["status"] == "running":
            self.event("interrupted", status="failed")

        command = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
                   "-File", str(CI / "batch.ps1")]
        for name, value in settings.items():
            if value:
                command.append("-" + name)
                if not isinstance(value, bool):
                    command.append(str(value))
        for index in range(retries + 1):
            r = self.row()
            if r["attempt"]:
                self.archive(r["step"])
            self.db.execute("UPDATE jobs SET attempt=attempt+1 WHERE job_id=?", (self.job,))
            self.event("started", status="running")
            env = dict(os.environ, EDU_JOB=self.job, EDU_STEP=r["step"], EDU_PYTHON=sys.executable,
                       EDU_INJECT="none" if inject == "once" and r["attempt"] else inject)
            code = subprocess.run(command, env=env).returncode
            if code == 0:
                self.verify()
                self.checkpoint("publish")
                self.publish()
                return 0
            self.event("failed", f"exit={code}", "failed")
            if code != 75 or index >= retries:
                return 1
            self.event("retry", "temporary reporting failure")
            time.sleep(min(2**index, 8))
            self.verify()


def main():
    if sys.argv[1] == "checkpoint":
        ledger = Ledger(os.environ["EDU_JOB"], os.environ["EDU_YEAR"])
        try:
            ledger.checkpoint(sys.argv[2])
        finally:
            ledger.db.close()
        return 0
    settings = json.loads(os.environ["EDU_SETTINGS"])
    job = os.environ.get("EDU_JOB") or uuid.uuid4().hex
    with exclusive():
        ledger = Ledger(job, settings["Year"])
        print("Education run:", ledger.root, flush=True)
        try:
            if ledger.row() and ledger.row()["year"] != settings["Year"]:
                raise ValueError("Job belongs to another year")
            if sys.argv[1] == "rollback":
                if not ledger.row():
                    raise ValueError("Unknown job")
                ledger.rollback()
                return 0
            return ledger.execute(settings, int(sys.argv[2]), sys.argv[3])
        except Exception as exc:
            if ledger.row():
                ledger.event("rejected", str(exc))
            raise
        finally:
            if ledger.row():
                audit = ledger.db.execute("SELECT * FROM audit WHERE job_id=? ORDER BY seq", (job,))
                state = {"job": dict(ledger.row()), "audit": [dict(v) for v in audit]}
                atomic(OUT / "job_status.json", json.dumps(state, indent=2))
            ledger.db.close()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, sqlite3.Error) as exc:
        print(f"Job stopped: {exc}", flush=True)
        sys.exit(1)
