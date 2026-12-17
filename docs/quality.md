# SAS quality gate and agent interface

The [macro library](../macros/01_controls.sas) records one row per check. See the [39 required IDs](../config/dq_required.txt) and [example CSV](../data/sample/dq_report_2026.csv). The original 38 IDs and four-column checks.csv remain available. The added school name rule measures blank names across schools.

## Using the library in a SAS session

Use an existing writable directory. Initialization resets the current session's checks. Duplicate keys are written to the specified evidence table. Each finish exports all checks so far and labels the new records with the phase.

```sas
%include "macros/01_controls.sas";
%dq_init(%sysfunc(pathname(work)));
%dq_rowcount(sashelp.class,19);
%dq_unique(sashelp.class,Name,work.dup_names);
%dq_missing(sashelp.class,Height,height_missing,warn=0.05,crit=0.20);
%dq_equal(class_total,19,19,table=sashelp.class);
%dq_finish(example);
```

| Severity | Status | Gate action |
| --- | --- | --- |
| info | PASS | Record a successful check |
| warning | WARN | Publish with a visible job summary warning |
| critical | FAIL | Export evidence and abort the SAS phase |

Count, equality and uniqueness violations are critical. A missing rate at or above the warning threshold warns, and at or above the critical threshold blocks. An undefined rate or invalid threshold pair blocks. The school policy uses 0.01 and 0.05. The runner independently enforces this policy in ci/quality.ps1. Update both implementations and the tests when changing the policy. FAIL_ON_WARNING controls SAS log warnings separately.

Run `powershell -NoProfile -ExecutionPolicy Bypass -File tests/test_education.ps1` in the repository root. It creates isolated releases. One blank among 50 schools warns and one among five blocks. It also tests invalid IDs, duplicate IDs, unknown severity, invalid business rules, replay and SCD history.

## Evidence contract v1.0

Within a run, dq_report.csv includes check_name, actual, expected, status, severity, phase, rule, dataset, variable, warn_at, crit_at and message. For missing rates the target is zero and thresholds determine severity. The phase is the gate that evaluated the check. A critical violation leaves a partial report. Missing required IDs, duplicates, inconsistent results, incomplete execution and blocked checks prevent publication.

The quality-agents Actions artifact contains a year/run/agents directory. Use that agents directory as the quality root. The child folder identifies the tested GITHUB_SHA (a merge commit for default PR checkout). Match that SHA before consuming results. Runs without a commit use local for inspection only. Do not relabel a merge artifact as a PR head.

dq_result.json contains schema_version, run_id, academic_year, commit, gate, required and observed counts, severity counts, missing_checks, checks and a role-to-files map named inputs. CSV values in checks are strings. Counts in the envelope are integers. Only consume data.csv when gate is passed. Treat a missing packet, a SHA mismatch or a failed workflow as unavailable. The combined batch gate also requires [statistical validation](statistics.md). The later integration tests, independent statistics and human deployment approval remain separate decisions.

| Consumer | Evidence and purpose |
| --- | --- |
| Diagnosis | summary.txt and failed checks identify the phase and observed values |
| Repair | Check IDs, dataset and variables identify the evidence for a proposed change |
| Audit | Compare the JSON and junit.xml with the trusted policy and code diff |
| Data Quality | Read school data with [quality rules](../config/agent_quality.json) |
| Statistical Testing | Read school data with the [CI-only enrollment baseline](../config/agent_ci_baseline.json) |

The last two agents use their existing check_commit interface with the agents directory, a trusted configuration and the tested SHA. The baseline assumes 1,000 synthetic students in 50 schools with 20 students each. Do not reuse it for other profiles. The [five-agent release gate](phase10.md) runs before warehouse regression tests. This repository does not invoke an LLM or grant write privileges. Keep production student data out of CI artifacts.
