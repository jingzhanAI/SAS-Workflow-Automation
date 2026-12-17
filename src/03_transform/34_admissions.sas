/* Synthetic graduate admissions. Class of 2025 district aggregates only. */
data work.bands;
  infile "config/admissions.csv" dsd truncover firstobs=2;
  input band districts sat_pct act_pct either_pct both_pct sat_mean act_mean
        sat_crit act_crit either_crit either_tsi;
  if nmiss(of _numeric_) or band ne _n_ or districts<50
     or min(sat_pct,act_pct,both_pct)<0 or max(sat_pct,act_pct)>either_pct
     or either_pct>100 or abs(sat_pct+act_pct-either_pct-both_pct)>0.11
     or min(sat_crit,act_crit,either_crit,either_tsi)<0
     or max(sat_crit,act_crit,either_crit,either_tsi)>100 then do;
    put 'ERROR: Invalid admissions calibration';
    abort cancel 8;
  end;
run;
data mart.admissions(keep=academic_year district_id school_id student_id band sat act
     either both sat_total act_composite meets_criterion tsi_both);
  call streaminit(&edu_seed);
  set mart.student_year(where=(graduated=1));
  idx=1+mod(district_id-1,5);
  set work.bands point=idx nobs=levels;
  if levels ne 5 then abort cancel 8;
  draw=100*rand('uniform');
  either=(draw<either_pct);
  sat=(draw<sat_pct);
  both=(draw<min(sat_pct,both_pct));
  act=(both or (either and not sat));
  if either then do;
    /* Shared rank correlates the two scores. Within-group spreads are assumptions. */
    rank=rand('uniform');
    if sat then do;
      p=sat_crit/100;
      if rank<p then sat_total=round(1180+180*rand('uniform'),10);
      else sat_total=round(max(400,min(1170,(sat_mean-p*1270)/(1-p)
                       +300*(rand('uniform')-0.5))),10);
    end;
    if act then do;
      p=act_crit/100;
      if rank<p then act_composite=round(24+6*rand('uniform'));
      else act_composite=round(max(1,min(23,(act_mean-p*27)/(1-p)
                           +8*(rand('uniform')-0.5))));
    end;
    meets_criterion=(sat_total>=1180 or act_composite>=24);
    tsi_both=(rank<either_tsi/100);
  end;
run;
proc sql;
  create table mart.admission_district as
    select district_id,band,count(*) as graduates,sum(sat) as sat_n,sum(act) as act_n,
      sum(both) as both_n,sum(either) as tested,mean(either) as participation,
      mean(sat_total) as sat_mean,mean(act_composite) as act_mean,
      mean(meets_criterion) as criterion_rate,mean(tsi_both) as tsi_rate
    from mart.admissions group by district_id,band order by district_id;
quit;
proc export data=mart.admission_district outfile="&edu_root/admissions.csv" dbms=csv replace;
run;
