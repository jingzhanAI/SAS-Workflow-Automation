/* 12_merge_age.sas - add BMI group to the clean data (Ben) */
proc sort data=work.class_prep out=work.class_prep_s;
  by Name;
run;

proc sort data=work.class_bmi out=work.class_bmi_s;
  by Name;
run;

data work.class_joined;
  merge work.class_prep_s work.class_bmi_s(keep=Name BMI_Value BMI_Group);
  by Name;
run;
