/* Key checks and append-only reconciliation for this run. */
data work.edu_checks;
  length check_name $48 actual expected 8 status $6;
  call missing(of _all_);
  stop;
run;

%macro reconcile(name,observed,target);
  data work.edu_check;
    length check_name $48 actual expected 8 status $6;
    check_name="&name";
    actual=&observed;
    expected=&target;
    if missing(actual) or actual ne expected then status='FAIL';
    else status='PASS';
  run;
  proc append base=work.edu_checks data=work.edu_check;
  run;
%mend;

%macro check_count(table,target);
  %local count;
  proc sql noprint;
    select count(*) into :count trimmed from &table;
  quit;
  %reconcile(&table,&count,&target);
%mend;

%macro check_keys(table,keys);
  %local input_table;
  %let input_table=stage.&table;
  proc sort data=&input_table out=work.edu_sorted nodupkey dupout=stage.dup_&table;
    by &keys;
  run;
  %check_count(stage.dup_&table,0);
%mend;

%macro gate(step);
  %local failures;
  proc export data=work.edu_checks outfile="&edu_root/checks.csv" dbms=csv replace;
  run;
  proc sql noprint;
    select count(*) into :failures trimmed from work.edu_checks where status='FAIL';
  quit;
  %if &failures ne 0 or &syscc > 4 %then %do;
    %put ERROR: EDUCATION &step quality gate failed. See checks.csv and stage tables.;
    %abort cancel 8;
  %end;
  %put NOTE: EDUCATION &step passed.;
%mend;
