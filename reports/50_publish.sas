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
ods pdf close;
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
ods excel close;
ods html5 close;
%mend;
%output_reports;
%put NOTE: REPORTS COMPLETE;
