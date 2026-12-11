/* 05_sex_summary.sas - metric summary by sex (Ben) */
proc means data=work.class_clean noprint nway;
  class Sex;
  var Height_cm Weight_kg;
  output out=work.sex_summary mean= std= / autoname;
run;

proc print data=work.sex_summary noobs;
run;
