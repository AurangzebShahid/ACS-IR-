# ACS-IR Phase II: Stata Data Pipeline

Stata code that compiles, checks and analyses data from the WHO-funded ACS-IR
(antenatal corticosteroids implementation research) study in Pakistan. The final
dataset feeds Power BI dashboards for monthly monitoring.

> **Code only. No participant data or study datasets are included or may be committed.**

## Folders

| Folder | Contents |
|---|---|
| `0_code` | Stata do-files |
| `1_raw` | Raw form exports (not in repo) |
| `2_reference` | Lookup and reference files (not in repo) |
| `3_processed` | Analysis-ready datasets (not in repo) |
| `4_output` | Excel query workbooks, `figures/`, `tables/`, `powerbi/` |
| `5_dashboards` | Power BI project |
| `logs` | Run logs |

## Do-files

| File | Purpose |
|---|---|
| `0_0_master.do` | Sets paths and runs everything in order |
| `0_1_init_setup.do` | Reporting month, shared macros and Excel helper programs |
| `1_0. data_compilation.do` | Merges study forms into one dataset, creates variables |
| `2_0 qc_check.do` | Data quality checks; queries exported to `QC_Queries_<yr>_<m>.xlsx` |
| `2_1 duplicate_check.do` | Duplicate record checks |
| `3_0 analysis.do` | ACS coverage and safety review lists (`Review_List_<yr>_<m>.xlsx`) |
| `4_0. identifying_heavy_EPT.do` | Extremely preterm babies with birthweight ≥ 2500 g (`Heavy_EPT_<yr>_<m>.xlsx`) |

## How to run

1. In `0_0_master.do`, set the project folder:
   ```stata
   global root "D:/your/path/data_pipeline_analysis"

## Figures
1. Examples 1. This charts flags the outliers based on the gestational age to birthweight ratio 
https://github.com/AurangzebShahid/ACS-IR-/blob/main/z1.%20fig%201.png

##Author
Aurangzeb Shahid, Data Manager, PHC Global.
Legacy code: WHO Technical Team, Geneva.
