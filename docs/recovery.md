# Restart and rollback

Run from the same Windows workspace and preserve ci_out. The [PowerShell entry point](../ci/run_sas.ps1) starts a [SQLite coordinator](../ci/recovery.py) that serializes writers. Each invocation without JobId creates a fresh snapshot. Reuse a 32-character hexadecimal JobId and identical business arguments for idempotency.

```powershell
$id = [guid]::NewGuid().ToString('N')
$job = @('-EducationOnly','-ProfileName','dev','-Year','2026','-JobId',$id)
powershell -NoProfile -File ci/run_sas.ps1 @job -RecoveryFault always -Retries 0
Get-Content ci_out/job_status.json -Raw
powershell -NoProfile -File ci/run_sas.ps1 @job
powershell -NoProfile -File ci/run_sas.ps1 @job
```

The first call interrupts ODS after SAS writes the drafts. The second verifies the earlier files and regenerates the reports. The third verifies the completed snapshot and returns without changing any pointer. Use a fresh ID after changing code, seed, source snapshots, warning policy or commit. A changed or missing checkpoint blocks reuse.

| Step | Durable evidence | Recovery action |
| --- | --- | --- |
| sas | SAS log, run metadata, input and warehouse libraries, quality CSVs and SAS statistics | Rebuild the batch in a fresh directory. WORK is session-local. |
| statistics | Independent Python result | Reuse SAS outputs and rerun validation. |
| reports | Validated PDF, Excel and HTML | Reuse both earlier checkpoints and restart ODS. |
| publish | Agent evidence, summary and JUnit | Seal the job, write the ready marker and atomically replace the annual pointer. |

The current job and prior ID are in the jobs table of ci_out/control.sqlite. The checkpoints table stores SHA-256 digests. The audit table records UTC time, sequence, job, step, attempt, event and detail. The most recent invocation is exported to ci_out/job_status.json. Prior failed attempt files move to ci_out/history under their job and attempt. Keep the database, directories and annual pointers together. Restrict workspace writes to trusted operators. These local records are not a distributed or tamper-proof audit service.

Only temporary reporting errors (timeout or blocking I/O, exit 75) retry automatically. The default is one retry. Set -Retries from 0 through 3. Data, model and policy failures stop. A stale run cannot publish over an intervening snapshot. If the coordinator is killed, confirm its worker processes have stopped before resuming. GitHub runner cleanup can remove the local database. A new checkout starts a fresh job.

## Restore the previous annual snapshot

Only the current published ID may initiate rollback, and its previous snapshot must have an intact Phase 8 ledger and files. The command changes the annual LATEST.txt pointer after verifying the target. It retains both directories. A repeated rollback is a no-op. A reverted job cannot publish again.

```powershell
$current = Get-Content ci_out/education/2026/LATEST.txt -Raw
powershell -NoProfile -File ci/run_sas.ps1 -Year 2026 -JobId $current -Rollback
```

This is independent of [production code rollback](../.github/workflows/rollback.yml). The [integration test](../tests/test_recovery.ps1) runs only in an isolated release and validates unchanged hashes, bounded retries, publication interruption, duplicate submission, rollback and tamper detection. [Unit tests](../tests/test_recovery.py) cover pointer replacement and corrupt predecessors.
