/* 18_band_report.sas - students per BMI band (Ava) */
proc freq data=work.class_bmi noprint;
  tables BMI_Band / out=work.band_counts;
run;

proc print data=work.band_counts;
  var BMI_Band count;
run;
