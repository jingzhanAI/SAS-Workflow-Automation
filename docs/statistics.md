# Statistical validation

Requires SAS 9.4 with SAS/STAT and Python 3.10+ (standard library). Set STAT_PYTHON to the full Python executable path if needed. The Windows jobs provision Python 3.12. Launch from the repository root.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ci/run_sas.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File ci/run_sas.ps1 -EducationOnly -Fault stat
```

The second command intentionally adds 0.01 to the fitted slope and must fail. It leaves evidence in an isolated run. A failed run cannot advance LATEST.txt, set warehouse.ready, or supply school data to agents.

## Model and evidence

Each school contributes one observation. The predictor is avg_score and the response is pass_rate on a 0 to 1 scale. The linear association is a reproducibility test on synthetic data. It has no causal or policy interpretation.

[Reusable SAS macros](../macros/03_statistics.sas) run PROC MEANS for N, mean and sample standard deviation of the predictor, PROC REG for the intercept, slope and R squared, and PROC COMPARE for a numeric reference table. The driver clears procedure-specific labels and captures SYSINFO immediately. Any nonzero code blocks publication.

[Python](../ci/stat_validate.py) independently fits ordinary least squares from the school CSV using statistics.linear_regression and computes R squared from the squared Pearson correlation. This validates the statistical calculations on the same school summaries. It does not reproduce upstream ETL from student records. Missing or non-finite statistics, singular models, inconsistent tolerances and missing files fail closed. Counts must match exactly. Floating point results use an absolute [tolerance](../config/stat_tolerance.csv) of 1e-8.

Each run that reaches validation writes stat_sas.csv and stat_result.json. The JSON carries the run ID, commit, reference mode, pass decision, SYSINFO, SAS and Python values, fixed reference when applicable, absolute SAS/Python difference, per-metric tolerance and decision. The quality-agents artifact includes the evidence for Audit and Statistical Testing. The combined gate can block with zero critical data-quality findings.

## Reference policy

* Generated ci profile, 2026, seed 2026 uses [fixed expected results](../expected/ci_2026.csv) independently calculated from [the Phase 5 school export](https://github.com/jingzhanAI/SAS-Workflow-Automation/blob/d1bc5b55e0d5358fe75e474e54351ca197a2569c/data/sample/school_year_2026.csv). The fixture is a synthetic regression baseline. Both SAS and Python must match it and each other.
* Other years, profiles, seeds and supplied source libraries use centered SAS SQL formulas as a dynamic comparator plus independent Python recalculation. These runs have no fixed historical expectation. A common upstream input change can pass both calculations.
* The runner never refreshes the fixture. SHA-256 pins cover the expected CSV and tolerance after newline normalization and trimming. CODEOWNERS routes review. The CI workflow rejects non-owner PR changes to the protected paths. These repository checks do not impose server-side branch protection on direct pushes. To change a reference, the owner should document the changed input or policy in a PR, independently recalculate the metrics, review the diff and update the associated digest. Keep agent write access restricted to numbered root programs.

Run `python -m unittest discover -s tests -p test_statistics.py` for offline comparison tests and `powershell -NoProfile -ExecutionPolicy Bypass -File tests/test_education.ps1` for integration tests including the wrong-slope case.
