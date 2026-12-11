# Moving the SAS CI/CD pilot from GitLab to GitHub

The pilot was built on GitLab CI/CD (see the [README](../README.md) for the results and screenshots). This page explains how the same pipeline runs on GitHub, what changed, and how to set it up.

## What stays the same, what changes

The SAS side does not change. `ci/lint_sas.py` has no GitLab dependency, and `ci/run_sas.ps1` only reads `SAS_EXE` and `FAIL_ON_WARNING` from the environment. Only the pipeline file and the script that plays the ten developers are platform-specific.

| GitLab pilot | GitHub version |
| --- | --- |
| `.gitlab-ci.yml` | `.github/workflows/sas-ci.yml` (GitHub Actions) |
| Merge request | Pull request |
| Protected `main` + "Pipelines must succeed" | Branch protection rule or ruleset with required status checks |
| Shared cloud runner (lint) | GitHub-hosted runner `ubuntu-latest` |
| Runner tags `sas`, `windows` on my PC | Self-hosted runner labels `self-hosted`, `windows`, `sas` |
| CI/CD variables (`SAS_RUNNER`, `SAS_EXE`) | Repository variables |
| `resource_group: production` | `concurrency: group: production` |
| `environment: production` | `environment: production` |
| Artifacts + JUnit report | `actions/upload-artifact` + a summary on the run page |
| `CI_COMMIT_SHORT_SHA` | First 7 characters of `GITHUB_SHA` |
| `simulate_team.py` (GitLab API) | `tools/simulate_team.py` (GitHub REST API) |

## Files in this repository

| Path | Purpose |
| --- | --- |
| `.github/workflows/sas-ci.yml` | The pipeline: `sas_lint`, `sas_run`, `deploy_local`, `deploy_artifact` |
| `ci/lint_sas.py` | Lint rules R1–R5 (Python, no SAS needed) |
| `ci/run_sas.ps1` | Runs all `NN_*.sas` programs in one SAS session, reads the log, writes `ci_out/` |
| `01_prep.sas`, `02_bmi.sas` | Baseline programs (sample data `sashelp.class`) |
| `PROJECT_NOTES.md` | A small file two simulated developers edit, to create a text conflict |
| `tools/simulate_team.py` | Plays the ten developers: branch, commit under their own name, open a pull request |

## Set-up

1. **Register the self-hosted runner** on the Windows PC that has SAS 9.4: repository **Settings → Actions → Runners → New self-hosted runner → Windows**. Follow the commands on that page and add the labels `sas,windows`. Install it as a service and run the service under your own Windows account, because the SAS licence may only be available to that account.
2. **Set repository variables** (Settings → Secrets and variables → Actions → Variables):

   | Variable | Value |
   | --- | --- |
   | `SAS_RUNNER` | `yes` (switches the SAS jobs on) |
   | `SAS_EXE` | Full path to `sas.exe` (optional; the default is the standard 9.4 location) |
   | `PROD_DIR` | Release folder (optional; default `C:\sas_prod`) |
   | `FAIL_ON_WARNING` | `yes` to fail on SAS `WARNING` too (optional) |

3. **Test on the PC first.** In PowerShell, from the repository folder:
   ```powershell
   python ci\lint_sas.py
   .\ci\run_sas.ps1
   ```
   Fix anything here before involving GitHub. The SAS log is `ci_out\sas.log`.
4. **Protect `main`** (Settings → Rules, or Branches): require a pull request and require the status checks `sas_lint` and `sas_run`. A check can only be selected after it has run once. Also turn on "Automatically delete head branches" so merged branches disappear.
5. **Create a token for the simulated developers**: a fine-grained personal access token limited to this repository, with *Contents: read and write* and *Pull requests: read and write*. Keep it in an environment variable, never in the repository or in a screenshot.

## Run the ten developers

From your computer, in the repository folder:

```powershell
pip install -r tools/requirements.txt
$env:GITHUB_TOKEN = "github_pat_..."
python tools/simulate_team.py --team              # who does what
python tools/simulate_team.py --wave 1 --dry-run  # preview without touching GitHub
python tools/simulate_team.py --wave 1            # 3 clean features
python tools/simulate_team.py --wave 2            # 4 buggy features: checks fail
python tools/simulate_team.py --fix chen          # a developer pushes a fix (also jia, dana, ivan)
python tools/simulate_team.py --wave 3            # text conflict + logical conflict
python tools/simulate_team.py --fix gus
```

Then act as the maintainer: read the failed checks, wait for fixes, review, resolve the conflict on GitHub (**Resolve conflicts**), and merge. The pipeline setup itself ("wave 0" in the pilot) is this repository's initial commit.

Planted problems and what is expected to catch them:

| Developer | Problem | Expected to be caught by |
| --- | --- | --- |
| Jia | Misspelled column `Heigth_cm` | `sas_run` (SAS reports the missing column) |
| Chen | Missing `run;` | `sas_lint`, rule R4 |
| Dana | Hard-coded home path | `sas_lint`, rule R3 |
| Ivan | No header comment | `sas_lint`, rule R2 |
| Eli, Fay | Both edit the title line of `PROJECT_NOTES.md` | GitHub reports a conflict on the second pull request |
| Gus | Renames `class_clean` to `class_prep` | `sas_lint`, rule R5 (Git sees no conflict) |

## Things to watch

- **A skipped required check counts as passing.** If `SAS_RUNNER` is not `yes`, `sas_run` is skipped, and the pull request still turns green. This is the "false green" the pilot already ran into. After setting up, open a pull request and confirm `sas_run` actually ran.
- **Do not create pull requests with the workflow's built-in `GITHUB_TOKEN`.** Events created that way do not start other workflows, so the checks would never run. Use a personal token, as in `tools/simulate_team.py`.
- **Self-hosted runners and public repositories.** A pull request can change the code that runs on your computer. The workflow only sends same-repository pull requests and pushes to the SAS runner, so a fork's pull request never reaches it (and its `sas_run` shows as skipped). Also set "Require approval for all outside collaborators" under Settings → Actions → General. If you want no risk at all, keep the repository private.
- **SAS is licensed software.** It is not in this repository and is not available on GitHub-hosted runners. Use only sample data such as `sashelp.class`.
- **Required reviewers on the `production` environment** may not be available for private repositories on a free plan.
- **Simulated authors** use `example.com` addresses, so GitHub shows their names but does not link them to accounts.

## What has been checked

- The lint script, replayed offline against every wave: baseline and clean features pass; Chen, Dana, Ivan and Gus fail with rules R4, R3, R2 and R5; every fix passes. Jia's typo passes lint, as expected, because only SAS can see it.
- The workflow file passes `actionlint` (apart from the custom runner label `sas`, which only your own runner defines).
- `tools/simulate_team.py` dry-runs; its GitHub calls (branch, multi-file commit, pull request) were checked against a mock of the API, and its read calls against this repository.

Not yet run: the SAS jobs on a real runner, and the ten developers against GitHub. Those need your Windows PC with SAS and your token.
