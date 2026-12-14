/* 16_sales_summary.sas - revenue by region (Fay) */
proc means data=sashelp.sales_2026 sum;
  class Region;
  var Revenue;
run;
