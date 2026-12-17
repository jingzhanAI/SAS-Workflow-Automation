"""Pool comparable local runs while keeping the original trials."""
import csv
import json
from pathlib import Path
import statistics
import sys

from report import render


def pool(sources):
    first = sources[0]
    for key in ("cohort", "seed", "logical_cpus", "sas", "config_sha256", "bytes", "commit"):
        if any(s[key] != first[key] for s in sources):
            raise ValueError(f"Incompatible runs: {key}")
    rows = [t for s in sources for t in s["trials"].values()]
    return dict(first, utc=sources[-1]["utc"], rounds=len(rows),
                batches=[s["rounds"] for s in sources],
                trials=dict(enumerate(rows, 1)),
                exact_comparisons=sum(s["exact_comparisons"] for s in sources),
                median_seconds={k: statistics.median(t[k] for t in rows) for k in rows[0]})


if __name__ == "__main__":
    paths = [Path(f) for f in sys.argv[1:]]
    data = pool([json.loads(p.read_text(encoding="utf-8")) for p in paths])
    out = paths[0].parent
    (out/"benchmark.html").write_text(render(data), encoding="utf-8")
    (out/"benchmark.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
    with (out/"trials.csv").open("w", encoding="ascii", newline="") as f:
        writer = csv.DictWriter(f, ["round", *sorted(data["median_seconds"])])
        writer.writeheader()
        for i, row in data["trials"].items():
            writer.writerow(dict(round=i, **row))
