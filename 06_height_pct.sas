/* 06_height_pct.sas - height percentiles (Chen) */
proc univariate data=work.class_clean noprint;
  var Height_cm;
  output out=work.height_pct pctlpts=10 25 50 75 90 pctlpre=P_;
run;

proc print data=work.height_pct noobs;
run;
