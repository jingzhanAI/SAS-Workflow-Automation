/* 14_save_output.sas - save the BMI table for reporting (Jia) */
%let outdir=%sysfunc(pathname(work));
libname out "&outdir";

data out.class_bmi;
  set work.class_bmi;
run;
