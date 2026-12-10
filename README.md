# SAS Workflow Automation (CI/CD for SAS)

Automatically check, run and release **SAS 9.4** programs written by many developers — with a pull-request pipeline that catches coding-standard violations, log errors and broken dependencies *before* anything reaches a release.

> **Where this stands.** The pipeline was built and tested as a pilot on **GitLab CI/CD** with a self-hosted Windows runner that has SAS 9.4. The screenshots below come from that pilot. This repository contains the **GitHub Actions port** of the same pipeline (workflow, lint script, SAS runner script, baseline programs and the script that plays the ten developers). It has not yet been run end to end with SAS on GitHub, so no GitHub screenshots are shown. See [Moving the SAS CI/CD pilot from GitLab to GitHub](docs/moving-from-gitlab-to-github.md) for the set-up steps.

## Introduction

In many SAS teams, programs are checked, run and released by hand: someone opens SAS, runs the programs in order, reads the log and copies files to a shared folder. With several people working at once this is slow, and mistakes slip through.

This project asks one question: **can a CI/CD pipeline check, run and deploy SAS programs submitted by many developers, and make the process faster, simpler and less error-prone?**

To test it, ten simulated developer agents (a Python script using the Git hosting API) submitted SAS code to one repository, some with deliberate mistakes, while I acted as the maintainer who reviews and merges.

## How it works

![Workflow: pull request, lint, SAS run, review, merge, deploy](docs/images/01-workflow-github.png)

| Job | Runs on | What it does |
| --- | --- | --- |
| `sas_lint` | Cloud runner (Linux, Python) | Checks team rules R1–R5 in seconds, without needing SAS |
| `sas_run` | Self-hosted Windows PC with SAS 9.4 | Runs **all** programs in order in **one** SAS session; any `ERROR` in the log fails the job, and each log line is attributed to its program |
| `deploy_local` | Same PC, only after merge to `main` | Copies the programs into a new versioned release folder (`releases\<commit>`) and records the current version, so rollback is just pointing back |

**Lint rules**

| Rule | Checks |
| --- | --- |
| R1 | File names look like `NN_name.sas` (warning only) |
| R2 | Each program starts with a `/* header comment */` |
| R3 | No hard-coded personal paths (`/home/...`, `C:\...`) |
| R4 | Every `DATA` or `PROC` step is closed with `run;` or `quit;` |
| R5 | Every WORK dataset a program reads is created by an earlier program |

Why running everything in one session matters: SAS programs form a chain linked by WORK datasets. Testing files one by one misses broken links.

## Demo: the pilot, step by step

Screenshots are from the GitLab pilot (merge request = pull request). Avatars and the SAS licence site number are blurred.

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
| Jia | Misspelled column `Heigth_cm` | `sas_run` — SAS reported the missing column |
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

### 5. A logical conflict Git cannot see

One developer renamed a dataset (`class_clean` → `class_prep`). Git reported no conflict, because it compares text, not meaning — but five programs still read the old name. Rule R5 caught it. Only after every program was updated did the pipeline pass.

### 6. Versioned releases make rollback trivial

Every release goes into its own folder. The upper window below is an older release, still reading `work.class_clean`; the lower window is the latest release, reading `work.class_prep`. Old releases stay unchanged.

![Older and latest release of the same program side by side](docs/images/08-release-and-rollback.png)

## Results

| Measure | Result |
| --- | --- |
| Pull requests from the ten simulated developers | 11, all tested automatically before merging |
| Problems planted / caught | 6 / 6 (four defects, one text conflict, one logical conflict) |
| Problems that reached a release | 0 |
| Time per pipeline | 12–18 s when a rule failed; 24–46 s including the SAS run |
| Manual SAS runs or file copies | 0 — every merge deployed automatically |

**Limits:** one PC runs one SAS job at a time, and the local release folder stands in for a real production server. The same design can scale with more runners or deploy to SAS Viya.

## What I learned

- **A green pipeline only proves that the jobs which ran passed.** A misconfigured variable skipped SAS and the pipeline was still green. Fix: write a table of expected checks; a missing check counts as a failure.
- **SAS accepts code a team should reject.** A missing `run;` produced no `ERROR`. Many SAS problems appear only as `NOTE`s (uninitialized variables, repeated BY values in `MERGE`, type conversions), so log validation should scan for dangerous notes too.
- **Test the chain, not single files.** Run the whole program chain on every change.
- **Treat settings as code.** Two small configuration details silently disabled SAS testing.
- **Make outputs immutable.** Versioned release folders turned rollback into a one-step action.

## Next: applied statistics on the same pipeline

The pilot programs are deliberately small (`sashelp.class`). The same lint and run jobs are meant to protect statistical work, for example:

- descriptive statistics and confidence intervals (`PROC UNIVARIATE`, `PROC MEANS`);
- regression and diagnostics (`PROC REG`, `PROC GLM`, `PROC LOGISTIC`), and mixed models (`PROC MIXED`);
- a macro library of data checks (missing rates, ranges, duplicate keys, join row counts) with severity levels *critical / warning / info*;
- unit tests with `PROC COMPARE` against saved expected datasets, and "independent calculation" checks that compute a key estimate two ways;
- a reproducible ODS report produced by the pipeline.

## Repository contents

| Path | Purpose |
| --- | --- |
| `.github/workflows/sas-ci.yml` | The pipeline (GitHub Actions) |
| `ci/lint_sas.py` | Lint rules R1–R5 |
| `ci/run_sas.ps1` | Runs all programs in one SAS session and reads the log |
| `01_prep.sas`, `02_bmi.sas` | Baseline SAS programs (sample data `sashelp.class`) |
| `tools/simulate_team.py` | Plays the ten developers through the GitHub API |
| `docs/moving-from-gitlab-to-github.md` | GitLab → GitHub mapping, set-up steps, how to run the ten developers |

## From GitLab to GitHub

The SAS side is unchanged; only the pipeline file and the developer simulator are platform-specific.

| GitLab pilot | GitHub version |
| --- | --- |
| `.gitlab-ci.yml` | `.github/workflows/sas-ci.yml` |
| Merge request | Pull request |
| Protected `main` + "Pipelines must succeed" | Branch protection with required status checks |
| Runner tags `sas, windows` | Self-hosted runner labels `self-hosted, windows, sas` |
| CI/CD variables (`SAS_RUNNER`, `SAS_EXE`) | Repository variables |
| `resource_group: production` | `concurrency: group: production` |
| Artifacts + JUnit report | `actions/upload-artifact` + run summary |

Full details and set-up steps: [docs/moving-from-gitlab-to-github.md](docs/moving-from-gitlab-to-github.md).

## Notes on safety and licensing

- **Self-hosted runners and public repositories:** a pull request can change the code that runs on your machine. Keep fork pull requests away from the SAS runner.
- **SAS is licensed software.** It is not included here, and GitHub-hosted runners do not have it. Only sample data (such as `sashelp.class`) is used.

## Tech

SAS 9.4 (Base), Python 3 (lint script and agent simulator), PowerShell (SAS batch runner), Git hosting CI/CD, self-hosted Windows runner.

*Author: Jing Zhan*
