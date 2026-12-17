# SAS performance benchmark

The benchmark is a separate workload. It does not change the pipeline's join strategy or the published school data. It simulates a million graduates in one class across 1,075 fictional districts. The annual K-12 pipeline has a different grain and volume.

## Reproduce

Run from the repository root on Windows with Python 3.10+, licensed Base SAS 9.4 and permission to start two simultaneous local sessions. Use a local temporary volume with several GiB free. Set SAS_EXE if the executable is outside the default SASHome path.

```powershell
python benchmark/run.py --rows 1000000 --rounds 4 --seed 2025
python -m unittest discover -s tests -p test_benchmark.py
```

For a negative control, add `--inject` to the first command. This deliberately changes the first hash result, so PROC COMPARE should report a mismatch, SAS should exit nonzero and no new report should be published.

Each successful run writes a unique folder in `ci_out/benchmark`. Open benchmark.html offline, print it to PDF or analyze trials.csv and benchmark.json. Main pushes and manual runs publish **sas-benchmark-1m** for 30 days. Pull requests run parser tests and static checks without the million-row job. The release smoke test exercises the education pipeline. Benchmark timing never modifies production defaults.

## Workload and controls

* [Generation and measurements](../benchmark/10_measure.sas) use [five calibration bands](../config/admissions.csv) derived from the three Class of 2025 Texas district workbooks. Six-character district IDs retain leading zeros. District, region and county assignments are invented. Drawing a squared uniform variate gives a skewed enrollment distribution. It is not a fitted model of Texas enrollment.
* One row represents one synthetic graduate. SAT and ACT participation can overlap. Scores, criterion flags and TSI indicators follow the [admissions assumptions](admissions.md). No source workbook, observed student record or real district name enters this workload.
* The generator emits a narrow student table, a unique district dimension and a full reference table before timing. All four joins write a WORK result. MERGE includes the student sort. SQL chooses its own plan. Hash loads the dimension in memory. KEY= performs keyed reads on a unique SAS index. Its build is measured separately.
* Two SELECT-style filters use the same indexed student table, alternating forced index access and forced scans on district 000538. Each time covers five complete subset writes. Index selection must appear in the log. A build-cost break-even estimate assumes repeated requests with the same selectivity and cache behavior.
* COMPRESS=NO, CHAR and BINARY each write the full enriched table, then read it into uncompressed WORK. Sizes refer to final SAS data files. Repeated character padding makes this particular schema compressible.
* Two [SAS workers](../benchmark/20_worker.sas) process contiguous halves, first sequentially or concurrently on alternating rounds. Both schedules include process startup, lookup creation and shard output. The coordinator checks worker time overlap. A [separate comparison](../benchmark/30_verify.sas) streams the shards in order without timing consolidation. The benchmark does not require SAS/CONNECT.
* The [coordinator](../benchmark/run.py) rejects SAS errors, warnings, missing observations, incomplete timings and comparison failures. Each round checks four joins, two filtered subsets, three compression round trips and two partition outputs. PROC COMPARE uses zero absolute tolerance. The subset is checked after the fifth query of each batch.
* SAS DATETIME measures in-session elapsed seconds. Python perf_counter times whole partition schedules. Results include normal caching and machine contention. The two timing scopes should not be ranked together. The driver rotates methods and reports the median and observed range. Compare repeated runs before choosing an optimization.


## Local evidence, December 17, 2026

[PDF](benchmark/benchmark.pdf) / [HTML](benchmark/benchmark.html) / [Trials](benchmark/trials.csv) / [Pooled JSON](benchmark/benchmark.json)

Full join wall time in seconds, medians on the same eight-logical-CPU host.

| Method | [First four](benchmark/initial.json) | [Next four](benchmark/repeat.json) | All eight |
|---|---:|---:|---:|
| SQL | 0.8175 | 0.3420 | 0.4755 |
| Hash | 0.7645 | 0.6285 | 0.6900 |
| MERGE | 1.3250 | 1.2860 | 1.3250 |
| Indexed lookup | 1.7375 | 1.5055 | 1.6875 |

SQL won five rounds and hash won three. SQL reached 4.291 seconds in one round, while hash stayed below 0.89 seconds. Keep both candidates for a repeat test under representative load. For repeated requests selecting 619 graduates, the index build pays back after roughly seven requests at these median rates. CHAR saves 35.3% of storage at a higher write cost. Two simultaneous sessions reduced median schedule time by 9.3%.

Rebuild the pooled HTML, JSON and CSV with `python benchmark/combine.py docs/benchmark/initial.json docs/benchmark/repeat.json`. Print the HTML with backgrounds enabled and browser headers disabled for the PDF.
