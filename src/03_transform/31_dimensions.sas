/* Copy forward an immutable predecessor. Build only the new year. */
%macro initialize_dw;
  %if %superq(edu_prior) ne EMPTY %then %do;
    libname prior "&edu_prior" access=readonly;
    proc copy in=prior out=dw memtype=data;
      select dim_student dim_school dim_year dim_subject
             fact_enrollment fact_assessment fact_graduation;
    run;
    libname prior clear;
  %end;
  %else %do;
    data dw.dim_student;
      length student_id student_sk 8;
      stop;
    run;
    data dw.dim_school;
      length school_id district_id school_sk valid_from valid_to is_current 8
             school_name district_name $24;
      stop;
    run;
    data dw.dim_subject;
      length subject $12;
      do subject='MATH','READING','SCIENCE','WRITING';
        subject_sk+1;
        output;
      end;
    run;
  %end;
%mend;
%initialize_dw;
proc sql noprint;
  select coalesce(max(student_sk),0) into :student_max trimmed from dw.dim_student;
  select coalesce(max(school_sk),0) into :school_max trimmed from dw.dim_school;
  create table work.new_students as
    select student_id from stage.students except select student_id from dw.dim_student
    order by student_id;
  create table work.campus as
    select s.school_id,s.school_name,d.district_id,d.district_name
    from stage.schools s inner join stage.districts d on s.district_id=d.district_id;
  create table work.keep_keys as
    select h.school_sk from dw.dim_school h inner join work.campus c
    on h.school_id=c.school_id and h.school_name=c.school_name
    and h.district_id=c.district_id and h.district_name=c.district_name
    where h.is_current=1;
  update dw.dim_school set is_current=0,valid_to=&edu_year
    where is_current=1 and school_sk not in (select school_sk from work.keep_keys);
  create table work.changed as select * from work.campus
    where school_id not in (select school_id from dw.dim_school where is_current=1)
    order by school_id;
quit;
data work.student_add;
  set work.new_students;
  student_sk=&student_max+_n_;
run;
data work.school_add;
  set work.changed;
  school_sk=&school_max+_n_;
  valid_from=&edu_year;
  valid_to=9999;
  is_current=1;
run;
data work.year_add;
  academic_year=&edu_year;
  year_sk=&edu_year-1999;
  pass_score=&edu_pass;
  min_attendance=&edu_min;
run;
proc append base=dw.dim_year data=work.year_add;
run;
proc append base=dw.dim_student data=work.student_add;
run;
proc append base=dw.dim_school data=work.school_add;
run;
proc sql;
  create table work.invalid_history as
    select a.school_sk from dw.dim_school a left join dw.dim_school b
    on a.school_id=b.school_id and a.school_sk ne b.school_sk
       and a.valid_from<b.valid_to and b.valid_from<a.valid_to
    where b.school_sk is not null or a.valid_from>=a.valid_to
       or a.is_current ne (a.valid_to=9999);
  create table work.active_schools as select * from dw.dim_school where is_current=1;
quit;
%dq_rowcount(work.invalid_history,0);
%dq_rowcount(work.active_schools,&edu_schools);
%dq_finish(dimensions);
proc export data=dw.dim_school outfile="&edu_root/school_history.csv" dbms=csv replace;
run;
proc export data=dw.dim_year outfile="&edu_root/policies.csv" dbms=csv replace;
run;
