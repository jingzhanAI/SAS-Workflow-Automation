/* 01_prep.sas - data preparation (JZ) */
data work.class_clean;
  set sashelp.class;
  where Height > 0 and Weight > 0;
  Height_cm = Height * 2.54;
  Weight_kg = Weight * 0.4536;
run;
