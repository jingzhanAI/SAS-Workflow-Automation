/* 04_age_groups.sas - age bands by sex (Ava) */
data work.class_age;
  set work.class_clean;
  length Age_Band $12;
  if Age <= 12 then Age_Band = "12 and under";
  else if Age <= 14 then Age_Band = "13-14";
  else Age_Band = "15+";
run;

proc freq data=work.class_age;
  tables Age_Band*Sex / nopercent norow nocol;
run;
