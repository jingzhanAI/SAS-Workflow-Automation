/* 15_top_bmi.sas - the five highest BMI students (Eli) */
proc sort data=work.class_bmi out=work.top_bmi;
  by descending BMI;
run;

proc print data=work.top_bmi(obs=5);
  var Name BMI BMI_Group;
run;
