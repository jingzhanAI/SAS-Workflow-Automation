/* 02_bmi.sas - BMI calculation (B) */
data work.class_bmi;
  set sashelp.class;
  BMI = (Weight * 703) / (Height**2);
  length BMI_Band $12;
  if BMI < 18.5 then BMI_Band = "Underweight";
  else if BMI < 25 then BMI_Band = "Normal";
  else BMI_Band = "Overweight";
run;
