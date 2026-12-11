/* 13_bmi_means.sas - BMI mean by sex (Hana) */
proc means data=work.class_bmi n mean maxdec=1;
  class Sex;
  var BMI_Score;
run;
