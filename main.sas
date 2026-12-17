/* Education pipeline entry point. Launch with ci/run_sas.ps1. */
%include "config/00_environment.sas";
%include "macros/01_controls.sas";
%dq_init(&edu_root);
%include "macros/02_rules.sas";
%include "macros/03_statistics.sas";
%include "src/01_extract/10_generate.sas";
%include "src/01_extract/11_extract.sas";
%include "src/02_stage/20_clean.sas";
%include "src/03_transform/30_join.sas";
%include "src/03_transform/31_dimensions.sas";
%include "src/03_transform/32_facts.sas";
%include "src/03_transform/33_load.sas";
%include "src/03_transform/34_admissions.sas";
%include "src/04_statistics/40_validate.sas";
