"""Run the isolated SAS benchmark. Only aggregate evidence leaves the scratch directory."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import csv
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import statistics
import subprocess
import tempfile
import time
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
JOIN = ("sql", "merge", "hash", "indexed")
MODES = ("no", "char", "binary")
FILTER = ("filter_no", "filter_yes")
BUILD = ("dim_index_build", "fact_index_build")
CHECKS = JOIN + FILTER + MODES
TIMES = JOIN + FILTER + BUILD + tuple(f"{op}_{m}" for op in ("read", "write") for m in MODES)


def require(value, message):
    if not value:
        raise ValueError(message)


def parse(log, n, rounds):
    rows, ids, districts, sat, act, both, tested = map(int, re.search(
        r"^BENCH_COUNTS (.+)$", log, re.M)[1].split())
    require(rows == ids == n and districts == 1075, "Bad cohort size or district coverage")
    require(0 <= both <= min(sat, act) and sat+act-both == tested <= n, "Invalid exam overlap")
    hits = int(re.search(r"^BENCH_HITS (\d+)", log, re.M)[1])
    require(0 < hits < n, "Empty or unselective district")
    require(len(re.findall(r"Index district selected for WHERE", log, re.I)) == rounds*5,
            "Index use not verified")
    data = {}
    for kind, keys in (("TIME", TIMES), ("CHECK", CHECKS)):
        entries = re.findall(rf"^BENCH_{kind} (\d+) (\w+) (\S+)", log, re.M)
        seen = set()
        for i, key, raw in entries:
            pair = (int(i), key)
            require(pair not in seen, f"Duplicate {kind} {pair}")
            seen.add(pair)
            value = float(raw)
            require(math.isfinite(value) and value >= 0, "Invalid measurement")
            if kind == "CHECK":
                require(value == 0, f"Parity failure {pair}")
            else:
                data.setdefault(int(i), {})[key] = value
        require(seen == {(i, key) for i in range(1, rounds+1) for key in keys},
                f"Incomplete {kind} evidence")
    return data, dict(rows=n, districts=districts, sat=sat, act=act, both=both, tested=tested,
                      filter_rows=hits)


def launch(sas, scratch, script, tag, env):
    profile = scratch / tag
    profile.mkdir()
    log = profile / "batch.log"
    args = [sas, "-sysin", str(HERE / script), "-log", str(log), "-print", str(profile / "out.lst"),
            "-sasuser", str(profile), "-nosplash", "-noterminal", "-noicon", "-nostatuswin", "-nologo"]
    proc = subprocess.run(args, env=env, cwd=ROOT, timeout=480, creationflags=subprocess.CREATE_NO_WINDOW)
    content = log.read_text(errors="replace") if log.exists() else ""
    errors = re.findall(r"^(?:ERROR|WARNING).*", content, re.M)
    if proc.returncode or errors or "BENCH_COMPLETE" not in content.splitlines():
        raise RuntimeError(f"{tag} failed ({proc.returncode}): {errors[:5]} {content[-500:]}")
    return content


def partitions(sas, scratch, env, n, trial, parallel):
    tag = f"{trial}-" + ("parallel" if parallel else "serial")
    dirs = [scratch / f"{tag}-{i}" for i in range(2)]
    for path in dirs:
        path.mkdir()

    def worker(i):
        cfg = dict(env, BENCH_FIRST=str(i*n//2+1), BENCH_LAST=str((i+1)*n//2),
                   BENCH_SHARD=str(dirs[i]))
        log = launch(sas, scratch, "20_worker.sas", f"{tag}-user{i}", cfg)
        return tuple(map(float, re.search(r"^BENCH_INTERVAL (.+)$", log, re.M)[1].split()))

    start = time.perf_counter()
    with ThreadPoolExecutor(max_workers=2 if parallel else 1) as pool:
        intervals = list(pool.map(worker, range(2)))
    elapsed = time.perf_counter()-start
    overlap = max(0, min(end for _, end in intervals)-max(begin for begin, _ in intervals))
    cfg = dict(env, BENCH_ONE=str(dirs[0]), BENCH_TWO=str(dirs[1]))
    check = launch(sas, scratch, "30_verify.sas", tag+"-verify", cfg)
    require("BENCH_PARITY 0" in check.splitlines(), "Partition result mismatch")
    return elapsed, overlap


def execute(args):
    require(50000 <= args.rows <= 1000000 and 1 <= args.rounds <= 8, "Invalid workload")
    require(1 <= args.seed < 2147483647, "Invalid seed")
    target = Path(args.output).resolve()
    target.mkdir(parents=True, exist_ok=True)
    run = uuid.uuid4().hex[:12]
    with tempfile.TemporaryDirectory(prefix="sas9-") as td:
        scratch = Path(td)
        require(not any(x in td for x in '%&"'), "Unsafe scratch path")
        env = dict(os.environ, BENCH_ROOT=td, BENCH_N=str(args.rows), BENCH_SEED=str(args.seed),
                   BENCH_ROUNDS=str(args.rounds), BENCH_BAD=str(int(args.inject)))
        print(f"Checking {args.rows:,} records across {args.rounds} rounds", flush=True)
        log = launch(args.sas, scratch, "10_measure.sas", "measurement", env)
        data, cohort = parse(log, args.rows, args.rounds)
        require(not args.inject, "Injected corruption escaped detection")
        sizes = {m: (scratch / f"store_{m}.sas7bdat").stat().st_size for m in MODES}
        for i, row in sorted(data.items()):
            for together in ([False, True] if i % 2 else [True, False]):
                elapsed, overlap = partitions(args.sas, scratch, env, args.rows, i, together)
                row["parallel" if together else "serial"] = elapsed
                if together:
                    row["overlap"] = overlap
                print(f"Round {i}: concurrent={together}, wall={elapsed:.3f}, overlap={overlap:.3f}", flush=True)
        require(any(r["overlap"] > 0 for r in data.values()), "No concurrent SAS work observed")
        summary = {k: statistics.median(r[k] for r in data.values()) for k in data[1]}
        result = dict(utc=datetime.now(timezone.utc).isoformat(), sas=re.search(
            r"^BENCH_VERSION (\S+)", log, re.M)[1], logical_cpus=os.cpu_count(),
            commit=os.getenv("GITHUB_SHA"), seed=args.seed, cohort=cohort, rounds=args.rounds,
            config_sha256=hashlib.sha256((ROOT/"config/admissions.csv").read_bytes()).hexdigest(),
            bytes=sizes, median_seconds=summary, exact_comparisons=args.rounds*(len(CHECKS)+2),
            trials=data)
    from report import render
    staging = target / (run+".pending")
    staging.mkdir()
    (staging/"benchmark.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    with (staging/"trials.csv").open("w", newline="", encoding="utf-8") as fp:
        writer = csv.DictWriter(fp, ["round", *sorted(summary)])
        writer.writeheader()
        for i, row in sorted(data.items()):
            writer.writerow(dict(round=i, **row))
    (staging/"benchmark.html").write_text(render(result), encoding="utf-8")
    staging.rename(target/run)
    print(target/run, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--rows", type=int, default=1000000)
    parser.add_argument("--rounds", type=int, default=4)
    parser.add_argument("--seed", type=int, default=2025)
    parser.add_argument("--output", default=str(ROOT/"ci_out"/"benchmark"))
    parser.add_argument("--sas", default=os.getenv("SAS_EXE") or r"C:\Program Files\SASHome\SASFoundation\9.4\sas.exe")
    parser.add_argument("--inject", action="store_true", help="Change a hash result. Expect a nonzero exit.")
    execute(parser.parse_args())
