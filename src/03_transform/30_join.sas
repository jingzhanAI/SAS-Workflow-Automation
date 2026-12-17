/* Reduce assessments to student-year grain before attaching attendance. */
proc sql;
  create table work.test_totals as
  select student_id, academic_year, count(*) as tests, sum(score) as points,
         sum(passed) as passes
  from stage.assessments
  group by student_id, academic_year;

  create table stage.student_year as
  select e.student_id, e.academic_year, e.school_id, s.school_name,
         d.district_id, d.district_name, p.grade, t.tests, t.points, t.passes,
         a.days_present, a.days_possible, g.graduated
  from stage.enrollment e
  left join stage.students p on e.student_id=p.student_id
  left join stage.schools s on e.school_id=s.school_id
  left join stage.districts d on s.district_id=d.district_id
  left join work.test_totals t on e.student_id=t.student_id and e.academic_year=t.academic_year
  left join stage.attendance a on e.student_id=a.student_id and e.academic_year=a.academic_year
  left join stage.graduation g on e.student_id=g.student_id and e.academic_year=g.academic_year;
quit;
data stage.bad_links;
  set stage.student_year;
  if nmiss(district_id,grade,tests,days_possible) or tests ne 4
     or (grade=12 and missing(graduated)) or (grade ne 12 and not missing(graduated));
run;
%dq_rowcount(stage.student_year,&edu_n);
%dq_rowcount(stage.bad_links,0);
%dq_finish(relationships);
