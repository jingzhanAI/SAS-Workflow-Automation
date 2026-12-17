# Annual education reporting

Run `powershell -NoProfile -File ci/run_sas.ps1` from the repository root. The default uses 1,000 synthetic students, 50 schools and five districts. The [SAS report program](../reports/50_publish.sas) uses ODS PDF, Excel and HTML5, PROC REPORT and PROC SGPLOT. The runner starts it only after the data and statistical checks pass.

## Find the reports

Download **education-reports-100k** for 100,000 students or **education-reports** for the default cohort from a successful [GitHub Actions run](https://github.com/jingzhanAI/SAS-Workflow-Automation/actions). Extract the archive before opening the dashboard. Locally, locate the last successful snapshot with PowerShell.

```powershell
$year = 'ci_out/education/2026'
$id = Get-Content "$year/LATEST.txt" -Raw
Get-ChildItem "$year/$id/reports"
```

| File | Contents |
| --- | --- |
| executive.pdf | Annual summary, district comparisons, attendance and graduation, validation evidence and admissions testing |
| performance.xlsx | Overview, Districts, Schools, Quality, Statistics and Admissions sheets with filters |
| dashboard.html | Offline ODS tables and embedded plots. Choose a district or enter a school name or ID, then select Schools. Reset clears both filters. Only school rows change. |

The workbook compares SAS and Python values. Dynamic comparisons have no fixed reference. The warning highlight flags nonblocking quality findings. The baseline, model and error tolerance are described in [statistical validation](statistics.md).

## Interpret the numbers

The overview and districts aggregate annual student records. Scores and pass rates use assessment counts. Attendance divides total days present by total possible days. Graduation uses only grade 12 students. A school with no seniors has no graduation rate and is omitted from the graduation plot. School charts give each school one point. Small graduating classes can produce extreme percentages.

## Release controls

The [publication helper](../ci/reporting.py) converts verified metrics to CSV, launches SAS with the marts opened read-only and checks the log, workbook structure and row counts, PDF signature and embedded HTML charts. It normalizes SAS date metadata and print headers for spreadsheet readers. A failed report job leaves diagnostic files in the run directory and blocks promotion of the annual pointer. Check reports.log and the CI job output. The deployment smoke test regenerates the reports in the versioned release before CURRENT.txt changes.

Use synthetic inputs only. Release artifacts include school-level summaries and the broader CI artifact includes detailed SAS tables.

See [admissions calibration](admissions.md) for the three source layouts, denominator rules and simulation limitations.
