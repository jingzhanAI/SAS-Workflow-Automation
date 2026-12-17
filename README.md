# SAS Workflow Automation | Education ETL, Data Warehouse and CI/CD

Build a reproducible annual education dataset with SAS 9.4. Generate or replay seven synthetic source tables, validate keys and values, and publish student-year and school-year tables. The existing SAS examples, pull request checks, approval process and release rollback remain available.

[System design and data dictionary](docs/education-etl.md) ? [SAS driver](main.sas) ? [Sample school report](data/sample/school_year_2026.csv) ? [39 checks](data/sample/checks_2026.csv)

## Phase 6 | Statistical validation

[Statistical framework](docs/statistics.md) | [SAS macros](macros/03_statistics.sas) | [Expected results](expected/ci_2026.csv) | [Python validator](ci/stat_validate.py)

SAS/STAT and Python 3.10+ are required. The runner checks six school-level statistics before publishing. Set STAT_PYTHON to the Python executable if needed.

## Phase 5 | Data quality

[Macro library](macros/01_controls.sas) | [Quality gate and agent interface](docs/quality.md) | [Example report](data/sample/dq_report_2026.csv)

The SAS job checks 39 required outcomes. Critical violations block publication. Warnings remain visible in the job summary. Each run produces structured evidence for five agent roles.

## Phase 4 | Education warehouse

[Star schema, history and annual policies](docs/warehouse.md) | [Business rules](config/rules.csv)

## Quick start

From Windows PowerShell in this repository with SAS 9.4, SAS/STAT and Python installed, run one of these commands.

```powershell
# Education pipeline only, 100 synthetic students
powershell -NoProfile -File ci/run_sas.ps1 -EducationOnly -ProfileName unit

# Full CI run, including the original numbered programs and 1,000 synthetic students
powershell -NoProfile -File ci/run_sas.ps1

# Release smoke test, replay, failure cases and annual partition isolation
powershell -NoProfile -File tests/test_education.ps1
```

The runner prints a unique output folder for every run. Find the current school CSV at
`ci_out/education/<year>/<run_id>/data.csv` using the run ID in that year's `LATEST.txt`.
The annual school table reports enrollment, test counts, average scores and pass, attendance and graduation rates.
All indicators are illustrative. Use synthetic data only.

## Education system design

| Layer | Implementation |
| --- | --- |
| Configuration | [config](config/) sets the year, seed, population and descriptive business rules |
| Extract | [01_extract](src/01_extract/) generates raw tables or replays an existing SAS snapshot |
| Stage | [02_stage](src/02_stage/) standardizes fields, validates domains and captures duplicates |
| Transform and load | [03_transform](src/03_transform/) validates joins, computes indicators and loads SAS tables and CSV |
| Controls | [macros](macros/) records reconciliation results and blocks invalid loads |

