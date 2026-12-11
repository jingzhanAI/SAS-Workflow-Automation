/* 08_bmi_plot.sas - BMI distribution (Hana) */
proc sgplot data=work.class_bmi;
  histogram BMI;
  density BMI / type=kernel;
run;
