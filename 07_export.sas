/* 07_export.sas - export clean data to CSV (Dana) */
%let outdir = %sysfunc(pathname(work));

proc export data=work.class_clean
  outfile="&outdir/class_clean.csv"
  dbms=csv replace;
run;
