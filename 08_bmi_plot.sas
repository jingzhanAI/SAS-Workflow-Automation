/* 08_bmi_plot.sas - BMI distribution (Hana) */
proc sgplot data=work.class_bmi;
  histogram BMI_Value;
  density BMI_Value / type=kernel;
run;
