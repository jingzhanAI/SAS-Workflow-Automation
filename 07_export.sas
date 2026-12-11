/* 07_export.sas - export clean data to CSV (Dana) */
proc export data=work.class_clean
  outfile="/export/viya/homes/dana@lsu.edu/class_clean.csv"
  dbms=csv replace;
run;
