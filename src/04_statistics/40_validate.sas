/* Validate the school-level analysis before the runner can publish it. */
data _null_;
  infile "config/stat_tolerance.csv" firstobs=2;
  input tolerance;
  if missing(tolerance) or tolerance<0 or tolerance>0.000001 then abort cancel 8;
  call symputx('stat_tol',tolerance,'g');
run;
%stat_mean(data=mart.school_year,var=avg_score,out=work.stat_summary);
%stat_regression(data=mart.school_year,x=avg_score,y=pass_rate,out=work.stat_model);

data work.stat_actual;
  length n mean_score std_score intercept slope r_squared 8;
  merge work.stat_summary work.stat_model;
  attrib _all_ label=' ';
  if "&edu_fault"="stat" then slope=slope+0.01;
run;

%macro reference;
  %if %sysget(STAT_BASELINE)=yes %then %do;
    data work.stat_expected;
      infile 'expected/ci_2026.csv' dsd firstobs=2 truncover;
      input n mean_score std_score intercept slope r_squared;
    run;
  %end;
  %else %do;
    /* Center before taking products to avoid cancellation. */
    proc sql;
      create table work.centered as
        select avg_score as x,pass_rate as y,
               avg_score-mean(avg_score) as dx,pass_rate-mean(pass_rate) as dy
        from mart.school_year;
      create table work.stat_expected as
        select count(*) as n,mean(x) as mean_score,std(x) as std_score,
          mean(y)-mean(x)*sum(dx*dy)/sum(dx*dx) as intercept,
          sum(dx*dy)/sum(dx*dx) as slope,
          sum(dx*dy)**2/(sum(dx*dx)*sum(dy*dy)) as r_squared
        from work.centered;
    quit;
  %end;
%mend;
%reference;
data work.stat_base;
  set work.stat_expected;
  attrib _all_ label=' ';
run;
%stat_compare(base=work.stat_base,actual=work.stat_actual,tol=&stat_tol,out=work.stat_rc);
data work.stat_export;
  merge work.stat_actual work.stat_rc;
  format _numeric_ best32.;
run;
proc export data=work.stat_export outfile="&edu_root/stat_sas.csv" dbms=csv replace;
run;
