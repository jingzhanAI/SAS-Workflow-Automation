/* Stream the two partitions in student order. The timing excludes this check. */
options fullstimer;
libname bench "%sysget(BENCH_ROOT)" access=readonly;
libname part1 "%sysget(BENCH_ONE)" access=readonly;
libname part2 "%sysget(BENCH_TWO)" access=readonly;
data work.combined / view=work.combined;
  set part1.joined part2.joined;
run;
proc compare base=bench.truth compare=work.combined method=absolute criterion=0 noprint;
run;
%put BENCH_PARITY &sysinfo;
%put BENCH_COMPLETE;
