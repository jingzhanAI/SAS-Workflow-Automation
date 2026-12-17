# SAS Workflow Automation

**Education data engineering with SAS 9.4, Python and GitHub Actions**

This project turns seven synthetic education tables into annual student and school reports. It checks the data at each stage, preserves school history and independently recalculates six statistics before a release can go live.

[Run locally](#run-locally) | [System architecture](#system-architecture) | [Test results](#test-results) | [Sample school report](data/sample/school_year_2026.csv) | [GitHub Actions](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions)

## Delivery roadmap

Phases 1 through 3 shipped together in [fda5482](https://github.com/jingzhanAI/SAS-Workflow-Automation/commit/fda5482). The remaining phases build on that pipeline.

| Phase | Status | Scope | Code and documentation |
| --- | --- | --- | --- |
| **Phase 1** | Delivered | System architecture and execution order | [Driver](main.sas) / [Environment](config/00_environment.sas) / [Runner](ci/run_sas.ps1) |
| **Phase 2** | Delivered | Synthetic education data and repeatable snapshots | [Generator](src/01_extract/10_generate.sas) / [Data dictionary](docs/education-etl.md) |
| **Phase 3** | Delivered | Extract, clean, join and load | [Extract](src/01_extract/11_extract.sas) / [Clean](src/02_stage/20_clean.sas) / [Join](src/03_transform/30_join.sas) / [Load](src/03_transform/33_load.sas) |
| **Phase 4** | Delivered | Data warehouse and annual business rules | [Dimensions](src/03_transform/31_dimensions.sas) / [Facts](src/03_transform/32_facts.sas) / [Rules](macros/02_rules.sas) |
| **Phase 5** | Delivered | Data quality macros and severity controls | [SAS macros](macros/01_controls.sas) / [Quality gate](ci/quality.ps1) / [Report](data/sample/dq_report_2026.csv) |
| **Phase 6** | Delivered | Statistical validation and regression testing | [Macros](macros/03_statistics.sas) / [SAS checks](src/04_statistics/40_validate.sas) / [Python](ci/stat_validate.py) |
| **Phase 7** | Delivered | ODS Excel, PDF and HTML5 reporting | [SAS reports](reports/50_publish.sas) / [Publication checks](ci/reporting.py) / [Guide](docs/reporting.md) |
| **Phase 8** | Delivered | Job ledger, restart, retries and rollback | [Coordinator](ci/recovery.py) / [Recovery guide](docs/recovery.md) / [Tests](tests/test_recovery.ps1) |
| **Phase 9** | Delivered | SAS performance engineering on one million synthetic graduates | [Benchmark](benchmark/) / [Methodology](docs/performance.md) / [Report](docs/benchmark/benchmark.pdf) |
| **Phase 10** | Delivered | Five-agent CI checks, fault injection and verified scratch repair | [Integration](docs/phase10.md) / [Companion agent project](https://github.com/jingzhanAI/SAS-Agentic-AI-system) |
| **Phase 11** | Delivered | Claude SQL repair, independent audit and SAS replay | [Live metrics](https://github.com/jingzhanAI/SAS-Agentic-AI-system/blob/6b308b99863001983209958de3c5f5a30ba58c8f/evaluation/phase11.md) / [CI workflow](.github/workflows/sas-ci.yml) |
| **Phase 12** | Delivered | 60-case SAS evaluation and observability | [Metrics and dashboard](https://github.com/jingzhanAI/SAS-Agentic-AI-system/tree/7eb387b9c51a40abc7426fe42fbb9e9803b8f09f/evaluation/phase12) |
| **Phase 13** | Delivered | SQLite, release history, agent cost, SAS regressions and quality alerts | [Monitoring](docs/monitoring.md) / [Collector](ci/history.py) |

## System architecture

The [PowerShell runner](ci/run_sas.ps1) executes the original numbered SAS examples and the education driver in one SAS session. The education pipeline also runs independently. Publication requires both the SAS batch and the Python check to succeed.

```mermaid
flowchart TB
    Local[Windows PowerShell] --> Runner[Batch runner]
    CI[GitHub Actions] --> Runner
    Runner --> SAS[SAS 9.4 and SAS/STAT]
    Config[Annual policies and configuration] --> SAS
    SAS --> Tables[(Annual SAS libraries)]
    SAS --> CSV[School CSV and SAS statistics]
    CSV --> Python[Python recalculation]
    Ref[Fixed CI reference and tolerance] --> Python
    Ref --> SAS
    SAS --> Gate{Publication checks}
    Python --> Gate
    Gate -->|Pass| ODS[Generate and validate ODS reports]
    ODS -->|Pass| Latest[Publish annual snapshot]
    ODS -->|Fail| Hold
    Gate -->|Fail| Hold[Keep prior snapshot]
    Gate --> Evidence[JSON, CSV and JUnit evidence]
```

The [Phase 10 release gate](docs/phase10.md) checks school exports with Data Quality and Statistical Testing, then exercises Diagnosis, Repair and Audit against a real SAS syntax error in a temporary copy. The default CI run uses deterministic rules. A failed primary batch stays blocked. Production still requires human approval.

## Data flow

One student has four assessment rows per year. The pipeline groups them before joining attendance, so each student's attendance contributes once to the school totals.

```mermaid
flowchart TB
    Generate[Seeded generator] --> Raw
    Replay[Read-only snapshot] --> Raw
    Raw[(RAW: seven source tables)] --> Extract[Select academic year]
    Extract --> Stage[STAGE: normalize and check keys]
    Stage -->|Invalid rows| Reject[Reject and duplicate tables]
    Stage --> Scores[Aggregate tests by student and year]
    Stage --> Other[Enrollment, attendance and graduation]
    Scores --> Join[Join student and school records]
    Other --> Join
    Join --> History[Resolve dimension versions]
    History --> Facts[(DW: append annual facts)]
    Stage -->|Subject scores| Facts
    Join --> Student[MART.student_year]
    Facts --> School[MART.school_year]
    School --> Export[data.csv]
    School --> Stats[Statistical checks]
```

The seven inputs cover districts, schools, students, enrollment, attendance, graduation and assessments. See the [data dictionary and run profiles](docs/education-etl.md) for keys, denominators and replay instructions.

## Star schema

Three fact tables share student, school and year dimensions. Only assessments use the subject dimension. Grade belongs to the annual enrollment record. The diagram shows selected columns.

```mermaid
erDiagram
    DIM_STUDENT ||--o{ FACT_ENROLLMENT : enrolls
    DIM_SCHOOL ||--o{ FACT_ENROLLMENT : hosts
    DIM_YEAR ||--o{ FACT_ENROLLMENT : dates
    DIM_STUDENT ||--o{ FACT_ASSESSMENT : takes
    DIM_SCHOOL ||--o{ FACT_ASSESSMENT : administers
    DIM_YEAR ||--o{ FACT_ASSESSMENT : dates
    DIM_SUBJECT ||--o{ FACT_ASSESSMENT : classifies
    DIM_STUDENT ||--o{ FACT_GRADUATION : completes
    DIM_SCHOOL ||--o{ FACT_GRADUATION : reports
    DIM_YEAR ||--o{ FACT_GRADUATION : dates
    DIM_STUDENT {
        int student_sk PK
        int student_id
    }
    DIM_SCHOOL {
        int school_sk PK
        int school_id
        string school_name
        int valid_from
        int valid_to
    }
    DIM_YEAR {
        int year_sk PK
        int academic_year
        int pass_score
        float min_attendance
    }
    DIM_SUBJECT {
        int subject_sk PK
        string subject
    }
    FACT_ENROLLMENT {
        int grade
        int days_present
        int days_possible
    }
    FACT_ASSESSMENT {
        float score
        int passed
    }
    FACT_GRADUATION {
        int graduated
    }
```

School history uses **SCD Type 2**. A name or district change creates a new surrogate key. Older facts retain the previous key. Each year stores its own [score and attendance thresholds](config/rules.csv). Supply `-PreviousRun` to extend a [warehouse snapshot](docs/warehouse.md). A default run starts a separate snapshot.

## CI/CD workflow

[GitHub Actions](.github/workflows/sas-ci.yml) runs static checks on Linux. The self-hosted Windows runner requires the `sas` label and a licensed SAS installation. Fork pull requests never run on the self-hosted machine.

```mermaid
flowchart TB
    Event[Pull request, main push or manual run] --> Lint[Linux: lint and Python tests]
    Lint -->|Pass| Eligible{SAS enabled and trusted event?}
    Eligible -->|Yes| Run[Windows: SAS batch and Python checks]
    Eligible -->|No| Fallback[Static checks only or main release artifact]
    Run -->|Pass| Tests[Replay, history and fault tests]
    Run -.-> Artifacts[Upload run evidence]
    Tests -.-> Artifacts
    Tests -->|Pass| Main{Push to main?}
    Main -->|No| Done[CI complete]
    Main -->|Yes| Approval[Production approval]
    Approval --> Release[Copy versioned release]
    Release --> Smoke{Release smoke test}
    Smoke -->|Pass| Live[Update CURRENT.txt and PREVIOUS.txt]
    Smoke -->|Fail| Keep[Keep current release]
```

A failed required check stops deployment. When `SAS_RUNNER` is disabled, main pushes package source files only. [Manual rollback](.github/workflows/rollback.yml) uses the production environment. The release pointer `CURRENT.txt` selects a code version. The annual pointer `LATEST.txt` selects a successful data snapshot.

## Test results

These are recorded results for specific commits. Each link opens the corresponding successful GitHub Actions run, including the release smoke test.

| Release | What was verified | Result |
| --- | --- | --- |
| [Phases 1–3 · fda5482](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions/runs/50055131585) | Local SAS 9.4 M7 and Windows CI | 13 original examples plus the education driver passed. Two seeded unit runs and a replay produced identical CSV hashes locally. |
| [Phase 4 · 9790137](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions/runs/50057209097) | Three annual loads | School 1 changed from key 1 to 51 in 2027. The unchanged 2028 snapshot retained 51 school versions across 50 schools. |
| [Phase 5 · d1bc5b5](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions/runs/50058859751) | Severity and failure handling | 39 checks passed on clean data. A 2% school-name missing rate warned. A 20% rate blocked publication. |
| [Phase 6 · 3389093](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions/runs/50060576340) | SAS and independent Python calculations | 6 of 6 statistics passed with `SYSINFO=0`. A slope changed by 0.01 triggered `SYSINFO=4096` and blocked publication even though all data checks passed. |

**Scale test.** The [original ETL benchmark](docs/education-etl.md#validation-evidence) processed one million students and four million assessments in 25.41 seconds of local SAS time. It predates the warehouse and statistical checks. The default CI profile uses 1,000 students and 50 schools.

**Statistical evidence.** The [Phase 6 reference](expected/ci_2026.csv) covers N, mean score, sample standard deviation, intercept, slope and R squared. The largest absolute difference between SAS and Python was 5.33 × 10⁻¹³ against a [tolerance](config/stat_tolerance.csv) of 10⁻⁸. Counts must match exactly. Other profiles, years, seeds and replay inputs use dynamic checks described in [statistical validation](docs/statistics.md).

## Production monitoring

[Open the monitoring guide](docs/monitoring.md). Download the phase13-history artifact from [GitHub Actions](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions) for the offline dashboard, SQLite backup and JSON snapshot. The history covers six performance metrics, per-agent token costs, data quality and production smoke tests.

## Phase 12 evaluation dashboard

[Open the evaluation and download its dashboard](https://github.com/jingzhanAI/SAS-Agentic-AI-system/tree/7eb387b9c51a40abc7426fe42fbb9e9803b8f09f/evaluation/phase12). Six program families cover classification, growth, summary statistics, ranking, macro eligibility and SQL joins. Forty development cases and twenty held-out cases passed the local Claude Pro study. The study measures bounded slot selection. Cost and timing exclude one unrecorded failed request.

The Windows SAS job evaluates the pinned decisions with public replay inputs and uploads phase12-observability for 30 days. Open dashboard.html locally or read report.json. Replay requires no Claude credentials. The private study seed is excluded from both repositories.

## Live repair evaluation

Five synthetic SQL faults were repaired in isolated local SAS sessions with Claude Pro. All five matched hand-calculated results. A separate bad patch ran cleanly but failed the independent review and PROC COMPARE. Mean recovery was 11.656 seconds across this small fixture set. [Read the methodology and token costs](https://github.com/jingzhanAI/SAS-Agentic-AI-system/blob/6b308b99863001983209958de3c5f5a30ba58c8f/evaluation/phase11.md).

Windows CI replays the pinned decisions with SAS after the Phase 10 gate. Both the five positive cases and the deliberately biased join must produce the expected outcomes. The phase11-evaluation artifact contains fresh execution results. No subscription, API key or model-generated executable text enters CI.

## Performance engineering

The [eight-round benchmark](docs/performance.md) uses a separate synthetic graduating class calibrated to Texas district participation patterns. All 88 exact comparisons passed. SQL had the lowest median full join time (0.4755 s). Hash won three rounds. Indexing helped selective requests, CHAR compression saved 35.3% of disk space and two concurrent SAS sessions reduced median schedule time by 9.3%. [Download PDF](docs/benchmark/benchmark.pdf) or inspect the [trial timings](docs/benchmark/trials.csv).

## Recovery and large-sample demonstration

Use a stable JobId to resume a failed SAS batch, statistical validation, ODS or publication step. [Recovery instructions](docs/recovery.md) include fault injection and data rollback. The **education-reports-100k** Actions artifact includes 100,000 synthetic students across 500 schools and 50 districts. The [college admissions simulation](docs/admissions.md) uses five aggregate participation bands calibrated on three Class of 2025 district workbooks.

## Education reports

After the data and statistical gates pass, a second SAS session reads the marts in read-only mode. Download the **education-reports** artifact for a five-page executive PDF, a six-sheet Excel workbook and an offline school dashboard. The [reporting guide](docs/reporting.md) explains the denominators, filters and publication checks.

![Executive report preview for the 100,000-student synthetic cohort](docs/images/education-overview.png)

## Run locally

Use Windows PowerShell with SAS 9.4, SAS/STAT and Python 3.10 or later. Set `SAS_EXE` and `STAT_PYTHON` to the executable paths if automatic discovery fails. Run from the repository root.

```powershell
# Run the education pipeline for 100 students
powershell -NoProfile -File ci/run_sas.ps1 -EducationOnly -ProfileName unit

# Run the full CI profile with the fixed statistical reference
powershell -NoProfile -File ci/run_sas.ps1

# Exercise replay, school history, quality gates and statistical failures
powershell -NoProfile -File tests/test_education.ps1
```

| Output | Where to look |
| --- | --- |
| Batch logs and tests | `ci_out/sas.log`, `ci_out/summary.txt`, `ci_out/junit.xml` |
| Annual tables and reports | `ci_out/education/<year>/<run_id>/` contains RAW, STAGE, DW, MART and [school data](data/sample/school_year_2026.csv) |
| Quality and statistical decisions | `dq_report.csv`, `dq_result.json` and, when validation runs, `stat_result.json` |
| Agent inputs | [Evidence contract](docs/quality.md) and the `quality-agents` Actions artifact |

**Use synthetic data only.** The workflow uploads raw and staged tables along with diagnostics. Keep student records and credentials out of CI artifacts.

## Project history

The [original automation pilot](docs/automation-pilot.md) preserves the GitHub demonstrations, repair-agent experiments, deployment screenshots and GitLab results. See also the [GitLab migration notes](docs/moving-from-gitlab-to-github.md), [integration tests](tests/test_education.ps1) and [statistical tests](tests/test_statistics.py).

*Jing Zhan*
