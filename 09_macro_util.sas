/* 09_macro_util.sas - row-count helper macro (Ivan) */
%macro nobs(ds);
  %local dsid n rc;
  %let dsid = %sysfunc(open(&ds));
  %let n = %sysfunc(attrn(&dsid, nlobs));
  %let rc = %sysfunc(close(&dsid));
  &n
%mend nobs;

%put NOTE: work.class_clean has %nobs(work.class_clean) rows.;
