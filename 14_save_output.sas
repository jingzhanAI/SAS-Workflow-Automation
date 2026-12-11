/* 14_save_output.sas - save the BMI table for reporting (Jia) */
libname out "C:\temp\sas_out";

data out.class_bmi;
  set work.class_bmi;
run;
