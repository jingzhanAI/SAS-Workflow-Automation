"""Offline only. Read the three supplied Class of 2025 workbooks without editing them."""
import csv
import statistics
import sys
from pathlib import Path

from openpyxl import load_workbook


def read(folder, test):
    name = f"{test}-district-data-class-2025"
    book = load_workbook(folder / (name + ".xlsx"), read_only=True, data_only=True)
    try:
        rows = book[name].values
        header = next(rows)
        data = {}
        for values in rows:
            row = dict(zip(header, values))
            if row["Group"] != "All Students":
                continue
            key = row["District"]
            if not isinstance(key, str) or len(key) != 6 or key in data:
                raise ValueError("Unexpected or duplicated district code")
            data[key] = row
        return data
    finally:
        book.close()


def calibration(folder):
    sat, act, union = [read(folder, t) for t in ("sat", "act", "satact")]
    print("District counts SAT / ACT / either", len(sat), len(act), len(union))
    samples = []
    for key in sorted(sat.keys() & act.keys() & union.keys()):
        a, b, c = sat[key], act[key], union[key]
        fields = [a["Part_Rate"], b["Part_Rate"], c["Part_Rate"], a["Total"], b["Compos"],
                  a["Above_Crit_Rate"], b["Above_Crit_Rate"], c["Above_Crit_Rate"],
                  c["Above_TSI_Both_Rate"]]
        if any(v in ("", None) or str(v).startswith(("<", ">")) for v in fields):
            continue
        s, t, u, x, y, sc, tc, uc, tsi = map(float, fields)
        if not (0 <= max(s, t) <= u <= 100 and u <= s+t+0.11):
            continue
        overlap = max(0, s+t-u)
        samples.append((s, t, u, overlap, x, y, sc, tc, uc, tsi))
    samples.sort()
    if len(samples) < 250:
        raise ValueError("Insufficient complete observations")
    for i in range(5):
        block = samples[i*len(samples)//5:(i+1)*len(samples)//5]
        yield [i+1, len(block), *(round(statistics.mean(v), 3) for v in zip(*block))]


if __name__ == "__main__":
    result = list(calibration(Path(sys.argv[1])))
    with Path(sys.argv[2]).open("x", newline="", encoding="ascii") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow("band,districts,sat_pct,act_pct,either_pct,both_pct,sat_mean,act_mean,sat_crit,act_crit,either_crit,either_tsi".split(","))
        writer.writerows(result)
