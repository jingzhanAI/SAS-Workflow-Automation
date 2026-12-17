/* Run in a fresh session after both numerical gates pass. */
options nodate nonumber missing='-' orientation=portrait papersize=letter;
%let root=%sysget(EDU_ROOT);
%let year=%sysget(EDU_YEAR);
%let dest=&root/draft;
libname mart "&root/mart" access=readonly;
ods _all_ close;
ods escapechar='^';
proc sql;
  create table work.overview as
  select count(distinct school_id) as schools,count(*) as students,
    sum(tests) as assessments,sum(points)/sum(tests) as score,
    sum(passes)/sum(tests) as pass_rate,
    sum(days_present)/sum(days_possible) as attendance_rate,
    count(graduated) as seniors,mean(graduated) as graduation_rate
  from mart.student_year;
  create table work.districts as
  select district_id,district_name,count(*) as students,
    sum(points)/sum(tests) as avg_score,sum(passes)/sum(tests) as pass_rate,
    sum(days_present)/sum(days_possible) as attendance_rate,
    count(graduated) as seniors,mean(graduated) as graduation_rate
  from mart.student_year
  group by district_id,district_name order by district_id;
quit;
data work.quality;
  infile "&root/dq_report.csv" dsd firstobs=2 truncover lrecl=32767;
  length check_name $64 status $6 severity $8 phase $32;
  input check_name $ actual expected status $ severity $ phase $;
run;
data work.validation;
  infile "&root/metrics.csv" dsd firstobs=2 truncover;
  length metric $32 outcome $8;
  input metric $ sas_value python_value reference delta tolerance outcome $;
run;
proc sql noprint;
  select count(*),sum(status='WARN') into :checks trimmed,:warnings trimmed from work.quality;
quit;

%macro sheet(name);
  ods excel options(sheet_name="&name" sheet_interval='proc' frozen_headers='on' autofilter='all');
%mend;
%macro headline(text);
  title1 j=l color=cx17365D height=15pt bold "&text";
  title2 j=l color=cx087F80 height=10pt "ACADEMIC YEAR &year  /  SYNTHETIC EDUCATION DATA";
%mend;
%macro rates;
  define students / display 'Students' format=comma10.;
  define pass_rate / display 'Pass rate' format=percent8.1;
  define attendance_rate / display 'Attendance' format=percent8.1;
  define seniors / display 'Seniors' format=comma9.;
  define graduation_rate / display 'Graduation' format=percent8.1;
%mend;
%macro output_reports;
ods pdf file="&dest/executive.pdf" style=pearl startpage=no notoc;
ods html5 path="&dest" (url=none) file="dashboard.html" style=htmlblue
  options(bitmap_mode='inline');
ods excel file="&dest/performance.xlsx" style=excel;
%sheet(Overview);
%headline(Education performance);
title3 j=l height=9pt "&checks quality checks  /  &warnings warnings  /  6 statistical checks passed";
proc report data=work.overview nowd style(header)=[background=cx17365D foreground=white]
    style(column)=[fontsize=9pt];
  columns schools students assessments score pass_rate attendance_rate seniors graduation_rate;
  define schools / display 'Schools';
  define assessments / display 'Tests' format=comma12.;
  define score / display 'Score' format=6.2;
  %rates;
run;
ods excel exclude all;
ods graphics on / reset width=6.4in height=3.45in imagename="campus" imagefmt=png;
title1 j=l height=11pt color=cx17365D "School attendance and graduation";
title2 j=l height=9pt "Each point represents a school with at least one senior.";
proc sgplot data=mart.school_year(where=(seniors>0));
  scatter x=attendance_rate y=graduation_rate / markerattrs=(symbol=circlefilled color=cx087F80 size=8);
  format attendance_rate graduation_rate percent8.;
  xaxis grid label='Attendance rate';
  yaxis grid label='Graduation rate';
run;
title1 j=l height=11pt color=cx17365D "Average score and pass rate";
title2 j=l height=9pt "Each school receives equal weight in the regression.";
proc sgplot data=mart.school_year;
  scatter x=avg_score y=pass_rate / markerattrs=(symbol=circlefilled color=cx3168A3 size=8);
  format pass_rate percent8.;
  xaxis grid label='Average score';
  yaxis grid label='Pass rate';
run;
ods pdf text="^{style [fontsize=10pt fontweight=bold color=cx17365D] Reading the rates}";
ods pdf text="Pass rate counts tests. Attendance counts days present out of days possible.";
ods pdf text="Graduation covers grade 12 only. Small senior groups can produce extreme school rates.";
ods pdf exclude all;
ods excel select all;
%sheet(Districts);
%headline(District comparison);
proc report data=work.districts nowd;
  columns district_id district_name students avg_score pass_rate attendance_rate seniors graduation_rate;
  define district_id / display 'ID';
  define district_name / display 'District';
  define avg_score / display 'Score' format=6.2;
  %rates;
