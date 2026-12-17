/* Isolate input, staged tables and deliverables by academic year and run. */
%let edu_root=%sysget(EDU_ROOT);
%let edu_source=%sysget(EDU_SOURCE);
%macro normalize_source;
  %if %superq(edu_source)=GENERATE %then %let edu_source=;
%mend;
%normalize_source;
%let edu_year=%sysget(EDU_YEAR);
%let edu_n=%sysget(EDU_COUNT);
%let edu_seed=%sysget(EDU_SEED);
%let edu_fault=%sysget(EDU_FAULT);
%let edu_pass=70;
%let edu_schools=%sysfunc(min(500,%sysfunc(ceil(%sysevalf(&edu_n/20)))));
%let edu_districts=%sysfunc(ceil(%sysevalf(&edu_schools/10)));
options fullstimer;
libname raw "&edu_root/raw";
libname stage "&edu_root/stage";
libname mart "&edu_root/mart";
%put NOTE: EDUCATION year=&edu_year students=&edu_n seed=&edu_seed fault=&edu_fault;
