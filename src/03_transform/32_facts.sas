/* Resolve keys as of the observation year. Historical rows stay unchanged. */
proc sql;
  create table work.keys_now as
    select e.*,p.student_sk,s.school_sk,y.year_sk,y.min_attendance
    from stage.student_year e
    inner join dw.dim_student p on e.student_id=p.student_id
    inner join dw.dim_school s on e.school_id=s.school_id
      and e.academic_year>=s.valid_from and e.academic_year<s.valid_to
    inner join dw.dim_year y on e.academic_year=y.academic_year;
  create table work.enroll_add as
    select student_sk,school_sk,year_sk,grade,days_possible,days_present,
           (days_present/days_possible < min_attendance) as attendance_alert
    from work.keys_now;
  create table work.grad_add as
    select student_sk,school_sk,year_sk,graduated from work.keys_now where grade=12;
  create table work.test_add as
    select k.student_sk,k.school_sk,k.year_sk,s.subject_sk,a.score,a.passed
    from stage.assessments a inner join work.keys_now k on a.student_id=k.student_id
    inner join dw.dim_subject s on a.subject=s.subject;
quit;
%dq_rowcount(work.enroll_add,&edu_n);
%dq_rowcount(work.grad_add,floor(&edu_n/12));
%dq_rowcount(work.test_add,4*&edu_n);
%dq_finish(facts);
proc append base=dw.fact_enrollment data=work.enroll_add;
run;
proc append base=dw.fact_assessment data=work.test_add;
run;
proc append base=dw.fact_graduation data=work.grad_add;
run;
proc sql;
  create table work.audit_years as
    select y.academic_year,count(*) as assessments,sum(f.passed) as passes,
      sum(f.passed ne (f.score>=y.pass_score)) as bad_pass,
      sum(y.academic_year<s.valid_from or y.academic_year>=s.valid_to) as bad_school
    from dw.fact_assessment f
    left join dw.dim_year y on f.year_sk=y.year_sk
    left join dw.dim_school s on f.school_sk=s.school_sk
    group by y.academic_year order by y.academic_year;
  create table work.failed_years as select * from work.audit_years
    where bad_pass or bad_school or assessments ne 4*&edu_n or missing(academic_year);
  create table work.results_now as
    select student_sk,school_sk,year_sk,count(*) as tests,sum(score) as points,
           sum(passed) as passes
    from dw.fact_assessment where year_sk=&edu_year-1999
    group by student_sk,school_sk,year_sk;
  create table work.report_rows as
    select y.academic_year,s.district_id,s.district_name,s.school_id,s.school_name,
           t.tests,t.points,t.passes,e.days_present,e.days_possible,e.attendance_alert,g.graduated
    from dw.fact_enrollment e
    inner join dw.dim_year y on e.year_sk=y.year_sk
    inner join dw.dim_school s on e.school_sk=s.school_sk
    inner join work.results_now t on e.student_sk=t.student_sk
      and e.school_sk=t.school_sk and e.year_sk=t.year_sk
    left join dw.fact_graduation g on e.student_sk=g.student_sk
      and e.school_sk=g.school_sk and e.year_sk=g.year_sk
    where y.academic_year=&edu_year;
quit;
%dq_rowcount(work.failed_years,0);
%dq_rowcount(work.report_rows,&edu_n);
%dq_finish(warehouse);
proc export data=work.audit_years outfile="&edu_root/fact_totals.csv" dbms=csv replace;
run;