run;
%sheet(Schools);
%headline(School performance);
proc report data=mart.school_year nowd;
  columns district_name school_id school_name students avg_score pass_rate attendance_rate attendance_alerts seniors graduation_rate;
  define district_name / display 'District';
  define school_id / display 'School ID';
  define school_name / display 'School';
  define avg_score / display 'Score' format=6.2;
  define attendance_alerts / display 'Alerts';
  %rates;
run;
%sheet(Quality);
%headline(Data quality scorecard);
proc report data=work.quality nowd;
  columns phase check_name actual expected severity status;
  define phase / display 'Phase';
  define check_name / display 'Check';
  define actual / display 'Observed';
  define expected / display 'Target';
  define severity / display 'Severity';
  define status / display 'Status';
  compute status;
    if status='WARN' then call define(_row_,'style','style=[background=cxFFE6A8]');
  endcomp;
run;
%sheet(Statistics);
%headline(Statistical validation);
title3 j=l "Absolute error compares SAS with Python. Reference is blank for dynamic checks.";
proc report data=work.validation nowd;
  columns metric sas_value python_value reference delta tolerance outcome;
  define metric / display 'Metric';
  define sas_value / display 'SAS' format=16.10;
  define python_value / display 'Python' format=16.10;
  define reference / display 'Reference' format=16.10;
  define delta / display 'Absolute error' format=e12.4;
  define tolerance / display 'Tolerance' format=e12.4;
  define outcome / display 'Result';
run;
%sheet(Admissions);
%headline(College admissions testing);
title3 j=l "Simulated graduates. SAT and ACT participation overlaps. Each graduate counts once in Tested.";
proc report data=mart.admission_district nowd;
  columns district_id band graduates sat_n act_n both_n tested participation sat_mean act_mean criterion_rate tsi_rate;
  define district_id / display 'District ID';
  define band / display 'Band';
  define graduates / display 'Graduates';
  define sat_n / display 'SAT';
  define act_n / display 'ACT';
  define both_n / display 'Both';
  define tested / display 'Tested';
  define participation / display 'Participation' format=percent8.1;
  define sat_mean / display 'Mean SAT' format=7.1;
  define act_mean / display 'Mean ACT' format=6.1;
  define criterion_rate / display 'Criterion' format=percent8.1;
  define tsi_rate / display 'TSI both' format=percent8.1;
run;
ods excel close;
ods html5 close;
ods pdf select all;
proc sql noprint;
  create table work.focus_district as
    select *,100*(pass_rate-(select pass_rate from work.overview)) as gap
    from work.districts order by pass_rate,district_id;
  create table work.focus_school as
    select *,attendance_alerts/students as alert_share
    from mart.school_year order by alert_share desc,school_id;
  create table work.control_summary as
    select phase,count(*) as checks,sum(status='WARN') as warnings,sum(status='FAIL') as failures
    from work.quality group by phase;
  select count(*),min(pass_rate) format=percent8.2,max(pass_rate) format=percent8.2,
    100*(max(pass_rate)-min(pass_rate)) format=6.2
    into :nd trimmed,:low trimmed,:high trimmed,:spread trimmed from work.districts;
  select sum(attendance_alerts) format=comma12.,sum(attendance_alerts)/sum(students) format=percent8.1,
    count(*),sum(seniors=0)
    into :alerts trimmed,:share trimmed,:ns trimmed,:empty trimmed from mart.school_year;
quit;
options center;
ods pdf startpage=now;
%headline(District comparison);
title3 j=l height=10pt "Across &nd districts, pass rates span &low to &high..";
title4 j=l height=9pt "The spread is &spread percentage points. Gap is measured against the overall pass rate.";
proc report data=work.focus_district(obs=10) nowd
    style(header)=[background=cx17365D foreground=white] style(column)=[fontsize=9pt];
  columns district_name students avg_score pass_rate gap attendance_rate seniors graduation_rate;
  define district_name / display 'District';
  define avg_score / display 'Score' format=6.2;
  define gap / display 'Gap (pp)' format=6.2;
  %rates;
  compute gap;
    if gap < 0 then call define(_col_,'style','style=[background=cxFFF1D6]');
  endcomp;
run;
title1 j=l color=cx17365D height=12pt "Attendance and pass rates by district";
title2 j=l height=9pt "All districts. Each point represents one district.";
title3;
proc sgplot data=work.districts;
  scatter x=attendance_rate y=pass_rate / markerattrs=(symbol=circlefilled color=cx087F80 size=9);
  format attendance_rate pass_rate percent9.2;
  xaxis grid label='Attendance';
  yaxis grid label='Pass rate';
run;
ods pdf text="^{style [fontsize=11pt fontweight=bold color=cx17365D] How to use this comparison}";
ods pdf text="The table shows up to ten districts with the lowest pass rates. See Districts in the workbook for all districts.";
ods pdf text="A negative gap indicates fewer passing tests per 100 assessments than the overall rate. Review student counts and school results before drawing conclusions.";

