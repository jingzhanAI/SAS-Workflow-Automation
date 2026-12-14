/* 17_cleanup.sas - list the working folder, then show a sample (Gus) */
filename wrk "%sysfunc(pathname(work))";

data work.folder_list;
  length name $256;
  did = dopen("wrk");
  if did > 0 then do;
    do i = 1 to dnum(did);
      name = dread(did, i);
      output;
    end;
    rc = dclose(did);
  end;
  keep name;
run;

proc print data=work.folder_list;
run;

filename wrk clear;

proc print data=work.class_bmi(obs=3);
run;
