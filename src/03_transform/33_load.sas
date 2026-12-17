/* Reconcile totals before publishing annual, school-level outputs. */
proc sql;
  create table work.school_year as
  select academic_year, district_id, district_name, school_id, school_name,
         count(*) as students, sum(tests) as assessments,
         sum(points)/sum(tests) as avg_score,
         sum(passes)/sum(tests) as pass_rate,
         sum(attendance_alert) as attendance_alerts,
         sum(days_present)/sum(days_possible) as attendance_rate,
         count(graduated) as seniors,
         case when count(graduated)>0 then mean(graduated) else . end as graduation_rate
  from work.report_rows
  group by academic_year, district_id, district_name, school_id, school_name
  order by school_id;
quit;
proc sql noprint;
  select sum(students),sum(assessments),sum(seniors)
    into :loaded_students trimmed,:loaded_tests trimmed,:loaded_seniors trimmed
    from work.school_year;
quit;
%dq_rowcount(work.school_year,&edu_schools);
%dq_equal(loaded_students,&loaded_students,&edu_n,table=work.school_year);
%dq_equal(loaded_assessments,&loaded_tests,4*&edu_n,table=work.school_year);
%dq_equal(loaded_seniors,&loaded_seniors,floor(&edu_n/12),table=work.school_year);
%dq_finish(load);

data mart.student_year;
  set stage.student_year;
run;
data mart.school_year;
  set work.school_year;
run;
proc export data=mart.school_year outfile="&edu_root/data.csv" dbms=csv replace;
run;
title "Synthetic school summary for &edu_year";
proc print data=mart.school_year(obs=10) noobs;
  format pass_rate attendance_rate graduation_rate percent8.2 avg_score 8.2;
run;
title;
%put NOTE: EDUCATION COMPLETE year=&edu_year students=&edu_n;
