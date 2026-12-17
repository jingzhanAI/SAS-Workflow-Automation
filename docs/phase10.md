# Five-agent release checks

The [SAS job](../.github/workflows/sas-ci.yml) checks out the [reviewed agent CLI](https://github.com/jingzhanAI/SAS-Agentic-AI-system/blob/a8407cdff08f3186f35cc35fafc43fed3a4a5aed/release_gate.py) by immutable SHA. Update that pin by review after the companion contract tests pass. The companion checkout is CI tooling and stays outside the deployed SAS programs.

```mermaid
flowchart TD
  SAS[Primary SAS run] -->|failed| D[Diagnosis and bounded proposal if eligible]
  D --> H[Block release for human review]
  SAS -->|passed| Q[Check SHA and job then Data Quality]
  Q --> S[Statistical Testing with Python and SAS]
  S --> T[Inject syntax error in temporary 01_prep.sas]
  T --> A[Diagnosis]
  A --> R[Repair]
  R --> C[Read-only Audit]
  C --> V[Reference match and exact SAS comparison]
  V --> B[Warehouse, recovery and benchmark tests]
  B --> P[Production approval and smoke test]
```

## Decision boundaries

* Only the synthetic CI 2026 profile is supported. The data agents read the 50-school export for the current commit and job before other tests change the annual pointer. Five quality rules cover school identifiers, scores, pass and attendance rates. Enrollment is checked against seven expected metrics with independent Python calculations and SAS PROC COMPARE. The existing warehouse checks and statistical gate also remain required.
* The scratch exercise tests that a real SAS failure is detected and restored. Only recognized final RUN spelling errors are eligible in rule mode. An unexpected change, semantic finding, missing evidence, failed comparison or failed upstream step prevents release. No automated merge, baseline change or write to production code is permitted by the CLI.
* A failed primary SAS batch runs diagnosis against the first program's errors or the full log. An eligible failure of 01_prep.sas can produce a proposed diff and audit. Downstream data checks cannot certify an incomplete export. A maintainer must review and rerun the pipeline on a new commit.
* GitHub uses deterministic mode without API keys. The optional Anthropic path is documented in the [agent repository](https://github.com/jingzhanAI/SAS-Agentic-AI-system). A clean rule audit still requires human approval. Model calls were not tested in the local exercise.

## Reproduce with sibling checkouts on Windows

```powershell
$env:GITHUB_SHA = git rev-parse HEAD
powershell -NoProfile -ExecutionPolicy Bypass -File ci/run_sas.ps1
if ($LASTEXITCODE) { throw 'SAS failed' }
python ../SAS-Agentic-AI-system/release_gate.py . --sha $env:GITHUB_SHA
```

Download the phase10-agents artifact within seven days. Each run under ci_out/phase10/<commit>/<invocation>/ contains release_gate.json with the two Git revisions and job ID. A successful run also has diagnosis_result.json, repair_result.json with attempt history, audit_result.json, data_quality_result.json, statistical_testing_result.json and compare.html. The gate reflects technical checks before approval. Check the deployment job for the live release.

## Local fault exercise, December 17, 2026

In a disposable archive of workflow commit 7fec998, changing the last RUN to RUNNN caused SAS exit 2 and ERROR 180-322. A downstream merge failed too. The agent selected the first program, generated a one-line diff and left the failed job blocked. After applying that diff in the disposable copy and verifying the reference source, all 14 SAS programs and 39 quality checks passed. The statistical gate returned SYSINFO 0 and PDF, Excel and HTML5 generation passed. The five-agent gate also passed on the recovered run.
