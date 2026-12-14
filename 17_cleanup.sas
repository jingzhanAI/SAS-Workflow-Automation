/* 17_cleanup.sas - list the working folder, then show a sample (Gus) */
x "dir";

proc print data=work.class_bmi(obs=3);
run;