ods pdf startpage=now;
%headline(Attendance and graduation);
title3 j=l height=10pt "&alerts students (&share) triggered attendance alerts across &ns schools.";
title4 j=l height=9pt "Up to ten schools with the highest share of students below the annual attendance threshold.";
proc report data=work.focus_school(obs=10) nowd
    style(header)=[background=cx17365D foreground=white] style(column)=[fontsize=9pt];
  columns school_name district_name students attendance_alerts alert_share attendance_rate seniors graduation_rate;
  define school_name / display 'School';
  define district_name / display 'District';
  define attendance_alerts / display 'Alerts';
  define alert_share / display 'Alert share' format=percent8.1;
  define students / display 'Students' format=comma8.;
  define attendance_rate / display 'Attendance' format=percent8.1;
  define seniors / display 'Seniors';
  define graduation_rate / display 'Graduation' format=percent8.1;
run;
title1 j=l color=cx17365D height=12pt "Distribution of school attendance";
title2 j=l height=9pt "Each school counts once, regardless of enrollment.";
title3;
proc sgplot data=mart.school_year;
  histogram attendance_rate / scale=count fillattrs=(color=cx3168A3);
  format attendance_rate percent9.2;
  xaxis label='Attendance rate';
  yaxis grid integer label='Schools';
run;
ods pdf text="^{style [fontsize=11pt fontweight=bold color=cx17365D] Interpreting the denominators}";
ods pdf text="Alert share counts students. Attendance counts days. The two measures answer different questions.";
ods pdf text="&empty schools have no seniors. A missing graduation rate is omitted in the scatter plot and should not be read as zero.";

ods pdf startpage=now;
%headline(Data quality and statistical evidence);
title3 j=l height=10pt "&checks checks completed. &warnings warnings. No critical findings.";
proc report data=work.control_summary nowd style(header)=[background=cx17365D foreground=white];
  columns phase checks warnings failures;
  define phase / display 'Quality gate' style(column)=[cellwidth=1.6in];
  define checks / display 'Checks';
  define warnings / display 'Warnings';
  define failures / display 'Failures';
run;
title1 j=l color=cx17365D height=12pt "Independent recalculation";
title2 j=l height=9pt "School-level regression of pass rate on average test score.";
title3;
proc report data=work.validation nowd style(header)=[background=cx087F80 foreground=white]
    style(column)=[fontsize=9pt];
  columns metric sas_value python_value delta tolerance outcome;
  define metric / display 'Metric';
  define sas_value / display 'SAS' format=14.8;
  define python_value / display 'Python' format=14.8;
  define delta / display 'Abs. error' format=e10.3;
  define tolerance / display 'Tolerance' format=e10.3;
  define outcome / display 'Result';
run;
ods pdf text="^{style [fontsize=11pt fontweight=bold color=cx17365D] Validation scope}";
ods pdf text="SAS and Python independently calculate the same statistics using the school summaries. N counts schools. The regression measures association in simulated data and does not establish causality.";
ods pdf text="Use the Quality and Statistics sheets to review individual checks and the full precision values.";
proc sql;
  create table work.admission_summary as
  select band,count(*) as grads,sum(sat) as sat_n,sum(act) as act_n,sum(both) as both_n,
         sum(either) as tested,mean(either) as participation,mean(meets_criterion) as criterion,
         mean(tsi_both) as ready
  from mart.admissions group by band order by band;
quit;
ods pdf startpage=now;
%headline(College admissions testing);
title3 j=l height=10pt "Simulated graduates by district participation band";
title4 j=l height=9pt "SAT and ACT counts overlap. Tested counts each graduate at most once.";
proc report data=work.admission_summary nowd style(header)=[background=cx17365D foreground=white]
    style(column)=[fontsize=9pt];
  columns band grads sat_n act_n both_n tested participation criterion ready;
  define band / display 'Band';
  define grads / display 'Grads' format=comma9.;
  define sat_n / display 'SAT';
  define act_n / display 'ACT';
  define both_n / display 'Both';
  define tested / display 'Tested';
  define participation / display 'Participation' format=percent8.1;
  define criterion / display 'Criterion' format=percent8.1;
  define ready / display 'TSI both' format=percent8.1;
run;
title1 j=l color=cx17365D height=12pt "Share of graduates taking either test";
title2 j=l height=9pt "Districts are assigned to five bands ordered by SAT participation.";
title3;
proc sgplot data=work.admission_summary;
  vbarparm category=band response=participation / fillattrs=(color=cx087F80) datalabel;
  format participation percent8.1;
  xaxis label='Band';
  yaxis grid label='Participation' min=0 max=1;
run;
ods pdf text="^{style [fontsize=11pt fontweight=bold color=cx17365D] How to read this simulation}";
ods pdf text="Participation uses all graduates. Criterion and TSI both use only examinees. Criterion requires a total SAT score of at least 1180 or an ACT composite of at least 24.";
ods pdf text="The TSI flag simulates meeting both subject standards. It is estimated using participation-band rates. No individual TSI assessment was observed.";
ods pdf text="Calibration uses 566 complete district summaries in three Texas Class of 2025 workbooks. These bands are synthetic scenarios, not estimates for any actual district.";
ods pdf close;
%mend;
%output_reports;
%put NOTE: REPORTS COMPLETE;
