/* 07_export.sas - export clean data to CSV (Dana) */
%let outdir = %sysfunc(pathname(work));

proc export data=work.class_prep
  outfile="&outdir/class_prep.csv"
  dbms=csv replace;
run;
