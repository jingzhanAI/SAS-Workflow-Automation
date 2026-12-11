/* 12_merge_age.sas - add BMI group to the clean data (Ben) */
data work.class_joined;
  merge work.class_prep work.class_bmi(keep=Name Age BMI BMI_Group);
  by Age;
run;
