/* 11_freq_table.sas - sex by BMI group counts (Ava) */
proc freq data=work.class_bmi;
  tabels Sex*BMI_Group / nopercent norow nocol;
run;
