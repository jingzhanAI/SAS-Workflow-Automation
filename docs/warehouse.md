# Annual education warehouse

Run from the repository root on Windows with SAS 9.4. Each published run contains a DW library of physical SAS tables, plus school_history.csv, policies.csv and fact_totals.csv. Use synthetic inputs on GitHub because the workflow uploads the run folder.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ci/run_sas.ps1 -Year 2026
if ($LASTEXITCODE) { throw 'Baseline failed' }
$base = Join-Path 'ci_out/education/2026' (Get-Content ci_out/education/2026/LATEST.txt)
powershell -NoProfile -ExecutionPolicy Bypass -File ci/run_sas.ps1 -Year 2027 -PreviousRun $base
```

Without a predecessor, a run builds a standalone snapshot. This is the default in CI and deployment smoke tests. For a cumulative warehouse supply a trusted, successful immediately preceding run with the same profile. The loader copies its seven tables read-only into a fresh run, preserving old keys and measures. It needs space for a full copy. Rebuild a corrected year from its predecessor and replay later years in order. Surrogate keys are scoped to a chain. Keep the source ID namespace stable.

## Three stars with shared dimensions

| Table | Grain and attributes |
| --- | --- |
| dim_student | One student_id per student_sk. Grade varies by enrollment. |
| dim_school | One school_sk per version of school_id, including school name and district ID and name. |
| dim_year | One academic_year per year_sk (year minus 1999). Freezes both thresholds. |
| dim_subject | One subject per subject_sk, shared across years. |
| fact_enrollment | Student, school and year keys, grade, days present and possible, attendance alert. One enrollment per student-year. |
| fact_assessment | Student, school, year and subject keys, score and pass flag. Four rows per student-year. |
| fact_graduation | Student, school and year keys, graduation flag. One row per grade 12 student-year. |

School history uses SCD Type 2 with inclusive valid_from and exclusive valid_to. Open records end at 9999. A changed or absent school closes its old version. New and returning schools receive new keys above the previous maximum. Synthetic school 1 changes its name in 2027. The same seed repeats scores for controlled policy tests. Synthetic cohorts do not simulate student progression.

Edit [rules.csv](../config/rules.csv) through code review. Every supported year from 2000 through 2100 must match exactly one inclusive interval. A score at or above pass_score (0 to 100) passes. Attendance strictly below min_attendance (0 to 1) triggers a student alert. School reports count alerts and compute attendance from total days. These are demonstration policies. Adding another rule type requires SAS logic and tests.

Run `powershell -NoProfile -ExecutionPolicy Bypass -File tests/test_education.ps1` to exercise legacy release packaging, snapshot replay, fault rejection, annual history, policy changes, gaps, overlaps and invalid thresholds. The normal SAS job runs 39 checks. Historical assessment totals are checked against the fixed profile size and each year's stored policy and school validity interval.
