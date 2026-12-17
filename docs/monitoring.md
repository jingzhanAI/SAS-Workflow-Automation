# Phase 13 | Production monitoring

[Workflow](../.github/workflows/sas-ci.yml) · [Collector](../ci/history.py) · [Dashboard template](../ci/trends.html) · [Claude study](https://github.com/jingzhanAI/SAS-Agentic-AI-system/tree/fb99965957b0558f5a267b9a4547bc863a9b297e/evaluation/phase13)

Download phase13-history from the deployment run and open dashboard.html. The same archive contains history.json and an SQLite backup. The dashboard is an offline snapshot updated by runs. A persistent Windows runner stores history.sqlite under PROD_DIR/monitoring outside checkout and release folders. Keep CI and deploy on the same persistent SAS runner or supply a shared monitoring service before scaling out. The artifact retention period is 30 days. Preserve independent backups for disaster recovery.

## Collection and interpretation

Trusted main pushes record the primary job's per-run quality bundle and six million-row benchmark timings. Production records the smoke job separately and verifies CURRENT.txt after promotion. A failed upstream or smoke job produces a pipeline event and any available quality details. Monitoring after promotion does not undo a completed switch. Review the deployment job and pointer before retrying. The GitHub run ID, attempt and stage identify a unique observation. Missing evidence never counts as a pass. CI performance warnings are advisory. The original quality and release gates remain mandatory.

The [initial observations](../ci/baseline.json) came from four successful Windows Actions jobs, 50120808208, 50124064329, 50127086792 and 50132560796. Each benchmark and quality bundle was checked against the workflow SHA. Only aggregates are retained. Earlier production smoke records were not reconstructed. The rolling median uses three to five preceding successful CI runs matching runner, SAS version, CPU count, cohort size, seed, rounds and configuration hash. Both 25% and 0.05 seconds of additional wall time are required for a warning. Verify host contention and repeat a benchmark before changing code.

Quality events identify failed checks, actual and expected values, missing checks and overall gate failures. A local synthetic score fault stopped SAS with exit 8 after 26 of 39 checks. The collector recorded two critical anomalies, a coverage gap, blocked gate and failed job in an isolated database.

## Model spending

[Two live studies](../ci/costs.json) use the same 60-case contract. A phase is a study label. CLI list prices include token cache reuse and are not subscription charges. Phase 12 recorded 13 of 14 calls. Phase 13 recorded all 12 calls. No model calls are made in CI replay. Only import trusted synthetic study aggregates. Use a fresh version label for each live run.

```powershell
python ci/history.py init --home ci_out/local-history
python ../SAS-Agentic-AI-system/usage_report.py ../SAS-Agentic-AI-system/stats-output/study01 --version study01 --out ci_out/study01.json
python ci/history.py init --home ci_out/local-history --usage ci_out/study01.json
```

The default export directory is ci_out/history. To preserve a new study on fresh runners, append the reviewed aggregate to ci/costs.json. Runs, timings, alerts, evaluations and usage are queryable independently. For example:

```sql
SELECT sha, stage, kind, item, detail
FROM alerts JOIN runs USING(id)
ORDER BY stamp DESC;
```
