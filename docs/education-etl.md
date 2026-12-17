# Synthetic education ETL

## System design

One batch represents one academic year and a fixed population. Inputs and outputs contain invented identifiers only. The example describes a simplified school system with one enrollment per student per year. It does not implement official accountability rules, transfers or multi-year cohort tracking.

```mermaid
flowchart LR
    A[Seeded generator] --> R[Raw snapshot]
    B[Read-only snapshot replay] --> R
    R --> X[Year filter]
    X --> S[Normalize and validate]
    S -->|Bad rows or repeated keys| Q[Stop with evidence]
    S --> T[Aggregate four tests per student]
    T --> J[Join enrollment and attendance]
    J -->|Missing reference| Q
    J --> M[Student-year table]
    M --> Y[School-year table]
    Y --> C[Reconcile and export]
    C -->|Success| P[Update annual pointer]
```

[main.sas](../main.sas) defines the module order. The PowerShell runner creates a fresh run directory, passes settings through the process environment and includes the driver in the same SAS session as the original programs. The education pipeline uses its own RAW, STAGE, DW and MART libraries. Temporary extracts and SQL summaries live in WORK.

| Module | Purpose |
| --- | --- |
| [Environment](../config/00_environment.sas) | Libraries, population sizes, pass threshold and FULLSTIMER |
| [Controls](../macros/01_controls.sas) | Check keys, reconcile counts and interrupt publication on failure |
| [Sources](../src/01_extract/10_generate.sas) | Generate seven annual tables or copy a compatible snapshot from a read-only SAS library |
| [Extraction](../src/01_extract/11_extract.sas) | Filter annual feeds and check the source counts |
| [Staging](../src/02_stage/20_clean.sas) | Normalize subjects and school names, validate domains and retain duplicate evidence |
| [Transformation](../src/03_transform/30_join.sas) | Reduce assessments before joining and verify references |
| [Warehouse](warehouse.md) | Resolve dimension versions, append annual facts and validate policy outcomes |
| [Load](../src/03_transform/33_load.sas) | Reconcile student, test and senior totals, then load both SAS tables and the CSV |

## Data dictionary and grain

The generator uses the selected population N, S = min(500, ceiling(N / 20)) schools and ceiling(S / 10) districts. One year is the unit of replacement. Each input library must follow the same schema and expected counts as its chosen profile.

| RAW table | Key | Other fields and rules |
| --- | --- | --- |
| districts | district_id | district_name |
| schools | school_id | district_id, school_name |
| students | student_id | grade from 1 through 12 |
| enrollment | student_id, academic_year | school_id, one enrollment per student |
| assessments | student_id, academic_year, subject | score from 0 through 100, one row each for math, reading, science and writing |
| attendance | student_id, academic_year | days_present between zero and positive days_possible |
| graduation | student_id, academic_year | graduated 0 or 1, only for grade 12 |

IDs, year, grade and measures are numeric. Subject and names are character fields. Each annual snapshot has floor(N / 12) seniors. A missing senior outcome fails the run. Non-seniors have no graduation row.

**MART.student_year** has N records. The join starts from enrollment, preserves unmatched records for diagnostic checks and includes the school and district names, grade, tests, points, passes, attendance and graduation flag. Joining individual test rows directly would multiply attendance by four.

**MART.school_year** and **data.csv** have one row per school and academic year. The following measures use the original denominators.

| Column | Calculation |
| --- | --- |
| students | Count of student-year rows |
| assessments | Sum of student test counts |
| avg_score | Total points divided by assessments |
| pass_rate | Count of scores at or above the configured cutoff (70 in 2026) divided by assessments |
| attendance_rate | Total present days divided by total possible days |
| seniors | Count of nonmissing graduation outcomes |
| graduation_rate | Mean of senior flags, missing when no seniors are present |

## Run and recover

Use Windows PowerShell from the repository root with SAS 9.4. Set `SAS_EXE` if necessary. Use a single writer per checkout because the legacy driver and summary filenames are shared. Run concurrent jobs from separate workspaces.

```powershell
# Default full CI batch including the original programs
powershell -NoProfile -File ci/run_sas.ps1

# Run the education pipeline alone and find its latest successful output
powershell -NoProfile -File ci/run_sas.ps1 -EducationOnly -Year 2025 -ProfileName unit -Seed 2026
$year = 'ci_out\education\2025'
$id = Get-Content "$year\LATEST.txt" -Raw
Import-Csv "$year\$id\data.csv" | Format-Table

# Read the same seven SAS tables without changing the source library
powershell -NoProfile -File ci/run_sas.ps1 -EducationOnly -Year 2025 -ProfileName unit -SourceLibrary "$year\$id\raw"

# Expected failure, preserving the last successful pointer
powershell -NoProfile -File ci/run_sas.ps1 -EducationOnly -Year 2025 -ProfileName unit -Fault orphan
```

Profiles are unit (100), ci (1,000), dev (100,000) and performance (1,000,000). Default year and seed are both 2026. Replay uses the selected year and profile, with the seed still used for the synthetic admissions simulation. Use only trusted synthetic SAS datasets. CI uploads the contents of ci_out, including raw and staged tables, so never supply real student data.

Each run writes `ci_out/education/<year>/<run_id>/`. Keep `run.json`, `checks.csv`, SAS log and JUnit results with the snapshot. A failed check can leave partial raw and staging tables. Inspect the failing names in checks.csv and the corresponding STAGE.bad_* or STAGE.dup_* tables. Fix the input or program and replay the year. The runner updates LATEST.txt only after the SAS batch and export checks succeed. A replacement records the previous run ID in previous-run.txt. Consumers must resolve LATEST.txt instead of selecting the newest directory.

This implements incremental refresh by annual partition, with a full rebuild within each selected year. The [recovery coordinator](recovery.md) resumes at batch boundaries. The annual load does not apply row-level upserts. Retention of annual runs is local to the workspace. GitHub release rollback still operates through the separate production CURRENT.txt and PREVIOUS.txt pointers.

## Validation evidence

Run `powershell -NoProfile -File tests/test_education.ps1` for an isolated release smoke test and negative tests. No production path or remote service is used.

Local SAS 9.4 M7 runs on 2026-12-17 produced the following results. Timings are individual FULLSTIMER observations for education-only runs, excluding the PowerShell wrapper. They are not service-level targets.

| Profile | Students | Assessments | Schools | Result |
| --- | ---: | ---: | ---: | --- |
| unit | 100 | 400 | 5 | Identical file hashes for two seeded runs and raw replay |
| ci | 1,000 | 4,000 | 50 | Full release passed, including 13 legacy programs |
| dev | 100,000 | 400,000 | 500 | Pre-warehouse 29 checks passed in 3.92 seconds |
| performance | 1,000,000 | 4,000,000 | 500 | Pre-warehouse 29 checks passed in 25.41 seconds |

The duplicate enrollment, score of 101 and orphan school cases each caused a nonzero exit, a failing JUnit case and no school CSV. The last successful pointers for both years remained unchanged.
See the [sample output](../data/sample/school_year_2026.csv) and [reconciliation checks](../data/sample/checks_2026.csv).
