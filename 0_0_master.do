* ACSIR Phase II master do-file v.04-12-2026
version 18                      
clear all
set more off

* ---------- Paths: change only here ----------
global root  "D:/ACSIR Data Management/Phase 2/data_pipeline_analysis"
global code  "$root/0_code"
global raw   "$root/1_raw"
global ref   "$root/2_reference"
global proc  "$root/3_processed"
global out   "$root/4_output"
global pbi   "$out/powerbi"
global log   "$root/logs"
global fig   "$out/figures"     // all charts / visuals (.png)
global tab   "$out/tables"      // summary tables (.xlsx)

* ---------- Key datasets ----------
global final     "$proc/Full_database_analysis_P2_LONG_M_PK.dta"   // final analysis dataset
global final_csv "$pbi/Full_database_analysis_P2_LONG_M_PK.csv"    // Power BI feed

global wide         "$proc/Full_integerated_database_analysis_P2.dta" // wide format dataset
global wide_csv     "$pbi/Full_integerated_database_analysis_P2.csv" // wide format dataset

* Create output folders if missing (capture = no error if it already exists)
capture mkdir "$log"
capture mkdir "$proc"
capture mkdir "$out"
capture mkdir "$pbi"
capture mkdir "$fig"
capture mkdir "$tab"

cd "$root"


* ---------- Switches: 1 = run, 0 = skip ----------
local build   1     // 1_x  rebuild analysis datasets
local qc      1     // 2_x  data quality
local kpi     1     // 3_x  KPI cascade and reports
local outcome 1     // 4_x  outcome processing
local fig     0     // 5_x  maps and plots (slow)

cap log close _all
log using "$log/master_run.log", replace text name(master)
timer clear 1

run "$code/0_1_init_setup.do"            // shared globals

do "$code/1_0. data_compilation.do" 

* do "$code/2_0 qc_check.do" 

do "$code/3_0 analysis.do" 

do "$code/4_0. identifying_heavy_EPT.do" 

