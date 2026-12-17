"""Self-contained HTML, printable as a two-page report."""
from html import escape


def render(result):
    m = result["median_seconds"]
    c = result["cohort"]
    sizes = result["bytes"]
    trials = list(result["trials"].values())
    joins = {"sql": "PROC SQL JOIN", "merge": "DATA step MERGE", "hash": "Hash object",
             "indexed": "Indexed KEY= lookup"}
    winner = min(joins, key=m.get)
    smallest = min(sizes, key=sizes.get)

    def chart(labels):
        peak = max(m[k] for k in labels) or 1
        lines = []
        for key, name in sorted(labels.items(), key=lambda item: m[item[0]]):
            values = [v[key] for v in trials]
            lines.append(f'<tr><td>{name}</td><td class="bar"><i style="width:{100*m[key]/peak:.2f}%"></i></td>'
                         f'<td>{m[key]:.4f}</td><td>{min(values):.4f} – {max(values):.4f}</td></tr>')
        return ('<table><tr><th>Method</th><th>Wall time</th><th>Median (s)</th><th>Range (s)</th></tr>'
                + ''.join(lines) + '</table>')

    note = ""
    if "batches" in result:
        counts = [min(joins, key=t.get) for t in trials]
        note = ("<p>Two four-round runs on the same host. Fastest in each round: "
                + ", ".join(f"{joins[k]} ({counts.count(k)})" for k in joins if k in counts)
                + ". Both runs contribute all observed timings.</p>")
    storage = ""
    for key in ("no", "char", "binary"):
        storage += (f"<tr><td>{key.upper()}</td><td>{sizes[key]/2**20:.2f}</td>"
                    f"<td>{1-sizes[key]/sizes['no']:.1%}</td><td>{m['write_'+key]:.4f}</td>"
                    f"<td>{m['read_'+key]:.4f}</td></tr>")
    def ratio(a, b):
        return f"{m[a]/m[b]:.2f}×" if m[b] else "below clock resolution"
    delta = m["filter_no"]-m["filter_yes"]
    payoff = (f"Estimated break-even is {5*m['fact_index_build']/delta:.1f} queries at this selectivity."
              if delta > 0 else "No observed query savings to offset the index build.")
    overlap = sum(t["overlap"] > 0 for t in trials)
    return f"""<!doctype html><html lang="en"><meta charset="utf-8">
<title>Texas education simulation | SAS benchmark</title>
<style>
*{{box-sizing:border-box}}body{{margin:0;background:#e9eff3;color:#132f48;font:15px/1.45 Arial,sans-serif}}
section{{margin:24px auto;background:white;max-width:890px;padding:36px 46px;border-top:7px solid #156d77}}
header,footer{{display:flex;justify-content:space-between;letter-spacing:1px;font-size:12px;font-weight:bold;color:#156d77}}
h1{{font-size:32px;line-height:1.12;margin:18px 0 10px}}h2{{font-size:19px;margin:24px 0 6px}}
p{{margin:7px 0 11px}}aside{{padding:14px 17px;background:#edf7f6;border-left:4px solid #168880}}
table{{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums}}
td,th{{text-align:right;padding:8px 5px;border-bottom:1px solid #d7e1e6}}th{{font-size:12px;background:#f0f4f7}}
td:first-child,th:first-child,th:nth-child(2):has(+th:nth-child(3):nth-last-child(2)){{text-align:left}}
.bar{{width:30%}}i{{display:block;height:11px;background:#187b80}}small,footer{{display:block;margin-top:10px;color:#476175}}
footer{{border-top:1px solid #b4c6d1;padding-top:12px;letter-spacing:0}}
@page{{size:letter;margin:13mm}}@media print{{body{{background:white;font-size:10pt;print-color-adjust:exact}}
section{{margin:0;padding:17px 5px;break-after:page}}section:last-child{{break-after:auto}}h1{{font-size:23pt}}}}
@media(max-width:600px){{section{{padding:18px 10px}}.bar{{width:12%}}table{{font-size:12px}}}}
</style><body><section>
<header><span>SAS PERFORMANCE ENGINEERING</span><span>01 / 02</span></header>
<h1>Joining a synthetic Texas graduating class</h1>
<p>{c['rows']:,} graduates · {c['districts']:,} fictional districts · {len(trials)} rounds · seed {result['seed']}</p>
<aside><b>{joins[winner]}</b> had the lowest median full-join time at <b>{m[winner]:.4f} seconds</b>.
All {result['exact_comparisons']} exact comparisons passed with PROC COMPARE SYSINFO=0.</aside>
<h2>01 &nbsp; Full cohort enrichment</h2>
<p>Attach district name, region, county and participation band to every graduate. Shorter bars indicate less time.</p>
{chart(joins)}{note}
<small>MERGE includes sorting the student table. The dimension is already in key order. Hash includes creation.
KEY= uses a prebuilt unique index. Its separate median build cost was {m['dim_index_build']:.4f} s.
Ordering for verification is excluded for every method.</small>
<h2>02 &nbsp; One district, five requests per measurement</h2>
<p>District 000538 selected {c['filter_rows']:,} of {c['rows']:,} rows ({c['filter_rows']/c['rows']:.3%}) per request.</p>
{chart({'filter_no':'Sequential scan','filter_yes':'District index'})}
<p>Scan time divided by indexed time was <b>{ratio('filter_no','filter_yes')}</b>.
Building the student index took {m['fact_index_build']:.4f} s. {payoff}</p>
<footer>Synthetic test participation &nbsp; SAT {c['sat']:,} / ACT {c['act']:,} / both {c['both']:,} / distinct {c['tested']:,}.
Counts use the Class of 2025 calibration bands. No actual student or district records were loaded.</footer>
</section><section>
<header><span>STORAGE AND CONCURRENCY</span><span>02 / 02</span></header>
<h1>Storage cost and parallel execution</h1>
<h2>03 &nbsp; Compression on the enriched table</h2>
<table><tr><th>COMPRESS</th><th>MiB</th><th>Space saved</th><th>Write (s)</th><th>Read (s)</th></tr>{storage}</table>
<p><b>{smallest.upper()}</b> produced the smallest SAS data file. Read timings include copying all rows to
uncompressed WORK. File sizes use physical bytes from the final round.</p>
<h2>04 &nbsp; Two equal partitions, two SAS sessions</h2>
{chart({'serial':'Sequential sessions','parallel':'Concurrent sessions'})}
<p>Serial time divided by concurrent time was <b>{ratio('serial','parallel')}</b>. The two hash steps overlapped
in {overlap} of {len(trials)} rounds, with a median overlap of {m['overlap']:.4f} s.</p>
<small>Both schedules include process startup, hash creation, output writes and shutdown. Each writes two independent
shards. A separate SAS session streams them in order for verification. No consolidation cost is included.</small>
<h2>05 &nbsp; What the measurements cover</h2>
<p>Rows use a skewed distribution over six-character district codes. The reference is created during generation.
Every join and decompressed table is compared row by row. The filtered subset is verified against a separate scan.</p>
<p>Local caches remain enabled. The runner rotates join and compression order and alternates the order of the two
partition schedules. The ranges show observed minima and maxima. Small differences may reflect background load.</p>
<aside>Use these measurements for this workload. Confirm index selectivity, storage constraints and available
SAS sessions on the intended host before changing production settings.</aside>
<footer>SAS {escape(result['sas'])} · {result['logical_cpus']} logical processors · {result['utc'][:19]} UTC<br>
Source: {escape(result['commit'] or 'local workspace')} · See trials.csv and benchmark.json for all timings.</footer>
</section></body></html>"""
