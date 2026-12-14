/* 18_band_report.sas - students per BMI band (Ava) */
proc freq data=work.class_bmi noprint;
  tables BMI_Group / out=work.band_counts;
proc print data=work.band_counts;
  var BMI_Group count;
run;
