*===============================================================================
* HEAVY EPT: live EPT by earliest USG (28-33.9 wk) with birthweight >= 2500 g
* Output: $out/Heavy_EPT_<yr>_<m>.xlsx   (4_output)
* Macros ($bdf_id ...) and Excel helpers are defined in 0_1_init_setup.do
*===============================================================================

* ---------- Output for this do-file ----------
global xlsx "$out/Heavy_EPT_${yr}_${m}.xlsx"

clear
cd "$root"
use "$final", clear

xl_start                                                     // fresh workbook each run

drop if inlist(CLUST_NUM, 5, 9, 11, 12)                      // drop pilot/excluded clusters
keep if STATUS == 1                                          // valid/active record
keep if BDF_VITAL_STATUS == 1                                // live births only
keep if GEST_CAT_4 == 1                                      // EPT by EUSG: 28.0-33.9 weeks

gen byte HEAVY_EPT = (BDF_BIRTH_WEIGHT >= 2500 ///
    & !inlist(BDF_BIRTH_WEIGHT, 8888, 9999) ///
    & !missing(BDF_BIRTH_WEIGHT))

gen GA_DIFF_WEEKS = BDF_GA_WEEKS - WEEKS_BDF_EUSG ///
    if !missing(BDF_GA_WEEKS) & !inlist(BDF_GA_WEEKS,88,99) & !missing(WEEKS_BDF_EUSG)
label variable GA_DIFF_WEEKS "Provider GA minus earliest-USG GA (weeks)"

sort DIST_NAME HOSPITAL_NAME_BDF BDF_DT_DELIVERY

xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY ///
    WEEKS_BDF_EUSG WEEKS_BDF_PROV GA_DIFF_WEEKS BDF_BIRTH_WEIGHT BDF_ANC_PATIENT_STATUS ///
    if HEAVY_EPT == 1 & YYYY == $yr & MM == $m, ///
    sheet("Heavy EPT") desc("Live EPT by earliest USG with birthweight >= 2500 g (current month)")

xl_index                                                     // Index sheet: sheets + row counts
