/* 10_validate.sas - data quality checks (Jia) */
proc sql;
  select count(*) as n_rows,
         sum(missing(Height_cm)) as n_missing_height,
         sum(missing(Weight_kg)) as n_missing_weight
  from work.class_clean;
quit;
