/* One numeric predictor, ordinary least squares with an intercept. */
%macro stat_mean(data=,var=,out=);
  proc means data=&data noprint;
    var &var;
    output out=&out(drop=_type_ _freq_) n=n mean=mean_score std=std_score;
  run;
%mend;

%macro stat_regression(data=,x=,y=,out=);
  proc reg data=&data outest=work.stat_fit noprint rsquare;
    model &y=&x;
  quit;
  data &out(keep=intercept slope r_squared);
    set work.stat_fit;
    where _type_='PARMS';
    slope=&x;
    r_squared=_rsq_;
  run;
%mend;

%macro stat_compare(base=,actual=,tol=,out=);
  %local rc;
  proc compare base=&base compare=&actual method=absolute criterion=&tol noprint;
  run;
  %let rc=&sysinfo;
  data &out;
    sysinfo=&rc;
    tolerance=&tol;
  run;
%mend;
