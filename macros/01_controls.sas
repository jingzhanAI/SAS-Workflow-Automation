/* Generic quality checks. Set the output directory once per session. */
%macro dq_fields;
  length check_name $64 actual expected 8 status $6 severity $8
         phase $32 rule $20 dataset $64 variable $128 warn_at crit_at 8 message $256;
%mend;

%macro dq_init(directory);
  %global dq_dir;
  %let dq_dir=&directory;
  data work.edu_checks;
    %dq_fields;
    call missing(of _all_);
    stop;
  run;
%mend;

%macro dq_record(id,value,target,rule,table,variable=,warn=.,crit=.);
  data work.edu_check;
    %dq_fields;
    check_name="&id";
    actual=&value;
    expected=&target;
    rule="&rule";
    dataset="&table";
    variable="&variable";
    phase=' ';
    warn_at=&warn;
    crit_at=&crit;
    severity='info';
    status='PASS';
    if missing(actual) then severity='critical';
    else if rule='missing_rate' then do;
      if nmiss(warn_at,crit_at) or warn_at<0 or warn_at>=crit_at
         or crit_at>1 or actual>=crit_at then severity='critical';
      else if actual>=warn_at then severity='warning';
    end;
    else if actual ne expected then severity='critical';
    if severity='critical' then status='FAIL';
    if severity='warning' then status='WARN';
    message=catx(' ',check_name,status,'observed',actual,'target',expected);
  run;
  proc append base=work.edu_checks data=work.edu_check;
  run;
%mend;

%macro dq_equal(id,actual,expected,table=aggregate);
  %dq_record(&id,&actual,&expected,equality,&table);
%mend;

%macro dq_rowcount(table,target);
  %local n;
  %let n=.;
  proc sql noprint;
    select count(*) into :n trimmed from &table;
  quit;
  %dq_record(&table,&n,&target,row_count,&table);
%mend;

%macro dq_unique(table,keys,duplicates);
  %local n;
  %let n=.;
  proc sort data=&table out=work.edu_sorted nodupkey dupout=&duplicates;
    by &keys;
  run;
  proc sql noprint;
    select count(*) into :n trimmed from &duplicates;
  quit;
  %dq_record(&duplicates,&n,0,unique,&table,variable=&keys);
%mend;

%macro dq_missing(table,var,id,warn=0.01,crit=0.05);
  %local rate;
  %let rate=.;
  proc sql noprint;
    select mean(missing(&var)) format=best32. into :rate trimmed from &table;
  quit;
  %dq_record(&id,&rate,0,missing_rate,&table,variable=&var,warn=&warn,crit=&crit);
%mend;

%macro dq_finish(step);
  %local failures;
  proc sql noprint;
    update work.edu_checks set phase="&step" where missing(phase);
    select count(*) into :failures trimmed from work.edu_checks where severity='critical';
  quit;
  proc export data=work.edu_checks outfile="&dq_dir/dq_report.csv" dbms=csv replace;
  run;
  proc export data=work.edu_checks(keep=check_name actual expected status)
    outfile="&dq_dir/checks.csv" dbms=csv replace;
  run;
  %if &failures ne 0 or &syscc > 4 %then %do;
    %put ERROR: EDUCATION &step quality gate failed. See dq_report.csv.;
    %abort cancel 8;
  %end;
  %put NOTE: EDUCATION &step passed.;
%mend;
