# Synthetic college admissions

The user supplied three Texas public school district workbooks for the Class of 2025. The [read-only calibrator](../tools/calibrate.py) uses the Record-Layout and the data tab named after each workbook. The original files and district-level extracts are excluded from the repository. The [five-row configuration](../config/admissions.csv) is sufficient for CI.

| Workbook | All Students districts | Fields used |
| --- | ---: | --- |
| sat-district-data-class-2025.xlsx | 945 | District, Part_Rate, Total, Above_Crit_Rate |
| act-district-data-class-2025.xlsx | 959 | District, Part_Rate, Compos, Above_Crit_Rate |
| satact-district-data-class-2025.xlsx | 1,075 | District, Part_Rate, Above_Crit_Rate, Above_TSI_Both_Rate |

To reproduce the calibration offline, install openpyxl for the optional script and run the following in PowerShell. It writes a new file only. Compare with the tracked aggregate before review.

```powershell
uv run --no-project --with openpyxl python tools/calibrate.py "$HOME/Downloads" ci_out/calibration-review.csv
```

1. Select All Students once per six-character district code. Preserve leading zeros. Subgroups overlap. Never sum them or decode suppressed counts.
2. Intersect districts. Exclude incomplete measures and inconsistent participation rates, allowing 0.11 percentage points for rounding. The resulting 566 districts are a complete-case subset. Districts with few examinees may be underrepresented.
3. Sort by SAT participation and split into five nearly equal groups. Each district contributes equally within its group. Estimate overlap using SAT plus ACT minus the combined rate, bounded below by zero. The rates describe participation among graduates and performance among examinees. They are not statewide student-weighted estimates.
4. The [SAS generator](../src/03_transform/34_admissions.sas) cycles invented district IDs through the bands. It simulates only graduates in the existing synthetic cohort. A single participation draw assigns neither, SAT only, ACT only or both. A shared random rank links exam scores and the simulated TSI flag. Score ranges within the two criterion groups and their correlation are modeling assumptions. The original K-12 grades, attendance and graduation process are unchanged.
5. Count either test once per graduate. Compute criterion attainment using SAT total of at least 1180 or ACT composite of at least 24. TSI both is a modeled flag based on the combined reported rate. No student-level TSI or individual test attempts were supplied. The combined criterion rate in the configuration is a comparison value, not a constraint. The generator does not reconstruct superscores or demographic subgroups.
6. The new mart tables are admissions and admission_district. The CSV and sixth workbook sheet summarize synthetic district counts and means. The PDF groups students by simulation band. [Validation](../ci/reporting.py) checks distinct district IDs, overlap arithmetic and participation denominators before publication. The recovery test reconciles graduates to the school mart. Admissions data participates in the SAS checkpoint.

The 100,000-student seed-2026 run simulated 7,323 graduates. Of these, 4,307 took SAT and 2,255 took ACT. Subtracting 1,291 dual examinees gives 5,271 distinct participants. These are simulation results for 2026 using 2025 calibration, not observed Texas counts.
