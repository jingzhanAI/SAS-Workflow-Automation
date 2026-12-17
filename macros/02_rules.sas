/* Exactly one policy must apply to every supported year. */
data work.policies;
  infile 'config/rules.csv' dsd firstobs=2 truncover;
  input first_year last_year pass_score min_attendance;
  valid=(2000<=first_year and first_year<=last_year and last_year<=2100
         and first_year=int(first_year) and last_year=int(last_year)
         and 0<=pass_score and pass_score<=100
         and 0<=min_attendance and min_attendance<=1);
run;
data work.calendar;
  do academic_year=2000 to 2100;
    output;
  end;
run;
proc sql;
  create table work.bad_rules as
  select c.academic_year from work.calendar c left join work.policies p
    on c.academic_year between p.first_year and p.last_year
  group by c.academic_year having count(p.first_year) ne 1;
  create table work.invalid_rules as select * from work.policies where valid=0;
quit;
%dq_rowcount(work.invalid_rules,0);
%dq_rowcount(work.bad_rules,0);
%dq_finish(policy);
proc sql noprint;
  select pass_score,min_attendance into :edu_pass trimmed,:edu_min trimmed
  from work.policies where &edu_year between first_year and last_year;
quit;