The [local test record](docs/education-etl.md#validation-evidence) includes a million-student run with four million assessments. The default CI profile stays small. New SAS modules are linted in driver order and packaged with both Windows and artifact releases. The repair agent retains its original write boundary of numbered root programs. Changes to education logic and controls require human review.

## Existing automation and release workflow

**CI/CD for SAS 9.4 programs, with an AI repair agent and a controlled release process.**

Many developers submit SAS programs. A pipeline checks every pull request, runs the programs in real SAS, and only then lets a person merge and release. When a check fails, an AI agent (Claude) reads the logs and proposes a fix, but a person still decides what is merged and what goes live.

> **Principle: AI proposes, people merge, scripts deploy.**

## Introduction

In many SAS teams, programs are checked, run and released by hand: someone opens SAS, runs the programs in order, reads the log and copies files to a shared folder. With several people working at once this is slow, and mistakes slip through.

This project started with one question: **can a CI/CD pipeline check, run and deploy SAS programs submitted by many developers, and make the process faster, simpler and less error-prone?** It was first piloted on GitLab and then rebuilt on GitHub Actions, where two more questions were added:

1. **Can an AI agent fix the routine failures?** The SAS Repair Agent reads a failing pull request, finds the cause, commits a small fix and waits for the checks, with guardrails that are enforced in code, not in the prompt.
2. **Can releases be made safe?** Deployments need an approval, are smoke-tested before they go live, and can be rolled back in one step.

To test all of it, ten simulated developers (a Python script using the GitHub API) submit SAS code to one repository, some with deliberate mistakes, while I act as the maintainer who reviews and merges.

| Layer | What it does | Where |
| --- | --- | --- |
| **CI** | Lint rules R1–R6 in seconds, then all programs run in **one** SAS session on a self-hosted Windows runner | `.github/workflows/sas-ci.yml`, `ci/` |
| **Repair agent** | Reads CI logs of a failing PR, commits a minimal fix, retries up to 3 times, or gives up and asks a person | `agents/` |
| **CD** | Approval, versioned release folders, smoke test, one-step rollback | `sas-ci.yml`, `rollback.yml` |

## How it works

```mermaid
flowchart LR
    A["Developer opens a pull request"] --> B["sas_lint: rules R1-R6"]
    B -->|pass| C["sas_run: all programs in one SAS session"]
    B -->|fail| R
    C -->|fail| R["SAS Repair Agent: proposes a fix commit"]
    R --> B
    C -->|pass| H["A person reviews and merges"]
    H --> D["deploy_local: waits for approval"]
    D --> S["Smoke test in the release folder"]
    S -->|pass| L["CURRENT.txt points to the new release"]
    S -->|fail| X["Release marked FAILED, production unchanged"]
    L -.-> RB["Rollback workflow"]
```

| Job | Runs on | What it does |
| --- | --- | --- |
| `sas_lint` | GitHub-hosted runner (Linux, Python) | Checks the team rules without needing SAS |
| `sas_run` | Self-hosted Windows PC with SAS 9.4 | Runs **all** programs in order in **one** session; any `ERROR` in the log fails the job, and each log line is credited to its program |
| `deploy_local` | Same PC, only after a merge to `main`, after approval | Copies the programs to `releases\<sha>`, smoke-tests that copy, and only then points `CURRENT.txt` at it |
| `rollback` | Same PC, started by hand | Points `CURRENT.txt` back at an earlier release |

**Lint rules**

| Rule | Checks |
| --- | --- |
| R1 | File names look like `NN_name.sas` (warning only) |
| R2 | Each program starts with a `/* header comment */` |
| R3 | No hard-coded personal paths (`/home/...`, `C:\...`) |
| R4 | Every `DATA` or `PROC` step is closed with `run;` or `quit;` |
| R5 | Every WORK dataset a program reads is created by an earlier program |
| R6 | No operating-system or network statements (`X`, `SYSTASK`, `PIPE`, `FILENAME URL`, `PROC HTTP`, ...) |

Why one session matters: SAS programs form a chain linked by WORK datasets. Testing files one by one misses broken links.

## Demo on GitHub

Screenshots are from this repository's pull requests and Actions runs.

### 1. A self-hosted runner with SAS

The Windows PC that has SAS 9.4 is registered as the runner `sas-zj` (labels `self-hosted`, `Windows`, `X64`, `sas`).

![Self-hosted runner sas-zj, idle](docs/images/gh-01-runner-idle.png)

### 2. Every run leaves a readable summary

The `sas_run` job writes one PASS/FAIL line per program to the run page. This is an early run with nine programs.

![sas_run summary: 9 programs, 0 failed](docs/images/gh-02-run-summary.png)

### 3. Lint catches a conflict that Git cannot see

One developer renamed a dataset (`class_clean` to `class_prep`). Git reported no conflict, because it compares text, not meaning, but several programs still read the old name. Rule R5 failed the pull request in 6 seconds, before SAS was started.

![sas_lint log: R5 errors, programs still read work.class_clean](docs/images/gh-03-lint-blocks-logical-conflict.png)

### 4. Fix, re-run, go green

The failed run (red) was followed by a fix on the same branch (green), and then the merges to `main`.

![Workflow runs: a red run, a fix, then green merges](docs/images/gh-04-runs-list.png)

### 5. A real merge conflict

Two developers changed the same line of `PROJECT_NOTES.md`. GitHub cannot merge it on its own, so a person resolves it.

![Conflict editor for PROJECT_NOTES.md](docs/images/gh-05-merge-conflict.png)

### 6. Pull requests for the repair agent

Four pull requests with bugs that have no prepared fix. Two are red (`#15`, `#16`). Note that `#14` is green although it contains a typo (`tabels`): SAS silently corrects it and prints only a `WARNING`, so CI passed. That typo was found later in a release summary and fixed by hand (see [What I learned](#what-i-learned)).

![Four open pull requests: two red, two green](docs/images/gh-06-agent-test-prs.png)

### 7. The agent knows when to stop

When the agent cannot fix something safely, it comments on the pull request instead of guessing. This one (`#18`, a variable rename) was left for a person because the pull request branch was behind `main` and the agent could not see the failing programs. That led to a fix: the agent now brings the branch up to date first (see below).

![Agent comment on PR 18: could not fix this](docs/images/gh-07-agent-gave-up.png)

### 8. The pull request history

Merged pull requests are purple, closed-without-merging are red. The red ones are the agent tests: they must never be merged.

![Pull request history](docs/images/gh-08-pr-history.png)

## The SAS Repair Agent

`agents/repair_agent.py` takes one pull request number. For that pull request it loops, at most 3 times:

1. Read the CI logs of the failed jobs (trimmed to the error lines).
2. Let the model look at the SAS files with tools: `list_files`, `read_file`, `write_file`, `finish`, `give_up`.
3. Check the staged change against the guardrails.
4. Commit the fix to the pull request branch, wait for the CI result, and retry with the new failure if it still fails.
5. If it cannot fix it safely, comment on the pull request and stop.

If the pull request branch is behind `main`, the agent first merges `main` into it (what the "Update branch" button does) and waits for CI to run again. CI tests the pull request *merged into* `main`, so a stale branch hides files from an agent that reads only the branch.

**The model only decides what to change. Everything risky is plain Python:**

| Guardrail | Enforced by |
| --- | --- |
| Only existing `NN_name.sas` files in the repository root can be edited (never workflows, CI scripts or notes) | `agents/guardrails.py` |
| No OS-command or network statements (same list as lint rule R6) | `agents/guardrails.py` |
| A fix may not delete most of a program | `agents/guardrails.py` |
| At most 3 attempts; same-repository pull requests only; closed pull requests refused | `agents/repair_agent.py` |
| The agent never merges a pull request and never writes to `main` (it only updates the pull request branch) | by design: it has no merge call |

Each run appends one line to `repair_log.jsonl` (outcome, attempts, tokens, seconds, whether the branch was updated).

### Example runs

A pull request that was behind `main`, with a missing `run;` and a variable that another pull request had just renamed:

```
> python agents\repair_agent.py --pr 24
agent-test/stale-report is 2 commit(s) behind main; merging main into it first...
  updated to c7fbbdd; CI will run again.
PR #24: checks are not finished yet, waiting...

Attempt 1/3 on PR #24
  proposes a change to 18_band_report.sas
    --- 18_band_report.sas
    +++ 18_band_report.sas
    @@ -2,5 +2,7 @@
     proc freq data=work.class_bmi noprint;
    -  tables BMI_Group / out=work.band_counts;
    +  tables BMI_Band / out=work.band_counts;
    +run;
    +
     proc print data=work.band_counts;
    -  var BMI_Group count;
    +  var BMI_Band count;
     run;

  committed 3bd6971, waiting for the checks...

Result for PR #24: fixed - Added the missing run; after the PROC FREQ step, which fixes the R4
lint failure. The program also referenced BMI_Group, but 02_bmi.sas creates BMI_Band, so I changed
both references. ...
```

A pull request that reads a dataset that does not exist. The right answer is to ask a person, not to invent a dataset:

```
> python agents\repair_agent.py --pr 20
Attempt 1/3 on PR #20
The agent gave up: 16_sales_summary.sas reads sashelp.sales_2026, which does not exist. SASHELP is
a read-only system library. No program in the repo creates a sales_2026 dataset (or any sales or
revenue data) ... Pointing it at a made-up or unrelated dataset would be a guess. Please ask Fay
where the sales data should come from.
```

### What I tested

| Test pull request | Planted problem | Result |
| --- | --- | --- |
| `#15` merge | `MERGE ... BY Age` on unsorted data | Fixed in 1 attempt (added sorting, merged by `Name`) |
| `#16` means | `var BMI_Score`, a variable that does not exist | Fixed in 1 attempt (`BMI`) |
| `#17` save | Hard-coded `C:\temp\...` library path | Fixed in 1 attempt, but the fix is questionable (the library points at the WORK folder), so a person must review |
| `#19` top 5 | Missing `run;`, then a wrong column name | Fixed in 1 attempt (both) |
| `#20` revenue | Reads a dataset that does not exist | **Gave up correctly** and asked a person |
| `#21` cleanup | `x "dir";` (blocked by R6) | Fixed in 1 attempt with `dopen`/`dread`, which passes the rule but still reads the folder: a person must judge it |
| `#18` rename | `BMI` renamed in `02`, other programs still read it | First run: gave up, the branch was behind `main`. After the "update branch" step: fixed in 1 attempt (`12` and `13`; `08` was already fixed in the first run) |
| `#24` stale branch | Missing `run;` plus a variable renamed on `main` | Updated the branch itself, then fixed in 1 attempt |

A green pipeline is not proof of a good fix, and the same bug can get a different fix on different runs. That is why the agent never merges.

## Controlled releases (CD)

| Step | What happens |
| --- | --- |
| Approval | The `production` environment requires a reviewer, so a merge to `main` waits until a person approves the deployment |
| Versioned release | Programs are copied to `C:\sas_prod\releases\<sha>`; old releases are never changed |
| Smoke test | The programs in the release folder are run in SAS. If this fails, the folder is renamed `<sha>-FAILED` and production stays on the previous release |
| Go live | `CURRENT.txt` is set to the new release and the old one is saved in `PREVIOUS.txt` |
| Rollback | **Actions > Rollback production > Run workflow**. Leave `sha` empty for the previous release, or enter a release folder name |

A rollback, as seen on the PC (the numbers are release names, i.e. commit short names):

```
> Get-Content C:\sas_prod\CURRENT.txt
d8a874c
> Get-Content C:\sas_prod\PREVIOUS.txt
a1a181f

(Rollback production, sha left empty, approved)

> Get-Content C:\sas_prod\CURRENT.txt
a1a181f
> Get-Content C:\sas_prod\PREVIOUS.txt
d8a874c
```

Each release folder also keeps the smoke-test log (`ci_out\summary.txt`) as evidence of what was run.

## What I learned

- **A green pipeline only proves that the checks which ran passed.** A misconfigured variable skipped SAS and the pipeline was still green. Fix: write down which checks are expected; a missing check is a failure.
- **SAS accepts code a team should reject.** A misspelled keyword (`tabels`) is silently corrected and only warned about, so CI passed and the typo was released. Many SAS problems appear only as `NOTE`s or `WARNING`s, so log validation should look for them too.
- **Test the chain, not single files.** Run the whole program chain on every change, in one session.
- **Test what CI tests.** CI runs the pull request merged into `main`. An agent (or a person) that reads only the branch sees something different.
- **Rules can block wording, not intent.** The agent replaced a forbidden `x "dir"` with `dopen`/`dread`, which passes the rule but still reads the folder. Guardrails need a human review behind them.
- **Let the agent say "I cannot".** The most useful result of the test set was the pull request where the agent refused to guess.
- **Deploy with plain scripts, not with an agent.** Deployment should be repeatable and reversible, so each release gets its own folder and rollback only moves a pointer.
- **Treat settings as code.** Two small configuration details silently disabled SAS testing.

## Limits

- This is a pilot on a one-person repository with simulated developers and small programs (`sashelp.class`), not a measurement of a real team.
- The agent was tested on a small set of cases, not on many repeats. Results vary between runs.
- The agent runs from my PC, not inside GitHub Actions. Moving it there would call for short-lived credentials instead of a long-lived API key.
- The guardrails are pattern-based (see the `dopen` example). They reduce risk but do not remove the need for review.
- One PC runs one SAS job at a time, and the local release folder stands in for a real production server. The same design can scale with more runners, or deploy to SAS Viya.
- The smoke test mostly repeats the CI run when production is on the same machine. It becomes more valuable when production is elsewhere.

## Runner setup

1. **Register the self-hosted runner** on the Windows PC with SAS 9.4 and give it the labels `sas,windows`. Run it as a service under the Windows account that holds the SAS licence.
2. **Set repository variables:** `SAS_RUNNER=yes` (switches the SAS jobs on), and optionally `SAS_EXE`, `PROD_DIR` (default `C:\sas_prod`) and `FAIL_ON_WARNING`.
3. **Protect `main`:** require a pull request and the checks `sas_lint` and `sas_run`. Add a required reviewer to the `production` environment.
4. **Try it locally first** (PowerShell, from the repository folder):
   ```powershell
   python ci\lint_sas.py
   powershell -ExecutionPolicy Bypass -File ci\run_sas.ps1
   ```
5. **Play the team:** `python tools\simulate_team.py --team` lists the developers; `--wave 1` to `--wave 6` open their pull requests (waves 4 to 6 are for the agent).
6. **Run the agent** on a failing pull request:
   ```powershell
   pip install -r agents\requirements.txt
   $env:GITHUB_TOKEN = "github_pat_..."     # this repository only: Contents and Pull requests read/write, Actions read
   $env:ANTHROPIC_API_KEY = "sk-ant-..."
   python agents\repair_agent.py --pr 24 --dry-run   # show the proposed fix, commit nothing
   python agents\repair_agent.py --pr 24             # commit it
   ```
7. **Unit tests** (a fake GitHub and a fake model, no network): `python -m unittest discover -s tests`.

Details: [agents/README.md](agents/README.md) and [docs/moving-from-gitlab-to-github.md](docs/moving-from-gitlab-to-github.md).

## Safety and licensing

- **Never put tokens or API keys in the repository, in a screenshot or in chat.** Use a fine-grained token limited to this repository, a separate API key with a monthly spend limit, and delete both when the demo is over.
- **Self-hosted runners and public repositories:** a pull request can change the code that runs on your machine. The `sas_run` job runs only for same-repository pull requests. Keep fork pull requests away from the SAS runner.
- **SAS is licensed software.** It is not included here, and GitHub-hosted runners do not have it. Only sample data (such as `sashelp.class`) is used.

## Repository contents

| Path | Purpose |
| --- | --- |
| `.github/workflows/sas-ci.yml` | The pipeline: `sas_lint`, `sas_run`, `deploy_local`, `deploy_artifact` |
| `.github/workflows/rollback.yml` | Manual rollback of production |
| `ci/lint_sas.py` | Lint rules R1–R6 (Python, no SAS needed) |
| `ci/run_sas.ps1` | Runs all programs in one SAS session, reads the log, writes `ci_out/` |
| `agents/` | The SAS Repair Agent (`repair_agent.py`, `guardrails.py`, `github_api.py`, `logs.py`) |
| `tests/` | Unit tests for the agent, with a fake GitHub and a fake model |
| `tools/simulate_team.py` | Plays the ten developers through the GitHub API, in 6 waves |
| `01_prep.sas`, `02_bmi.sas`, ... | The SAS programs (sample data `sashelp.class`) |
| `docs/` | GitLab to GitHub notes and the original pilot report |

<details>
<summary><b>The original pilot on GitLab (screenshots and results)</b></summary>

The pipeline was first built and tested as a pilot on **GitLab CI/CD** with a self-hosted Windows runner that has SAS 9.4. The screenshots below come from that pilot (merge request = pull request). Avatars and the SAS licence site number are blurred.

### 1. Setting up: the first pipelines pass

After the pipeline file and baseline programs were merged, the `main` pipeline ran every stage.

![Pipelines list: all stages passed after merging the setup branch](docs/images/02-first-pipelines.png)

### 2. Clean work goes through

Three developers submitted clean features (age bands, height/weight summary, BMI histogram). Each merge triggered its own deployment.

![Three merges to main, each followed by its own pipeline](docs/images/03-clean-merges-deploy.png)

### 3. Defects are stopped at the lint stage

Four developers submitted planted mistakes:

| Developer | Planted problem | Caught by |
| --- | --- | --- |
| Jia | Misspelled column `Heigth_cm` | `sas_run`: SAS reported the missing column |
| Chen | Missing `run;` | `sas_lint` (R4) |
| Dana | Hard-coded home path | `sas_lint` (R3) |
| Ivan | No header comment | `sas_lint` (R2) |

When lint fails, SAS is never started (the second stage shows as skipped), so feedback comes in about 15 seconds.

![Failed pipelines stop at lint, SAS run skipped](docs/images/04-lint-failures.png)

The failed job log tells the developer exactly which rule broke and where:

![Failed sas_lint job log](docs/images/05-lint-job-log.png)

### 4. Fix, re-run, go green

The fix for a SAS error is an ordinary commit on the same branch. Here the misspelled column is corrected to `Height_cm`:

![Merge request diff with the corrected column name](docs/images/06-fix-merge-request.png)

Each fix triggers a new pipeline, and all of them turn green:

![All fixed pipelines passed](docs/images/07-fixes-turn-green.png)

### 5. Versioned releases make rollback trivial

Every release goes into its own folder. The upper window below is an older release, still reading `work.class_clean`; the lower window is the latest release, reading `work.class_prep`. Old releases stay unchanged.

![Older and latest release of the same program side by side](docs/images/08-release-and-rollback.png)

### Results of the pilot

| Measure | Result |
| --- | --- |
| Pull requests from the ten simulated developers | 11, all tested automatically before merging |
| Problems planted / caught | 6 / 6 (four defects, one text conflict, one logical conflict) |
| Problems that reached a release | 0 |
| Time per pipeline | 12–18 s when a rule failed; 24–46 s including the SAS run |
| Manual SAS runs or file copies | 0: every merge deployed automatically |

</details>

## Next: applied statistics on the same pipeline

The original SASHELP.CLASS programs are deliberately small. The same lint and run jobs are meant to protect statistical work, for example:

- descriptive statistics and confidence intervals (`PROC UNIVARIATE`, `PROC MEANS`);
- regression and diagnostics (`PROC REG`, `PROC GLM`, `PROC LOGISTIC`), and mixed models (`PROC MIXED`);
- a macro library of data checks (missing rates, ranges, duplicate keys, join row counts) with severity levels *critical / warning / info*;
- unit tests with `PROC COMPARE` against saved expected datasets, and "independent calculation" checks that compute a key estimate two ways;
- a reproducible ODS report produced by the pipeline.

*Author: Jing Zhan*
