*===============================================================================
* ACS PROCESSED OUTCOMES
* Review lists are exported to one Excel workbook (one sheet per list):
*   $out/Review_List_<yr>_<m>.xlsx   (4_output)
* Coverage lists are filtered by DELIVERY month (YYYY/MM),
* Safety lists by ACS month (YYYY_ACS/MM_ACS), so no month keep here.
*===============================================================================

* ---------- Output for this do-file ----------
* Saved in 4_output ($out, set in the master); month added so files are not overwritten
global xlsx "$out/Review_List_${yr}_${m}.xlsx"

clear
cd "$root"
use "$final", clear
keep if $intervention                                   // only Intervention clusters

drop if inlist(CLUST_NUM, 5, 9, 11, 12)                 // excluded clusters

/*
* Populations (defined once)
global noc_live_ept  "(FORM_BDF == 1 & BDF_VITAL_STATUS == 1 & GEST_CAT == 1)"        // all live EPT delivered in the network of care
global safety1_pop   "(FORM_BDF == 1 &  BDF_ACS_RECEIVED == 1 & EUSG_ACS_AVAIL ==1)"  // ACS in NOC and delivered in NOC, one row per woman

capture drop RECEIVED_ACS RECEIVED_ACS_PLACE ADM_DEL_GT6 ADM_DEL_LT6 COVERAGE SAFE_COVERAGE OPTIMAL_SAFE_COVERAGE SAFETY1


*------------------------------------------------------------------------------
* BUILDING BLOCKS
*------------------------------------------------------------------------------
* Received ACS: ACS form filled OR reported on the delivery form
gen byte RECEIVED_ACS = (FORM_ACS1 == 1 | BDF_ACS_RECEIVED == 1)
label define ACS1 1 "Yes" 0 "No"
label values RECEIVED_ACS ACS1

* Place: 1 = within study network, 2 = outside (reported only on delivery form)
gen byte RECEIVED_ACS_PLACE = 1 if RECEIVED_ACS == 1
replace  RECEIVED_ACS_PLACE = 2 if BDF_ACS_RECEIVED == 1 & BDF_PLACE_ACS == 3 & FORM_ACS1 != 1
label define ACS_PLACE 1 "In study network" 2 "Outside network", replace
label values RECEIVED_ACS_PLACE ACS_PLACE
*/

* Admission to delivery: >6 h vs <=6 h (missing/negative hours stay missing)
capture drop ADM_DEL_LABEL ACS_DEL_DAYS_LABEL
gen      ADM_DEL_LABEL = 0 if (admission_to_del_hours >  6)  & !missing(admission_to_del_hours) & admission_to_del_hours >= 0
replace  ADM_DEL_LABEL = 1 if (admission_to_del_hours <= 6)  & !missing(admission_to_del_hours) & admission_to_del_hours >= 0
label define  ADM_DEL_LABEL1 0 "Admission to delivery > 6 hours" 1 "Admission to delivery <= 6 hours", replace
label values  ADM_DEL_LABEL ADM_DEL_LABEL1

* ACS to delivery: >7 days vs <=7 days (missing/negative days stay missing)
gen      ACS_DEL_DAYS_LABEL = 0 if (ACS_TO_DEL_D >  7)  & !missing(ACS_TO_DEL_D) & ACS_TO_DEL_D >= 0
replace  ACS_DEL_DAYS_LABEL = 1 if (ACS_TO_DEL_D <= 7)  & !missing(ACS_TO_DEL_D) & ACS_TO_DEL_D >= 0
label define  ACS_DEL_LABEL1 0 "ACS to delivery > 7 days" 1 "ACS to delivery <= 7 days", replace
label values  ACS_DEL_DAYS_LABEL ACS_DEL_LABEL1


