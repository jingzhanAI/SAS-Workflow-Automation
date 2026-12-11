/* 02_bmi.sas - BMI calculation (B) */
data work.class_bmi;
  set sashelp.class;
  BMI = (Weight * 703) / (Height**2);
  length BMI_Group $12;
  if BMI < 18.5 then BMI_Group = "Underweight";
  else if BMI < 25 then BMI_Group = "Normal";
  else BMI_Group = "Overweight";
run;
