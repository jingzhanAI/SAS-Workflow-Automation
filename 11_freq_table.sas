/* 11_freq_table.sas - sex by BMI group counts (Ava) */
proc freq data=work.class_bmi;
  tables Sex*BMI_Band / nopercent norow nocol;
run;