/*
*
* * * Flow Chart

*---------------------|------------------|---------------------------------------------|----------------------------|
*all live EPT in NOC  ->  received ACS  ->  and delivered in a core facility (ACS_IF)  ->  and >=6 h before delivery
*---------------------|------------------|---------------------------------------------|----------------------------|
* Denominator         |    COVERAGE == 1 |       SAFE_COVERAGE == 1                    | OPTIMAL_SAFE_COVERAGE == 2
*---------------------|------------------|---------------------------------------------|----------------------------|

*------------------------------------------------------------------------------
* COVERAGE: denominator = ALL live EPT delivered in the NOC (same for all three)
*------------------------------------------------------------------------------
* 1. ACS received (anywhere)
gen byte COVERAGE = 0 if $noc_live_ept
replace  COVERAGE = 1 if $noc_live_ept & GA_AB_ASSESS != 5 & RECEIVED_ACS == 1       // GA_AB_ASSESS != 5: keep only if confirmed
label variable COVERAGE "ACS coverage in liveborn EPT"
label define COVERAGE 0 "No ACS" 1 "ACS", replace
label values COVERAGE COVERAGE

* 2. SAFE: ACS received AND delivered in a core facility (ACS_IF); everyone else in the denominator is 0
gen byte SAFE_COVERAGE = COVERAGE
replace  SAFE_COVERAGE = 0 if COVERAGE == 1 & ACS_IF != 1
label variable SAFE_COVERAGE "Safe ACS coverage in liveborn EPT"
label define SAFE_COVERAGE 0 "Not safe (no ACS / not in IF)" 1 "Safe ACS", replace
label values SAFE_COVERAGE SAFE_COVERAGE

* 3. OPTIMAL: safe AND dose 1 at least 6 h before delivery
gen byte OPTIMAL_SAFE_COVERAGE = SAFE_COVERAGE
replace  OPTIMAL_SAFE_COVERAGE = 2 if SAFE_COVERAGE == 1 & DAYS_ACS_TO_DEL >= 6/24 & !missing(DAYS_ACS_TO_DEL)
replace  OPTIMAL_SAFE_COVERAGE = 3 if SAFE_COVERAGE == 1 & (missing(DAYS_ACS_TO_DEL) | DAYS_ACS_TO_DEL < 0)
label variable OPTIMAL_SAFE_COVERAGE "Optimal ACS coverage in liveborn EPT (>=6 h from dose 1 to delivery)"
label define OPTIMAL_SAFE_COVERAGE 0 "Not safe" 1 "Safe ACS (<6 h before delivery)" ///
    2 "Safe ACS (>=6 h)" 3 "Safe ACS (timing unknown/invalid)", replace
label values OPTIMAL_SAFE_COVERAGE OPTIMAL_SAFE_COVERAGE

* Rates (all over the same denominator)
gen byte RATE_COVERAGE = (COVERAGE == 1)                if COVERAGE < .
gen byte RATE_SAFE     = (SAFE_COVERAGE == 1)           if COVERAGE < .
gen byte RATE_OPTIMAL  = (OPTIMAL_SAFE_COVERAGE == 2)   if COVERAGE < .

*------------------------------------------------------------------------------
* SAFETY 1: women who received ACS in the NOC and delivered in the NOC
* Unsafe = ACS at >=34 weeks by earliest USG, or no earliest USG (GA_ACS_CATU)
*------------------------------------------------------------------------------
gen byte SAFETY1 = 1 if $safety1_pop
replace  SAFETY1 = 0 if $safety1_pop & GA_ACS_CATU == 1
label variable SAFETY1 "Safety 1: at time of ACS administration"
label define SAFETY1 0 "Safe ACS" 1 "Unsafe ACS", replace
label values SAFETY1 SAFETY1

*------------------------------------------------------------------------------
* CHECKS
*------------------------------------------------------------------------------
count if COVERAGE < .
count if SAFE_COVERAGE < .
count if OPTIMAL_SAFE_COVERAGE < .            // all three counts must match
assert !(SAFE_COVERAGE == 1 & COVERAGE != 1)
tab COVERAGE ACS_IF, missing                  // how many covered EPT have no ACS_IF value

tabstat RATE_COVERAGE RATE_SAFE RATE_OPTIMAL, by(DIST_NAME) stat(mean n) format(%6.3f)
tabstat RATE_COVERAGE RATE_SAFE RATE_OPTIMAL, by(CLUSTER_TYPE) stat(mean n) format(%6.3f)
*/


* Excel helpers (xl_start, xl_sheet, xl_index) are defined in 0_1_init_setup.do
xl_start                                               // start a fresh workbook each run
*sort DIST_NAME PID BABY_ID

* Common filters
local cov_month "YYYY == $yr & MM == $m & CLUSTER_TYPE == 1 & BDF_VITAL_STATUS == 1"
local acs_month "YYYY_ACS == $yr & MM_ACS == $m & CLUSTER_TYPE == 1 & BDF_VITAL_STATUS == 1"


*------------------------------------------------------------------------------
* REVIEW LISTS -> Excel sheets
*------------------------------------------------------------------------------

* ACS COVERAGE
* Missed coverage: live EPT in the NOC with no ACS (WHO format)
xl_sheet DIST_NAME PID BABY_ID MM MM_ACS HOSPITAL_NAME_BDF HOSPITAL_NAME_ACS ADM_DEL_LABEL ACS_DEL_DAYS_LABEL BDF_PLACE_ACS BDF_FHS ///
    if COVERAGE == 0 & `cov_month', sheet("Missed ACS - WHO")

* Missed coverage: detailed
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY BDF_BIRTH_WEIGHT ///
    WEEKS_BDF_EUSG WEEKS_BDF_PROV ADM_TO_DEL_DHM BDF_ACUTE_BACT_INF HOSPITAL_NAME_SSNC BDF_FHS ///
    if COVERAGE == 0 & `cov_month', sheet("Missed ACS - Detail")

* Mandi Bahauddin: all EPT in the denominator (with and without ACS)
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY BDF_BIRTH_WEIGHT ///
    WEEKS_BDF_EUSG WEEKS_BDF_PROV ADM_TO_DEL_DHM BDF_ACUTE_BACT_INF COVERAGE BDF_LCG BDF_FHS ///
    if !missing(COVERAGE) & `cov_month' & CLUST_NUM == 7, sheet("Mandi Bahauddin EPT")

* Referral failures: EPT in the NOC who did not deliver at a core facility
xl_sheet $bdf_id HOSPITAL_NAME_BDF DIST_NAME WEEKS_BDF_EUSG WEEKS_BDF_PROV ADM_TO_DEL_DHM FORM_ACS1 BDF_ACS_RECEIVED ///
    if COVERAGE < . & ACS_IF != 1 & YYYY == $yr & MM == $m & CLUSTER_TYPE == 1, sheet("Referral Failures")


* MISUSE 1: Unsafe ACS (by month ACS was given)
xl_sheet DIST_NAME_ACS PID BABY_ID MM MM_ACS HOSPITAL_NAME_BDF HOSPITAL_NAME_ACS ADM_DEL_LABEL ACS_DEL_DAYS_LABEL BDF_PLACE_ACS ///
    if SAFETY1 == 1 & `acs_month', sheet("Unsafe ACS - WHO")

xl_sheet $acs_id BDF_DT_DELIVERY ACS_DT_EARLY_USG1 ACS_GA_EARLYUSG_WKS1 ACS_GA_EARLYUSG_DAYS1 WEEKS_ACS_EUSG ACS_TO_DEL_DHM ///
    if SAFETY1 == 1 & `acs_month', sheet("Unsafe ACS - Detail")

xl_index                                               // Index sheet: list of sheets + row counts
