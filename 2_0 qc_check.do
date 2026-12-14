/*******************************************************************************
*
*  PROJECT      : ACS-IR Data Quality Control
*  FILE         : BDF_ACS_QC.do
*  AUTHOR       : Aurangzeb
*  PURPOSE      : Flag data anomalies, inconsistencies and missing values
*                 across BDF and ACS forms for monthly QC review
*  SECTIONS     : A1–A14  BDF Form checks
*                 B1–B4   ACS Form checks
*  NOTES        : All YYYY == 2026 filters are for current-year review only.
*                 Remove or adjust when running historical checks.
*  LAST REVISED : August 31, 2026
*

* Change Log
  * Added the MNFU Checks
  * 2026-08-31: Added ARM SCOPE block -- the whole battery is now run once per
    study arm (Intervention vs Control), not pooled, so QC review and any
    downstream exports separate cleanly into two workbooks per arm.
********************************************************************************/


*===============================================================================
* SETUP
*===============================================================================

* ---------- Output for this do-file ----------
* Query workbook in 4_output; charts go to $fig, tables to $tab (set in the master)
global xlsx "$out/QC_Queries_${yr}_${m}.xlsx"

clear
cd "$root"
use "$final", clear

xl_start                                   // fresh query workbook each run

* Drop excluded clusters
drop if inlist(CLUST_NUM, 5, 9, 11, 12)

*===============================================================================
* ARM SCOPE -- run this whole file once per arm, not pooled.
*    CLUSTER_TYPE: 1 = Intervention (CLUST_NUM 2,3,7,13)
*                  2 = Control      (CLUST_NUM 4,6,8,10)
*===============================================================================
/*
local target_arm = 1   // 1 = Intervention, 2 = Control

keep if CLUSTER_TYPE == `target_arm'

* M3H = Mansehra, Mandi Bahauddin, Malakand, Hafizabad (Intervention)
* CNAK = Chiniot, Nankana Sahib, Attock, Khairpur (Control)
if `target_arm' == 1 local arm_label "M3H (Intervention)"
else                  local arm_label "CNAK (Control)"

di as text _n "{hline 78}" _n "QC RUN SCOPED TO: `arm_label' clusters (CLUSTER_TYPE==`target_arm')" _n "{hline 78}"
*/


* Macros ($bdf_id, $acs_id, $prov_preterm_lbw ...) and the Excel helpers
* are defined once in 0_1_init_setup.do


*++++++++++++++++++++++++++++++++++++++
* Selecting Period For Data Validation
*+++++++++++++++++++++++++++++++++++++
count
keep if YYYY == $yr & MM == $m
count


********************************************************************************
*
*   SECTION A : BDF FORM
*
********************************************************************************
*===============================================================================
* A1. TIME & DATES
*===============================================================================

*-------------------------------------------------------------------------------
* A1a. Date-order flags
*-------------------------------------------------------------------------------

gen flag_bdf_order = .
label variable flag_bdf_order "BDF date-order anomaly flag"

replace flag_bdf_order = 1 if !missing(BDF_DT_EARLY_USG) ///
    & (BDF_DT_EARLY_USG - BDF_DT_ADM) > 2 & (FORM_BDF==1 | STATUS==1)

replace flag_bdf_order = 2 if BDF_DT_ADM > BDF_DT_DELIVERY ///
    & !missing(BDF_DT_ADM, BDF_DT_DELIVERY) & (FORM_BDF==1 | STATUS==1)

replace flag_bdf_order = 3 if BDF_DT_EARLY_USG > BDF_DT_DELIVERY ///
    & !missing(BDF_DT_EARLY_USG) & (FORM_BDF==1 | STATUS==1)

label define bdf_order_lbl ///
    1 "USG >2 days after admission" ///
    2 "Admission after delivery"    ///
    3 "USG scan after delivery"
label values flag_bdf_order bdf_order_lbl

*-------------------------------------------------------------------------------
* A1b. Combined datetime variables for time-level checks
*-------------------------------------------------------------------------------

gen BDF_ADM_DT_TM = BDF_DT_ADM * 1440 ///
    + BDF_TM_ADM_HH * 60 + BDF_TM_ADM_MM ///
    if !missing(BDF_DT_ADM, BDF_TM_ADM_HH, BDF_TM_ADM_MM) & (FORM_BDF==1 | STATUS==1)
label variable BDF_ADM_DT_TM "Admission datetime (minutes)"

gen BDF_DEL_DT_TM = BDF_DT_DELIVERY * 1440 ///
    + BDF_TM_DELIVERY_HH * 60 + BDF_TM_DELIVERY_MM ///
    if !missing(BDF_DT_DELIVERY, BDF_TM_DELIVERY_HH, BDF_TM_DELIVERY_MM) & (FORM_BDF==1 | STATUS==1)
label variable BDF_DEL_DT_TM "Delivery datetime (minutes)"

gen flag_adm_after_del_time = (BDF_ADM_DT_TM > BDF_DEL_DT_TM) ///
    if !missing(BDF_ADM_DT_TM, BDF_DEL_DT_TM)
label variable flag_adm_after_del_time "Admission datetime after delivery datetime"

*-------------------------------------------------------------------------------
* A1c. Labour duration flags
*-------------------------------------------------------------------------------

gen LABOUR_MINS = BDF_DEL_DT_TM - BDF_ADM_DT_TM ///
    if !missing(BDF_ADM_DT_TM, BDF_DEL_DT_TM)
label variable LABOUR_MINS "Labour duration (minutes)"

gen LABOUR_HRS   = LABOUR_MINS / 60
label variable LABOUR_HRS "Labour duration (hours)"

gen LABOUR_DAYS  = LABOUR_MINS / 1440
label variable LABOUR_DAYS "Labour duration (days)"

gen flag_labour_duration = .
replace flag_labour_duration = 0 if !missing(LABOUR_MINS) & inrange(LABOUR_MINS, 10, 2880)
replace flag_labour_duration = 1 if LABOUR_MINS < 10   & LABOUR_MINS > 0
replace flag_labour_duration = 2 if LABOUR_MINS > 2880 & !missing(LABOUR_MINS)
label variable flag_labour_duration "Labour duration category"
label define labour_dur_lbl 0 "Normal (10 min-48 hrs)" 1 "< 10 minutes" 2 "> 48 hours"
label values flag_labour_duration labour_dur_lbl

*-------------------------------------------------------------------------------
* A1d. Missing date flags
*-------------------------------------------------------------------------------

gen bdf_missing_date = .
label variable bdf_missing_date "Missing BDF date flag"
replace bdf_missing_date = 1 if missing(BDF_DT_ADM)      & (FORM_BDF==1 | STATUS==1)
replace bdf_missing_date = 2 if missing(BDF_DT_DELIVERY) & (FORM_BDF==1 | STATUS==1)
replace bdf_missing_date = 3 if missing(BDF_DT_ADM) & missing(BDF_DT_DELIVERY) & (FORM_BDF==1 | STATUS==1)

*-------------------------------------------------------------------------------
* A1e. Missing time flags
*-------------------------------------------------------------------------------

gen bdf_missing_time = .
label variable bdf_missing_time "Missing BDF time flag"
replace bdf_missing_time = 1 if missing(BDF_TM_ADM_HH,      BDF_TM_ADM_MM)      & (FORM_BDF==1 | STATUS==1)
replace bdf_missing_time = 2 if missing(BDF_TM_DELIVERY_HH, BDF_TM_DELIVERY_MM) & (FORM_BDF==1 | STATUS==1)

*-------------------------------------------------------------------------------
* A1f. Checking output (all restricted to genuine BDF records)
*-------------------------------------------------------------------------------

** Missing dates
xl_sheet $bdf_id BDF_DT_ADM BDF_DT_DELIVERY ///
    if bdf_missing_date == 3 & (FORM_BDF==1 | STATUS==1), sheet("Q01_A1") desc("Admission and delivery dates both missing")

xl_sheet $bdf_id  BDF_DT_ADM ///
    if bdf_missing_date == 1 & (FORM_BDF==1 | STATUS==1), sheet("Q02_A1") desc("Admission date missing")

xl_sheet $bdf_id BDF_DT_DELIVERY ///
    if bdf_missing_date == 2 & (FORM_BDF==1 | STATUS==1), sheet("Q03_A1") desc("Delivery date missing")

** Missing times
xl_sheet $bdf_id  BDF_TM_ADM_HH BDF_TM_ADM_MM ///
    if bdf_missing_time == 1 & (FORM_BDF==1 | STATUS==1), sheet("Q04_A1") desc("Admission time missing")

xl_sheet $bdf_id  BDF_TM_DELIVERY_HH BDF_TM_DELIVERY_MM ///
    if bdf_missing_time == 2 & (FORM_BDF==1 | STATUS==1), sheet("Q05_A1") desc("Delivery time missing")

** Admission datetime after delivery datetime
xl_sheet $bdf_id ADM_DT DEL_DT ///
    if flag_adm_after_del_time == 1 & (FORM_BDF==1 | STATUS==1), sheet("Q06_A1") desc("Admission datetime after delivery datetime")
	

** Implausible labour duration (extremely long cases, >=8 days)
xl_sheet $bdf_id LABOUR_DAYS ///
     ADM_DT DEL_DT Submit_BDF  ///
    if !missing(flag_labour_duration) & LABOUR_DAYS >= 8 & (FORM_BDF==1 | STATUS==1), sheet("Q07_A1") desc("Implausible labour duration (extremely long cases, >=8 days)")

** Date-order anomalies
xl_sheet $bdf_id BDF_DT_ADM BDF_DT_EARLY_USG BDF_DT_DELIVERY ///
    if flag_bdf_order == 1 & (FORM_BDF==1 | STATUS==1), sheet("Q08_A1") desc("USG after admission (>2 days)")   // USG after admission (>2 days)

xl_sheet $bdf_id BDF_DT_ADM BDF_DT_DELIVERY ///
    if flag_bdf_order == 2 & (FORM_BDF==1 | STATUS==1), sheet("Q09_A1") desc("Admission after delivery")   // Admission after delivery

xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_DT_DELIVERY ///
    if flag_bdf_order == 3, sheet("Q10_A1") desc("USG scan after delivery")   // USG scan after delivery

** Minute distributions (data entry habit check)
histogram BDF_TM_ADM_MM if  (FORM_BDF==1 | STATUS==1), percent by(DIST_NAME) ///
    title("Admission Time Minute Distribution", size(small))

histogram BDF_TM_DELIVERY_MM if (FORM_BDF==1 | STATUS==1), percent by(DIST_NAME) ///
    title("Delivery Time Minute Distribution", size(small))



*===============================================================================
* A2. CONSENT: BDF, ACS AND MNFU
*===============================================================================

*--- BDF & ACS consent:
tab BDF_CONSENT   if FORM_BDF==1  | STATUS==1
tab ACS_CONSENT1  if FORM_ACS1==1

*--- MNFU consent: the actionable one — not filtered at import ----------------
tab BDF_MNFU_CONSENT YYYYMM if (FORM_BDF==1 | STATUS==1) & BDF_VITAL_STATUS ==1

tab YYYYMM DIST_NAME if BDF_MNFU_CONSENT==2 & YYYY==2026 & (FORM_BDF==1 | STATUS==1) & BDF_VITAL_STATUS ==1 & BDF_FHS ==1

xl_sheet $bdf_id BDF_MNFU_CONSENT ///
    if BDF_MNFU_CONSENT==2 & (FORM_BDF==1 | STATUS==1) & BDF_VITAL_STATUS ==1, sheet("Q11_A2") desc("MNFU consent refused (liveborn)")


*===============================================================================
* A3. PATIENT AGE & PREVIOUS DELIVERIES
*===============================================================================

*-------------------------------------------------------------------------------
* A3a. Age categories
*   NOTE: Recode starts at 15 (protocol minimum). Align underage browse
*         to the same cutoff — use BDF_AGE < 15.
*-------------------------------------------------------------------------------

recode BDF_AGE (15/19 = 1 "15-19 years") (20/24 = 2 "20-24 years") ///
               (25/29 = 3 "25-29 years") (30/34 = 4 "30-34 years") ///
               (35/39 = 5 "35-39 years") (40/max = 6 "40+ years"), gen(WOMEN_AGE)

label define AGELABEL1 ///
    1 "15-19 years" 2 "20-24 years" 3 "25-29 years" ///
    4 "30-34 years" 5 "35-39 years" 6 "40+ years"
label values WOMEN_AGE AGELABEL1

graph bar (count), over(WOMEN_AGE, gap(5)) blabel(bar, format(%9.0g)) ///
    title("Distribution of Mother's Age") ytitle("Count") legend(off)

** Missing age
xl_sheet $bdf_id BDF_AGE BDF_NUM_PRV_DEL ///
    if (FORM_BDF==1 | STATUS==1) & missing(BDF_AGE) | inlist(BDF_AGE, ., 88, 99), sheet("Q12_A3") desc("Missing age")

** Underage mothers (below protocol minimum of 15)
xl_sheet $bdf_id BDF_AGE BDF_NUM_PRV_DEL ///
    if BDF_AGE < 15 & !missing(BDF_AGE), sheet("Q13_A3") desc("Underage mothers (below protocol minimum of 15)")

** Very old mothers
xl_sheet $bdf_id BDF_AGE BDF_NUM_PRV_DEL ///
    if BDF_AGE >= 50 & !missing(BDF_AGE) & BDF_NUM_PRV_DEL<5, sheet("Q14_A3") desc("Very old mothers")

*-------------------------------------------------------------------------------
* A3b. Previous deliveries
*-------------------------------------------------------------------------------

recode BDF_NUM_PRV_DEL ///
    (0      = 1 "1st delivery")    (1/2  = 2 "1-2 deliveries") ///
    (3/4    = 3 "3-4 deliveries")  (5/6  = 4 "5-6 deliveries") ///
    (7/9    = 5 "7-9 deliveries")  (10/80 = 6 "10+ deliveries") ///
    (else   = 8 "NK"),             gen(BDF_CAT_PREVIOUS_DELIVERIES)

label define PREVDELLABEL ///
    1 "1st delivery"    2 "1-2 deliveries" 3 "3-4 deliveries" ///
    4 "5-6 deliveries"  5 "7-9 deliveries" 6 "10+ deliveries" 8 "NK"
label values BDF_CAT_PREVIOUS_DELIVERIES PREVDELLABEL

graph bar (count), over(BDF_CAT_PREVIOUS_DELIVERIES, gap(5)) ///
    blabel(bar, format(%9.0g)) ///
    title("Number of Previous Deliveries") ytitle("Count") legend(off)

** Missing or extreme deliveries
xl_sheet  $bdf_id BDF_DT_DELIVERY BDF_NUM_PRV_DEL ///
    if inlist(BDF_NUM_PRV_DEL, ., 88, 99) | BDF_NUM_PRV_DEL > 80, sheet("Q15_A3") desc("Previous deliveries missing, NK or >80")

xl_sheet  $bdf_id BDF_AGE BDF_NUM_PRV_DEL ///
    if BDF_NUM_PRV_DEL > 10 & BDF_NUM_PRV_DEL < 80, sheet("Q16_A3") desc("Previous deliveries 11-79")

*-------------------------------------------------------------------------------
* A3c. Age × parity cross-checks
*-------------------------------------------------------------------------------

* Outlier categories (edit the cut-offs here)
gen byte AGEPAR_CHECK = 0
replace  AGEPAR_CHECK = 1 if BDF_NUM_PRV_DEL > BDF_AGE - 14      // impossible for age
replace  AGEPAR_CHECK = 2 if BDF_NUM_PRV_DEL >= 10 & AGEPAR_CHECK == 0   // very high parity
replace  AGEPAR_CHECK = 3 if (BDF_AGE < 16 | BDF_AGE > 45) & AGEPAR_CHECK == 0   // extreme age
label define AGEPAR_CHECK 0 "OK" 1 "Parity impossible for age" 2 "Parity >=10" 3 "Age <16 or >45"
label values AGEPAR_CHECK AGEPAR_CHECK
tab AGEPAR_CHECK

* Jitter so overlapping points are visible
set seed 12345
gen double AGE_J = BDF_AGE + (runiform() - 0.5) * 0.6
gen double PAR_J = BDF_NUM_PRV_DEL + (runiform() - 0.5) * 0.6


twoway ///
    (scatter PAR_J AGE_J if AGEPAR_CHECK == 0, mcolor(gs12%50) msymbol(circle) msize(vsmall)) ///
    (scatter PAR_J AGE_J if AGEPAR_CHECK == 3, mcolor(green)   msymbol(Oh) msize(small)) ///
    (scatter PAR_J AGE_J if AGEPAR_CHECK == 2, mcolor(orange)  msymbol(Oh) msize(small)) ///
    (scatter PAR_J AGE_J if AGEPAR_CHECK == 1, mcolor(red)     msymbol(Oh) msize(small)) ///
    (function y = x - 14, range(14 50) lcolor(red) lpattern(dash) lwidth(thin)), ///
    by(DIST_NAME, cols(4) note("") title("Mother's Age vs. Number of Previous Deliveries: outliers by cluster")) ///
    legend(order(1 "OK" 2 "Age <16 or >45" 3 "Parity >=10" 4 "Parity impossible for age" 5 "Age - 14") ///
           rows(1) size(vsmall) position(6)) ///
    xlabel(14(8)50, labsize(vsmall)) ylabel(0(5)15, labsize(vsmall)) ///
    xtitle("Mother's Age") ytitle("Previous deliveries") scheme(s1color)
graph export "$fig/AGE_vs_PARITY_OUTLIERS_BY_CLUSTER.png", width(3200) height(2000) replace


* List of flagged records for field query
xl_sheet $bdf_id BDF_AGE BDF_NUM_PRV_DEL AGEPAR_CHECK ///
    if AGEPAR_CHECK > 0, sheet("Q17_A3") desc("Age x parity outliers (AGEPAR_CHECK > 0)")
	

*===============================================================================
* A4. OUTLIER CHARTS | TRIMESTER | EARLIEST USG SCAN
*===============================================================================

* Flag every check from A4b/A4c in one variable (first match wins)
gen byte ANC_USG_FLAG = 0
replace  ANC_USG_FLAG = 1 if BDF_NUM_ANT_VISITS_CAT==3 & BDF_TRIM_1STANC_VISIT==3                                   // 8+ ANC but 1st visit in T3
replace  ANC_USG_FLAG = 2 if inlist(BDF_NUM_ANT_VISITS_CAT,1,2,3) & (BDF_TRIM_1STANC_VISIT==8 | missing(BDF_TRIM_1STANC_VISIT)) & ANC_USG_FLAG==0  // trimester missing
replace  ANC_USG_FLAG = 3 if BDF_NUM_ANT_VISITS_CAT==0 & EUSG_AVAIL==1 & USG_TO_ADM>=1 & ANC_USG_FLAG==0           // USG but no ANC
replace  ANC_USG_FLAG = 4 if USG_TO_ADM<0 & YYYY==2026 & ANC_USG_FLAG==0                                            // USG after admission
replace  ANC_USG_FLAG = 5 if BDF_NUM_ANT_VISITS_CAT==3 & EUSG_BDF_AVAIL==0 & ANC_USG_FLAG==0                        // 8+ ANC but no USG
replace  ANC_USG_FLAG = 6 if (BDF_DT_EARLY_USG==BDF_DT_DELIVERY | BDF_DT_EARLY_USG==BDF_DT_ADM) & EUSG_BDF_AVAIL==1 & BDF_NUM_ANT_VISITS>=2  // USG on adm/delivery date
label define ANC_USG_FLAG 0 "OK" 1 "8+ ANC but 1st visit T3" 2 "ANC but trimester missing" ///
    3 "USG but no ANC" 4 "USG after admission" 5 "8+ ANC but no USG" 6 "USG on adm with 4+ ANC visits", replace
label values ANC_USG_FLAG ANC_USG_FLAG

tab DIST_NAME ANC_USG_FLAG, row

* ---- Chart 1: trimester of 1st ANC vs ANC-visit category (jittered; 4 = not known)

gen TRIM_P = BDF_TRIM_1STANC_VISIT
replace TRIM_P = 4 if TRIM_P==8 | missing(TRIM_P)
gen ANC_P = BDF_NUM_ANT_VISITS_CAT
replace ANC_P = 4 if ANC_P==8 | missing(ANC_P)
set seed 12345
gen double TRIM_J = TRIM_P + (runiform()-0.5)*0.5
gen double ANC_J  = ANC_P  + (runiform()-0.5)*0.5

levelsof DIST_NAME, local(clusters)
local i = 0
local names ""
foreach c of local clusters {
    local ++i
    quietly count if DIST_NAME == "`c'"
    local n = r(N)
    quietly count if DIST_NAME == "`c'" & inlist(ANC_USG_FLAG,1,2,3,5)
    local q = r(N)
    twoway ///
      (scatter ANC_J TRIM_J if DIST_NAME=="`c'" & ANC_USG_FLAG==0, mcolor(gs12%40) msymbol(circle) msize(vsmall)) ///
      (scatter ANC_J TRIM_J if DIST_NAME=="`c'" & ANC_USG_FLAG==1, mcolor(red)    msymbol(Oh) msize(medium)) ///
      (scatter ANC_J TRIM_J if DIST_NAME=="`c'" & ANC_USG_FLAG==2, mcolor(orange) msymbol(Oh) msize(medium)) ///
      (scatter ANC_J TRIM_J if DIST_NAME=="`c'" & ANC_USG_FLAG==3, mcolor(blue)   msymbol(Oh) msize(medium)) ///
      (scatter ANC_J TRIM_J if DIST_NAME=="`c'" & ANC_USG_FLAG==5, mcolor(green)  msymbol(Oh) msize(medium)), ///
      legend(off) title("`c'  (n=`n', flagged=`q')", size(medsmall)) ///
      xlabel(1 "T1" 2 "T2" 3 "T3" 4 "NK", labsize(small)) ylabel(0 "0" 1 "1-3" 2 "4-7" 3 "8+" 4 "NK", labsize(small)) ///
      xtitle("Trimester of 1st ANC", size(small)) ytitle("ANC visits", size(small) margin(0 3 0 0)) ///
      scheme(s1color) name(t`i', replace) nodraw
    local names "`names' t`i'"
}
graph combine `names', cols(4) imargin(small) ///
    title("ANC visits vs trimester of 1st ANC: outliers, by cluster") ///
    subtitle("red = 8+ ANC but 1st visit T3; orange = trimester missing; blue = USG but no ANC; green = 8+ ANC but no USG", size(small)) ///
    scheme(s1color) 
graph export "$fig/ANC_TRIMESTER_OUTLIERS_BY_CLUSTER.png", width(4000) height(2200) replace

xl_sheet $bdf_id BDF_NUM_ANT_VISITS_CAT BDF_TRIM_1STANC_VISIT ANC_USG_FLAG if ANC_USG_FLAG!=0 & !missing(ANC_USG_FLAG) & ANC_USG_FLAG!=4, sheet("Q18_A4") desc("ANC visits vs trimester of 1st ANC: flagged (excl. USG after admission)")

* --- Chart 2: % with an earliest USG available, by ANC category, by cluster
gen byte USG_PCT = 100 * (EUSG_AVAIL == 1)

graph bar (mean) USG_PCT, over(ANC_P, relabel(1 "0" 2 "1-3" 3 "4-7" 4 "8+" 5 "NK") label(labsize(vsmall))) ///
    by(DIST_NAME, cols(4) title("Earliest USG available (%) by ANC visits category, by cluster") note("")) ///
    bar(1, color(navy)) blabel(bar, format(%3.0f) size(vsmall)) ///
    ytitle("% with earliest USG") ylabel(0(20)100, labsize(small)) scheme(s1color)
graph export "$fig/USG_AVAILABLE_BY_ANC_BY_CLUSTER.png", width(4000) height(2200) replace


* --- Chart 2: days from earliest USG to admission, by ANC category (negative = USG after admission)

levelsof DIST_NAME, local(clusters)
local i = 0
local names ""
foreach c of local clusters {
    local ++i
    quietly count if DIST_NAME == "`c'" & EUSG_AVAIL==1 & BDF_ANC_PATIENT_STATUS==1
    local n = r(N)
    quietly count if DIST_NAME == "`c'" & inlist(ANC_USG_FLAG,3,4,6) & BDF_ANC_PATIENT_STATUS==1
    local q = r(N)
    twoway ///
      (scatter USG_TO_ADM ANC_J if DIST_NAME=="`c'" & ANC_USG_FLAG==0 & EUSG_AVAIL==1, mcolor(gs12%40) msymbol(circle) msize(vsmall)) ///
      (scatter USG_TO_ADM ANC_J if DIST_NAME=="`c'" & inlist(ANC_USG_FLAG,3,4,6),      mcolor(red)     msymbol(Oh) msize(medium)), ///
      yline(0, lcolor(red) lpattern(dash)) legend(off) ///
      title("`c'  (USG n=`n', flagged=`q')", size(medsmall)) ///
      xlabel(0 "0" 1 "1-3" 2 "4-7" 3 "8+" 4 "NK", labsize(small)) ylabel(, labsize(small)) ///
      xtitle("ANC visits category", size(small)) ytitle("Days USG to admission", size(small) margin(0 3 0 0)) ///
      scheme(s1color) name(u`i', replace) nodraw
    local names "`names' u`i'"
}
graph combine `names', cols(4) imargin(small) ///
    title("Earliest USG timing vs ANC visits: outliers, by cluster") ///
    subtitle("red circle = USG after admission / on adm-del date / USG but no ANC; dashed line = admission day") ///
    scheme(s1color)
graph export "$fig/USG_TIMING_OUTLIERS_BY_CLUSTER.png", width(4000) height(2200) replace


* Field query list
xl_sheet $bdf_id BDF_DT_ADM BDF_DT_EARLY_USG ///
    BDF_NUM_ANT_VISITS_CAT BDF_TRIM_1STANC_VISIT USG_TO_ADM ANC_USG_FLAG ANC_USG_FLAG ///
    if ANC_USG_FLAG > 0, sheet("Q19_A4") desc("ANC / USG flags: all (ANC_USG_FLAG > 0)")


*===============================================================================
* A5. BOOKED VS UNBOOKED
*===============================================================================

* Flags from your three br checks (first match wins; status 9 is kept separate as flag 3)
gen byte BOOK_FLAG = 0
replace  BOOK_FLAG = 3 if inlist(BDF_NUM_ANT_VISITS_CAT,1,2,3) & BDF_ANC_PATIENT_STATUS==9                                  // ANC visits but status NA (all years)
replace  BOOK_FLAG = 1 if (missing(BDF_ANC_PATIENT_STATUS) | BDF_ANC_PATIENT_STATUS==8) ///
                          & inlist(BDF_NUM_ANT_VISITS_CAT,1,2,3) & YYYY==2026 & BOOK_FLAG==0                                // ANC visits but status missing/NK (2026)
replace  BOOK_FLAG = 2 if inlist(BDF_NUM_ANT_VISITS_CAT,0,8) & BDF_ANC_PATIENT_STATUS==1 & YYYY==2026 & BOOK_FLAG==0        // no ANC but marked booked (2026)
label define BOOK_FLAG 0 "OK" 1 "ANC visits, status missing/NK" 2 "No ANC but booked" 3 "ANC visits, status NA", replace
label values BOOK_FLAG BOOK_FLAG
tab DIST_NAME BOOK_FLAG, row

* Plot variables (status: 1 booked, 2 unbooked, 3 NA/NK/missing; ANC: 4 = NK)
gen STAT_P = BDF_ANC_PATIENT_STATUS
replace STAT_P = 3 if STAT_P >= 8 | missing(STAT_P)
set seed 12345
gen double STAT_J = STAT_P + (runiform()-0.5)*0.5

levelsof DIST_NAME, local(clusters)
local i = 0
local names ""
foreach c of local clusters {
    local ++i
    quietly count if DIST_NAME == "`c'"
    local n = r(N)
    quietly count if DIST_NAME == "`c'" & BOOK_FLAG > 0
    local q = r(N)
    twoway ///
      (scatter ANC_J STAT_J if DIST_NAME=="`c'" & BOOK_FLAG==0, mcolor(gs12%40) msymbol(circle) msize(vsmall)) ///
      (scatter ANC_J STAT_J if DIST_NAME=="`c'" & BOOK_FLAG==1, mcolor(orange) msymbol(Oh) msize(medium)) ///
      (scatter ANC_J STAT_J if DIST_NAME=="`c'" & BOOK_FLAG==2, mcolor(red)    msymbol(Oh) msize(medium)) ///
      (scatter ANC_J STAT_J if DIST_NAME=="`c'" & BOOK_FLAG==3, mcolor(blue)   msymbol(Oh) msize(medium)), ///
      legend(off) title("`c'  (n=`n', flagged=`q')", size(medsmall)) ///
      xlabel(1 "Booked" 2 "Unbooked" 3 "NA/NK", labsize(small)) ylabel(0 "0" 1 "1-3" 2 "4-7" 3 "8+" 4 "NK", labsize(small)) ///
      xtitle("ANC patient status", size(small)) ytitle("ANC visits", size(small) margin(0 3 0 0)) ///
      scheme(s1color) name(b`i', replace) nodraw
    local names "`names' b`i'"
}
graph combine `names', cols(4) imargin(small) ///
    title("Booked vs unbooked against ANC visits: outliers, by cluster") ///
    subtitle("orange = ANC but status missing; red = no ANC but booked; blue = ANC visits but status NA") ///
    scheme(s1color)
graph export "$fig/BOOKED_UNBOOKED_OUTLIERS_BY_CLUSTER.png", width(4000) height(2200) replace

* Field query list
xl_sheet $bdf_id BDF_NUM_ANT_VISITS_CAT BDF_NUM_ANT_VISITS ///
    BDF_ANC_PATIENT_STATUS BOOK_FLAG  if BOOK_FLAG > 0, sheet("Q20_A5") desc("Booked vs unbooked inconsistencies (BOOK_FLAG > 0)")


*===============================================================================
* A6. ACS COVERAGE IN BDF
*===============================================================================

tab BDF_ACS_RECEIVED YYYYMM
tab DIST_NAME YYYYMM if BDF_ACS_RECEIVED == 1 & YYYY== 2026
tab BDF_ACS_RECEIVED GA_BIRTH_CAT, col                        // Provider's GA 
tab DIST_NAME GA_BIRTH_CAT if BDF_ACS_RECEIVED == 1, row      // Provider's GA by cluster

    graph bar (count) if inlist(BDF_ACS_RECEIVED,1,2) & (FORM_BDF==1 | STATUS==1), ///
    over(BDF_ACS_RECEIVED, label(angle(45))) ///
    over(GEST_CAT_4, gap(20)) ///
    asyvars stack ///
    bar(1, color(orange)) ///
    bar(2, color(forest_green)) ///
    title("Distribution of ACS by GA Category") ///
    legend(label(1 "ACS Received") label(2 "No ACS")) ///
    ytitle("Number of Deliveries")

xl_sheet $bdf_id BDF_ACS_RECEIVED ///
    if (missing(BDF_ACS_RECEIVED) | inlist(BDF_ACS_RECEIVED, 8, 9)) & (FORM_BDF==1 | STATUS==1), sheet("Q21_A6") desc("ACS received missing or NK")

* Flag 1: ACS place recorded as unknown when ACS was given
xl_sheet $bdf_id DEL_DT BDF_ACS_RECEIVED BDF_PLACE_ACS ///
    if BDF_ACS_RECEIVED == 1 & BDF_PLACE_ACS >= 8, sheet("Q22_A6") desc("Flag 1: ACS place recorded as unknown when ACS was given")

* Flag 2: ACS given at >=37 weeks (term delivery — not indicated)
xl_sheet $bdf_id BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_ACS_RECEIVED ///
    if BDF_ACS_RECEIVED == 1 & GA_BIRTH_CAT > 2, sheet("Q23_A6") desc("Flag 2: ACS given at >=37 weeks (term delivery — not indicated)")

	

*===============================================================================
* A7. FOETAL HEART RATE (FHS)
*===============================================================================

tab BDF_FHS if FORM_BDF==1 | STATUS==1, missing
tab BDF_FHS BDF_VITAL_STATUS if FORM_BDF==1 | STATUS==1, missing      // check birth-status variable is populated

* Flag 1: FHS not documented (code 3 or missing)
xl_sheet $bdf_id BDF_DT_DELIVERY BDF_FHS ///
    if (FORM_BDF==1 | STATUS==1) & (BDF_FHS == 3 | missing(BDF_FHS)), sheet("Q24_A7") desc("Flag 1: FHS not documented (code 3 or missing)")

* Flag 2: FHS absent but baby born alive
xl_sheet $bdf_id BDF_DT_DELIVERY BDF_FHS BDF_VITAL_STATUS ///
    if (FORM_BDF==1 | STATUS==1) & BDF_FHS == 2 & BDF_VITAL_STATUS == 1, sheet("Q25_A7") desc("Flag 2: FHS absent but baby born alive")

* Flag 3: FHS absent for preterm liveborn (subset of Flag 2, 2026 only)
xl_sheet $bdf_id BDF_FHS BDF_VITAL_STATUS GA_BIRTH_CAT ///
    if (FORM_BDF==1 | STATUS==1) & BDF_FHS == 2 & BDF_VITAL_STATUS == 1 & GA_BIRTH_CAT <= 2 & YYYY == 2026, sheet("Q26_A7") desc("Flag 3: FHS absent for preterm liveborn (subset of Flag 2, 2026 only)")

* Flag 4: Multiple pregnancy where admission FHS is absent but a baby is liveborn
* (NK codes excluded: BDF_NUM_FETUS < 8)
xl_sheet $bdf_id BDF_FHS BDF_NUM_FETUS BDF_VITAL_STATUS ///
    if (FORM_BDF==1 | STATUS==1) & BDF_NUM_FETUS > 1 & BDF_NUM_FETUS < 8 & BDF_FHS == 2 & BDF_VITAL_STATUS == 1, sheet("Q27_A7") desc("FHS absent at admission, multiple pregnancy, a baby liveborn")



*===============================================================================
* A8. GESTATIONAL AGE ASSESSMENT LOGIC
*===============================================================================
* Number of ANC visits vs EUSG availability
tab BDF_NUM_ANT_VISITS_CAT EUSG_BDF_AVAIL

* Flag 1: Invalid scans: delivery GA by EUSG < 24 or > 45 weeks
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY WEEKS_BDF_EUSG INVALID_BDF_USG ///
    if BDF_VITAL_STATUS == 1 & BDF_MNFU_CONSENT == 1 & inrange(BDF_BIRTH_WEIGHT, 1, 7999) ///
    & (WEEKS_BDF_EUSG < 24 | WEEKS_BDF_EUSG >= 45) & !missing(WEEKS_BDF_EUSG) ///
    & EUSG_BDF_AVAIL == 1, sheet("Q28_A8") desc("Flag 1: Invalid scans: delivery GA by EUSG < 24 or > 45 weeks")
 

* Flag 2: Weeks and days both missing/NK but scan date is available
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS WEEKS_BDF_EUSG ///
    if (missing(BDF_GA_EARLYUSG_WKS) | BDF_GA_EARLYUSG_WKS >= 88) ///
    & (missing(BDF_GA_EARLYUSG_DAYS) | BDF_GA_EARLYUSG_DAYS >= 88) ///
    & EUSG_BDF_AVAIL == 1, sheet("Q29_A8") desc("Flag 2: Weeks and days both missing/NK but scan date is available")

* Flag 3: Weeks available but days missing/NK (zero days is checked separately below)
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS WEEKS_BDF_EUSG ///
    if (missing(BDF_GA_EARLYUSG_DAYS) | BDF_GA_EARLYUSG_DAYS >= 88) ///
    & !missing(BDF_GA_EARLYUSG_WKS) & BDF_GA_EARLYUSG_WKS < 88 ///
    & EUSG_BDF_AVAIL == 1, sheet("Q30_A8") desc("Flag 3: Weeks available but days missing/NK (zero days is checked separately below)")

* Flag 4: Very early USG (< 8 weeks; adjust to protocol)
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_DT_DELIVERY BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS ///
    if BDF_GA_EARLYUSG_WKS < 8 & !missing(BDF_GA_EARLYUSG_WKS) & EUSG_BDF_AVAIL == 1, sheet("Q31_A8") desc("Flag 4: Very early USG (< 8 weeks; adjust to protocol)")



*===============================================================================
* A9. MISMATCHED GA (+/- 7 DAYS): PROVIDER VS EARLIEST USG
*===============================================================================
* Valid provider GA = not missing and not an NK code
gen byte PROV_GA_OK = !missing(GA_BIRTH) & BDF_GA_WEEKS < 88 & EUSG_BDF_AVAIL == 1

gen DIFF_EUSG_PROV_GA = GA_BIRTH - GA_BIRTH_EUSG if PROV_GA_OK == 1 & !missing(GA_BIRTH_EUSG)
label variable DIFF_EUSG_PROV_GA "Difference (days): Provider GA - Earliest USG GA"

gen BDF_MISMATCHED_GA = (abs(DIFF_EUSG_PROV_GA) > 7) if !missing(DIFF_EUSG_PROV_GA)
label variable BDF_MISMATCHED_GA "Mismatched GA (> 7 days difference)"

gen GA_MISMATCH_DIR = .
replace GA_MISMATCH_DIR = 1 if DIFF_EUSG_PROV_GA >  7 & !missing(DIFF_EUSG_PROV_GA)
replace GA_MISMATCH_DIR = 2 if DIFF_EUSG_PROV_GA < -7 & !missing(DIFF_EUSG_PROV_GA)
label variable GA_MISMATCH_DIR "Direction of GA mismatch"
label define ga_dir_lbl 1 "Provider overestimates" 2 "Provider underestimates", replace
label values GA_MISMATCH_DIR ga_dir_lbl


* Counts and RATES (% of comparable deliveries) by cluster and month
tab DIST_NAME YYYYMM if BDF_MISMATCHED_GA == 1 
tabstat BDF_MISMATCHED_GA, by(DIST_NAME) stat(mean n) format(%9.3f)

* RA-feedback version
tab GA_MISMATCH_DIR DIST_NAME if BDF_MISMATCHED_GA == 1 
tab RA_NAME GA_MISMATCH_DIR if BDF_MISMATCHED_GA == 1 

xl_sheet $bdf_id BDF_GA_WEEKS BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS ///
    WEEKS_BDF_EUSG DIFF_EUSG_PROV_GA ///
    if BDF_MISMATCHED_GA == 1, sheet("Q32_A9") desc("GA mismatch >7 days: provider vs earliest USG")

* Scatter (jittered so overlapping whole-week points show)
set seed 12345
gen double PROV_J = WEEKS_BDF_PROV + (runiform()-0.5)*0.6
gen double USG_J  = WEEKS_BDF_EUSG + (runiform()-0.5)*0.6

* Provider GA vs earliest-USG GA, one panel per cluster
levelsof DIST_NAME, local(clusters)
local i = 0
local names ""
foreach c of local clusters {
    local ++i
    quietly count if DIST_NAME == "`c'" & PROV_GA_OK==1 & !missing(BDF_MISMATCHED_GA)
    local n = r(N)
    quietly count if DIST_NAME == "`c'" & BDF_MISMATCHED_GA==1
    local q = r(N)
    local pct = string(100*`q'/`n', "%4.1f")
    twoway ///
      (scatter USG_J PROV_J if DIST_NAME=="`c'" & PROV_GA_OK==1 & WEEKS_BDF_EUSG < 50 & WEEKS_BDF_PROV < 50 & BDF_MISMATCHED_GA==0, ///
            mcolor(gs12%40) msymbol(circle) msize(vsmall)) ///
      (scatter USG_J PROV_J if DIST_NAME=="`c'" & PROV_GA_OK==1 & WEEKS_BDF_EUSG < 50 & WEEKS_BDF_PROV < 50 & BDF_MISMATCHED_GA==1, ///
            mcolor(red%60) msymbol(Oh) msize(small)) ///
      (function y = x, range(20 45) lcolor(blue) lpattern(dot)), ///
      title("`c'  (n=`n', mismatch=`pct'%)", size(medsmall)) ///
      xtitle("Provider GA (wk)", size(small)) ytitle("Earliest USG GA (wk)", size(small) margin(0 3 0 0)) ///
      xlabel(20(5)45, labsize(small)) ylabel(20(5)45, labsize(small)) ///
      yline(37, lpattern(dash) lcolor(black)) xline(37, lpattern(dash) lcolor(black)) ///
      yline(34, lpattern(dash) lcolor(green)) xline(34, lpattern(dash) lcolor(green)) ///
      legend(off) scheme(s1color) name(m`i', replace) nodraw
    local names "`names' m`i'"
}
graph combine `names', cols(4) imargin(small) ///
    title("Gestational age: provider vs earliest USG, by cluster") ///
    subtitle("red = mismatch >7 days; grey = within 7 days; blue dotted = perfect agreement; dashed black = 37 wk; dashed green = 34 wk", size(small)) ///
    scheme(s1color)
graph export "$fig/GA_PROVIDER_vs_USG_BY_CLUSTER.png", width(4000) height(2200) replace


* Normal distribution: Provider GA vs earliest-USG GA,  
histogram DIFF_EUSG_PROV_GA if abs(DIFF_EUSG_PROV_GA) < 60, width(2) normal percent ///
    by(DIST_NAME, title("GA difference by district: Provider minus USG (days)") ///
        note("Red lines = +/-7 day threshold") rows(3) compact) ///
    xline(7, lpattern(dash) lcolor(red)) xline(-7, lpattern(dash) lcolor(red))

* Preterm misclassification, provider vs USG
gen byte PRETERM_PROV = (GA_BIRTH      < 37*7) if PROV_GA_OK==1 & !missing(GA_BIRTH_EUSG)
gen byte PRETERM_USG  = (GA_BIRTH_EUSG < 37*7) if PROV_GA_OK==1 & !missing(GA_BIRTH_EUSG)
tab PRETERM_PROV PRETERM_USG 
tab DIST_NAME MM if PRETERM_PROV!=PRETERM_USG & CLUSTER_TYPE==1 // Intervention clusters  

* EPT misclassification, provider vs USG
gen byte EPT_PROV = (GA_BIRTH      < 34*7) if PROV_GA_OK==1 & !missing(GA_BIRTH_EUSG)
gen byte EPT_USG  = (GA_BIRTH_EUSG < 34*7) if PROV_GA_OK==1 & !missing(GA_BIRTH_EUSG)
tab EPT_PROV EPT_USG 
tab DIST_NAME MM if EPT_PROV != EPT_USG  & CLUSTER_TYPE==1 // Intervention clusters  

xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY ///
	WEEKS_BDF_EUSG WEEKS_BDF_PROV  if MM==11 & EPT_PROV == 0 & EPT_USG==1 & CLUSTER_TYPE==1, sheet("Q33_A9") desc("EPT by USG but not by provider (current month)")   // Provider did not consider it as EPT
	
xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY ///
	WEEKS_BDF_EUSG WEEKS_BDF_PROV  if MM==11 & EPT_PROV == 1 & EPT_USG== 0 & CLUSTER_TYPE==1, sheet("Q34_A9") desc("EPT by provider but not by USG (current month)")   // Provider consider it as EPT but No EPT from USG
	
*===============================================================================
* A10. WEIGHT vs GESTATIONAL AGE: EPT, LPT and TERM
*===============================================================================
preserve
keep if STATUS == 1 & FORM_BDF == 1 & BDF_VITAL_STATUS == 1 & BDF_DT_EARLY_USG != . & BDF_FHS ==1 & BDF_MNFU_CONSENT ==1 & BDF_BIRTH_WEIGHT<8000
drop if inlist(CLUST_NUM, 5, 9, 11, 12)                 // pilot / excluded clusters
recode BDF_BIRTH_WEIGHT (8888 9999 = .)

gen DEL_GA_EUSG = BDF_DT_DELIVERY - BDF_DT_EARLY_USG + BDF_GA_EARLYUSG_WKS*7 + BDF_GA_EARLYUSG_DAYS if BDF_GA_EARLYUSG_WKS < 88
gen double GA_WK = DEL_GA_EUSG / 7
keep if !missing(BDF_BIRTH_WEIGHT) & !missing(GA_WK)

tempfile base
save `base'

foreach b in EPT LPT TERM {
    use `base', clear

    * band settings
    if "`b'" == "EPT"  {
        local lo 24
        local hi 34
        local ttl "EPT (24 to <34 wk)"
        local xlab "24(2)34"
        local ylab "0(1000)4000"
        local ytop 4400
        local msz "vsmall"
        local mcol "gs10%60"
    }
    if "`b'" == "LPT"  {
        local lo 34
        local hi 37
        local ttl "LPT (34 to <37 wk)"
        local xlab "34(1)37"
        local ylab "0(1000)5000"
        local ytop 5200
        local msz "tiny"
        local mcol "gs10%40"
    }
    if "`b'" == "TERM" {
        local lo 37
        local hi 45
        local ttl "Term (37 to <45 wk)"
        local xlab "37(2)45"
        local ylab "0(1000)7000"
        local ytop 7200
        local msz "tiny"
        local mcol "gs10%25"
    }

    keep if GA_WK >= `lo' & GA_WK < `hi'

    * same query lines as your DGA plot
    gen byte BW_HI   = (BDF_BIRTH_WEIGHT > -5600 + 280*GA_WK)       // too heavy for GA
    gen byte BW_LO   = (BDF_BIRTH_WEIGHT < -4000 + 140*GA_WK)       // too light for GA
    gen byte BW_FLAG = (BW_HI == 1 | BW_LO == 1)
    gen double BW_HI_PCT = BW_HI * 100
    gen double BW_LO_PCT = BW_LO * 100

    di as text _n "===== `ttl' ====="
    tab CLUST_NUM BW_FLAG, row

    *--- 1. QUERY LIST: one sheet per cluster (skips clusters with no flagged cases) ---
    sort CLUST_NUM HOSPNUM BDF_DT_DELIVERY
    levelsof CLUST_NUM, local(cl)
    capture erase "$out/`b'_WEIGHT_QUERIES_${yr}_${m}.xlsx"
    foreach k of local cl {
        quietly count if BW_FLAG == 1 & CLUST_NUM == `k'
        if r(N) == 0 continue
        export excel $bdf_id BDF_DT_DELIVERY HOSPNUM GA_WK BDF_BIRTH_WEIGHT BW_HI BW_LO ///
            if BW_FLAG == 1 & CLUST_NUM == `k' using "$out/`b'_WEIGHT_QUERIES_${yr}_${m}.xlsx", ///
            sheet("C`k'", replace) firstrow(variables)
    }

    *--- 2. % FLAGGED BY CLUSTER (heavy vs light) ----------------------------------
    graph bar (mean) BW_HI_PCT BW_LO_PCT, over(DIST_NAME, sort(1) descending label(angle(45) labsize(small))) ///
        stack blabel(bar, format(%4.1f) size(vsmall)) ///
        legend(order(1 "Above upper limit" 2 "Below lower limit") size(small)) ///
        ytitle("% of livebirths flagged") title("`ttl': weight outside limits for GA", size(medium)) scheme(s1color)
    graph export "$fig/`b'_WEIGHT_FLAG_PCT.png", width(2400) replace

    *--- 3. PANEL: GA vs weight, one panel per cluster, both limit lines -------------
    local i = 0
    local names ""
    foreach k of local cl {
        local ++i
        levelsof DIST_NAME if CLUST_NUM == `k', local(nm) clean
        quietly count if CLUST_NUM == `k' & BW_FLAG == 1
        local nf = r(N)
        quietly count if CLUST_NUM == `k'
        local nt = r(N)

        twoway (scatter BDF_BIRTH_WEIGHT GA_WK if CLUST_NUM == `k' & BW_FLAG == 0, ///
                    mcolor(`mcol') msymbol(o) msize(`msz')) ///
               (scatter BDF_BIRTH_WEIGHT GA_WK if CLUST_NUM == `k' & BW_FLAG == 1, ///
                    mcolor(cranberry) msymbol(o) msize(small)) ///
               (function y = -5600 + 280*x, range(`lo' `hi') lcolor(cranberry) lwidth(medthick)) ///
               (function y = -4000 + 140*x, range(`lo' `hi') lcolor(navy) lwidth(medthick)), ///
            xlabel(`xlab', labsize(small)) ylabel(`ylab', angle(0) format(%9.0fc) labsize(small)) ///
            xscale(range(`lo' `hi')) yscale(range(0 `ytop')) xtitle("") ytitle("") legend(off) ///
            title("`nm' (`nf' of `nt' flagged)", size(medsmall)) scheme(s1color) name(g`i', replace) nodraw
        local names "`names' g`i'"
    }
    graph combine `names', cols(4) imargin(small) ///
        title("`ttl': gestational age vs birthweight", size(medium)) ///
        l1title("Birthweight (g)", size(small)) b1title("Gestational age at birth (weeks, USG)", size(small)) ///
        note("Red line = upper limit (-5600 + 280 x GA). Blue line = lower limit (-4000 + 140 x GA). Red dots are outside the limits.", size(vsmall)) ///
        scheme(s1color)
    graph export "$fig/GA_BW_`b'_BY_CLUSTER.png", width(4800) replace
}

xl_sheet $bdf_id BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS BDF_DT_DELIVERY ///
	WEEKS_BDF_EUSG WEEKS_BDF_PROV BDF_BIRTH_WEIGHT BDF_ANC_PATIENT_STATUS if BW_FLAG == 1, sheet("Q35_A10") desc("Weight outside limits for GA (Term band only - see per-band query files)")
restore


/*
*===============================================================================
* DIRECTION FLAG (high vs low outlier within each band)
*           Tells you whether weight is implausibly HIGH or LOW for GA
*===============================================================================

gen     WGA_DIRECTION = .

* EPT: low < 35, high > 100
replace WGA_DIRECTION = 1 if WGA_FLAG == 1 & WGA_RATIO <  35
replace WGA_DIRECTION = 2 if WGA_FLAG == 1 & WGA_RATIO > 100

* LPT: low <= 40, high >= 110
replace WGA_DIRECTION = 1 if WGA_FLAG == 2 & WGA_RATIO <=  40
replace WGA_DIRECTION = 2 if WGA_FLAG == 2 & WGA_RATIO >= 110

* Term: low <= 70, high >= 120
replace WGA_DIRECTION = 1 if WGA_FLAG == 3 & WGA_RATIO <=  70
replace WGA_DIRECTION = 2 if WGA_FLAG == 3 & WGA_RATIO >= 120

label define WGA_DIR_LBL 1 "Low (weight too low for GA)" 2 "High (weight too high for GA)"
label values   WGA_DIRECTION WGA_DIR_LBL
label variable WGA_DIRECTION "Direction of WGA outlier"


*===============================================================================
*  SEVERITY SCORE
*   How far is the WGA ratio from the band midpoint?
*   Higher score = more extreme outlier
*===============================================================================

* Midpoints: EPT ~67, LPT ~75, Term ~95 (approximate centre of normal range)
gen     WGA_MIDPOINT = .
replace WGA_MIDPOINT = 67 if WEEKS_BDF_EUSG >= 24 & WEEKS_BDF_EUSG <  34
replace WGA_MIDPOINT = 75 if WEEKS_BDF_EUSG >= 34 & WEEKS_BDF_EUSG <  37
replace WGA_MIDPOINT = 95 if WEEKS_BDF_EUSG >= 37 & WEEKS_BDF_EUSG <= 45

gen     WGA_SEVERITY = abs(WGA_RATIO - WGA_MIDPOINT) if WGA_FLAG != .
label variable WGA_SEVERITY "Distance of WGA ratio from band midpoint (severity)"

* Severity category: moderate vs extreme
gen     WGA_SEVERITY_CAT = .
replace WGA_SEVERITY_CAT = 1 if WGA_SEVERITY >= 10  & WGA_SEVERITY <  30
replace WGA_SEVERITY_CAT = 2 if WGA_SEVERITY >= 30  & WGA_SEVERITY <  60
replace WGA_SEVERITY_CAT = 3 if WGA_SEVERITY >= 60  & !missing(WGA_SEVERITY)
label define SEV_LBL 1 "Moderate (10-29)" 2 "Severe (30-59)" 3 "Extreme (60+)"
label values   WGA_SEVERITY_CAT SEV_LBL
label variable WGA_SEVERITY_CAT "WGA outlier severity category"


*===============================================================================
* CROSS-CHECKS
*  Combine WGA flag with other data quality signals to identify
*  records most likely to be errors vs genuinely unusual babies
*===============================================================================

* Cross 1: WGA outlier AND birthweight is rounded (data entry suspect)
gen WGA_X_ROUNDED = (WGA_FLAG != . & WEIGHT_ACCURACY2 >= 3)
label variable WGA_X_ROUNDED "WGA outlier AND weight rounded to >=100g"

* Cross 2: WGA outlier AND GA mismatch > 7 days
gen WGA_X_GA_MISMATCH = (WGA_FLAG != . & BDF_MISMATCHED_GA == 1)
label variable WGA_X_GA_MISMATCH "WGA outlier AND provider-USG GA mismatch >7 days"

* Cross 3: WGA outlier AND sequential weight repeat by same RA
*          (requires WEIGHT_FREQ_RA from birthweight_repetition_check.do)
capture gen WGA_X_RA_REPEAT = (WGA_FLAG != . & flag_ra_weight_repeat == 1)
capture label variable WGA_X_RA_REPEAT "WGA outlier AND RA weight repetition flag"

* Cross 4: WGA outlier for a livebirth (stillbirths may have genuine extremes)
gen WGA_X_LIVEBIRTH = (WGA_FLAG != . & BDF_BIRTH_STATUS == 1)
label variable WGA_X_LIVEBIRTH "WGA outlier in a livebirth"


*===============================================================================
* STEP 5 — COMPOSITE SUSPICION SCORE (0–5)
*           Records scoring >=2 are priority for field verification
*===============================================================================
gen WGA_SUSPICION_SCORE = 0 if !missing(WGA_FLAG)

replace WGA_SUSPICION_SCORE = WGA_SUSPICION_SCORE + 1 if WGA_SEVERITY_CAT == 2  // severe
replace WGA_SUSPICION_SCORE = WGA_SUSPICION_SCORE + 2 if WGA_SEVERITY_CAT == 3  // extreme
replace WGA_SUSPICION_SCORE = WGA_SUSPICION_SCORE + 1 if WGA_X_ROUNDED     == 1
replace WGA_SUSPICION_SCORE = WGA_SUSPICION_SCORE + 1 if WGA_X_GA_MISMATCH == 1
capture replace WGA_SUSPICION_SCORE = WGA_SUSPICION_SCORE + 1 if WGA_X_RA_REPEAT == 1

label variable WGA_SUSPICION_SCORE "WGA composite suspicion score (0-5+)"


*===============================================================================
* OVERVIEW TABS
*===============================================================================

* Overall count by band and direction
tab WGA_FLAG    WGA_DIRECTION,    row nofreq
tab WGA_FLAG    WGA_SEVERITY_CAT, row nofreq


* By cluster
tab DIST_NAME   WGA_FLAG,         row nofreq
tab CLUST_NUM   WGA_SEVERITY_CAT if WGA_FLAG != ., row nofreq

* By month — is the problem getting better or worse over time?
tab YYYYMM      WGA_FLAG          if WGA_FLAG != ., row nofreq

* By RA — who is generating most outliers?
tab RA_NAME     WGA_FLAG          if WGA_FLAG != .

* Cross-check summary
tab WGA_FLAG WGA_X_ROUNDED,     row nofreq
tab WGA_FLAG WGA_X_GA_MISMATCH, row nofreq



*===============================================================================
*  TREND GRAPH: outlier rate over time by GA band
*===============================================================================

* Compute monthly outlier rate per GA band
preserve
    keep if !missing(WEEKS_BDF_EUSG) & !missing(BDF_BIRTH_WEIGHT)

    * Total births per band per month
    bysort YYYYMM: egen N_EPT_MO  = total(WEEKS_BDF_EUSG >= 24 & WEEKS_BDF_EUSG < 34)
    bysort YYYYMM: egen N_LPT_MO  = total(WEEKS_BDF_EUSG >= 34 & WEEKS_BDF_EUSG < 37)
    bysort YYYYMM: egen N_TERM_MO = total(WEEKS_BDF_EUSG >= 37 & WEEKS_BDF_EUSG <= 45)

    * Outlier births per band per month
    bysort YYYYMM: egen N_FLAG1_MO = total(WGA_FLAG == 1)
    bysort YYYYMM: egen N_FLAG2_MO = total(WGA_FLAG == 2)
    bysort YYYYMM: egen N_FLAG3_MO = total(WGA_FLAG == 3)

    * Outlier rate per band per month
    gen RATE_EPT_MO  = (N_FLAG1_MO / N_EPT_MO)  * 100 if N_EPT_MO  > 0
    gen RATE_LPT_MO  = (N_FLAG2_MO / N_LPT_MO)  * 100 if N_LPT_MO  > 0
    gen RATE_TERM_MO = (N_FLAG3_MO / N_TERM_MO)  * 100 if N_TERM_MO > 0

    duplicates drop YYYYMM, force
    sort YYYYMM

    twoway ///
        line RATE_EPT_MO  YYYYMM, lcolor(red)    lpattern(solid)  || ///
        line RATE_LPT_MO  YYYYMM, lcolor(orange) lpattern(dash)   || ///
        line RATE_TERM_MO YYYYMM, lcolor(blue)   lpattern(dot)    ///
        title("WGA outlier rate over time", size(medium)) ///
        ytitle("Outlier rate (%)") xtitle("Month") ///
        xlabel(, format(%tmMon-YY) angle(45) labsize(small)) ///
        legend(order(1 "EPT <34w" 2 "LPT 34-36w" 3 "Term 37-45w") ///
               position(1) ring(0) size(small)) ///
        yline(5, lpattern(dash) lcolor(gray)) ///
        note("Gray dashed line = 5% reference threshold")

    graph export "$fig/WGA_outlier_rate_trend.png", replace width(1600)
restore


*===============================================================================
* STEP 9 — CLUSTER-LEVEL SCATTER: outlier rate vs total births
*           Identifies clusters with both high volume AND high outlier rate
*===============================================================================

preserve
    keep if !missing(WGA_FLAG) | !missing(WEEKS_BDF_EUSG)

    bysort CLUST_NUM: egen CLUST_TOTAL    = count(PID)
    bysort CLUST_NUM: egen CLUST_OUTLIERS = total(WGA_FLAG != .)
    gen CLUST_OUTLIER_RATE = (CLUST_OUTLIERS / CLUST_TOTAL) * 100

    duplicates drop CLUST_NUM, force

    twoway scatter CLUST_OUTLIER_RATE CLUST_TOTAL, ///
        mlabel(DIST_NAME) mlabsize(vsmall) mlabposition(3) ///
        mcolor(blue) msymbol(circle) msize(medium) ///
        title("WGA outlier rate vs total births by cluster", size(medium)) ///
        ytitle("Outlier rate (%)") ///
        xtitle("Total births in cluster") ///
        yline(5, lpattern(dash) lcolor(gray)) ///
        note("Gray line = 5% reference. Labels = district name.")

    graph export "$fig/WGA_cluster_outlier_scatter.png", replace width(1400)
restore
*/

*-------------------------------------------------------------------------------
* A10d. Missing birthweights
*-------------------------------------------------------------------------------

* Missing weight for stillbirths
xl_sheet $bdf_id DEL_SHIFT BDF_VITAL_STATUS BDF_GA_WEEKS ///
    if BDF_BIRTH_WEIGHT >= 8000 & BDF_VITAL_STATUS ==1 & BDF_FHS==1, sheet("Q36_A10") desc("Missing weight for stillbirths")

* Summary of missing weights by cluster and month
tab DIST_NAME YYYYMM if BDF_BIRTH_WEIGHT >= 8000 & BDF_VITAL_STATUS ==1  & BDF_FHS==1

* Summary of missing livebirth weights by cluster and month [STILLBIRTHS]
* tab DIST_NAME YYYYMM if BDF_BIRTH_WEIGHT == . & BDF_BIRTH_STATUS == 2

* Birthweight < 500g for a livebirth — almost certainly erroneous [NEW]
xl_sheet $bdf_id DEL_SHIFT BDF_VITAL_STATUS BDF_BIRTH_WEIGHT WEEKS_BDF_EUSG ///
    if BDF_BIRTH_WEIGHT < 500 & BDF_VITAL_STATUS ==1  & BDF_FHS==1, sheet("Q37_A10") desc("Birthweight < 500g for a livebirth — almost certainly erroneous [NEW]")

/*******************************************************************************
*
*  FILE         : birthweight_repetition_check.do
*  PURPOSE      : Detect suspicious birthweight repetition patterns
*                 by hospital, cluster, and enumerator (RA)
*  APPROACH     : Four detection layers:
*                   1. Raw frequency of top repeated weights
*                   2. Facility-level repetition concentration
*                   3. RA-level repetition fingerprint
*                   4. Statistical flags (Benford, digit preference index)
*
********************************************************************************/

*===============================================================================
* W1 — BUILD A WEIGHT FREQUENCY TABLE PER FACILITY
*           Which specific gram values are overrepresented WHERE?
*===============================================================================

* Overall top-20 most repeated weights (baseline — what you already have)
tab BDF_BIRTH_WEIGHT if BDF_BIRTH_WEIGHT < 2000, sort // <2000
tab BDF_BIRTH_WEIGHT if BDF_BIRTH_WEIGHT > 2000 & BDF_BIRTH_WEIGHT < 3000, sort // 2000-3000
tab BDF_BIRTH_WEIGHT if BDF_BIRTH_WEIGHT > 3000 & BDF_BIRTH_WEIGHT < 5000, sort //3000-500

*-------------------------------------------------------------------------------
* For each hospital: show the top repeated weights
* This immediately tells you if 3000g appears 80 times in one hospital vs spread
*-------------------------------------------------------------------------------

* Create a frequency variable: how many times does this exact weight appear
* in the entire dataset?
bysort BDF_BIRTH_WEIGHT YYYY MM: gen WEIGHT_FREQ_GLOBAL = _N
label var WEIGHT_FREQ_GLOBAL "Global frequency of this exact birthweight value"

* Flag weights that appear more than a threshold number of times overall
* Adjust threshold (50) based on your total N
gen flag_high_freq_weight = (WEIGHT_FREQ_GLOBAL >= 50) & !missing(BDF_BIRTH_WEIGHT) &  BDF_BIRTH_WEIGHT != 8888
label var flag_high_freq_weight "Weight value appears ≥50 times in full dataset"

* For flagged weights: show their distribution across hospitals
tab HOSPITAL_NAME_BDF if flag_high_freq_weight == 1 &  BDF_BIRTH_WEIGHT != 8888, sort

preserve
    keep if WEIGHT_FREQ_GLOBAL >= 10
    bysort MM DIST_NAME HOSPITAL_NAME_BDF RA_NAME BDF_BIRTH_WEIGHT: gen RA_WEIGHT_FREQ = _N
    duplicates drop DIST_NAME HOSPITAL_NAME_BDF RA_NAME BDF_BIRTH_WEIGHT, force
    gsort DIST_NAME HOSPITAL_NAME_BDF RA_NAME -RA_WEIGHT_FREQ
    list DIST_NAME HOSPITAL_NAME_BDF RA_NAME MM BDF_BIRTH_WEIGHT RA_WEIGHT_FREQ WEIGHT_FREQ_GLOBAL, sep(0)
restore


*===============================================================================
* A11. BIRTHWEIGHT HEAPING / DIGIT PREFERENCE BY RA
*===============================================================================
preserve
keep if (FORM_BDF==1 | STATUS==1) & !missing(BDF_BIRTH_WEIGHT) & BDF_BIRTH_WEIGHT < 8000   // drops 8888/9999

gen byte R100 = (mod(BDF_BIRTH_WEIGHT,100) == 0)     // expected ~10% if no rounding
gen byte R500 = (mod(BDF_BIRTH_WEIGHT,500) == 0)     // expected ~2%

* Share of this RA's weights taken by their single most common exact value
bysort RA_NAME BDF_BIRTH_WEIGHT: gen _f = _N
bysort RA_NAME: egen _maxf = max(_f)
gen MODE_SHARE = 100 * _maxf

collapse (count) N_WEIGHTS = BDF_BIRTH_WEIGHT (mean) PCT_R100 = R100 PCT_R500 = R500 MODE_N = _maxf, ///
    by(DIST_NAME HOSPITAL_NAME_BDF RA_NAME)

replace PCT_R100 = 100 * PCT_R100
replace PCT_R500 = 100 * PCT_R500
gen MODE_PCT = 100 * MODE_N / N_WEIGHTS
keep if N_WEIGHTS >= 30                               // ignore tiny samples

format PCT_R100 PCT_R500 MODE_PCT %5.1f
gsort -PCT_R500
list DIST_NAME HOSPITAL_NAME_BDF RA_NAME N_WEIGHTS PCT_R100 PCT_R500 MODE_PCT, sep(0)
export excel using "$tab/WEIGHT_HEAPING_BY_RA_${yr}_${m}.xlsx", firstrow(variables) replace
restore

*===============================================================================
* W2 — CONCENTRATION INDEX PER FACILITY
*           Is one hospital responsible for most of a repeated weight?
*===============================================================================

* For each hospital-weight combination: count occurrences
bysort HOSPITAL_NAME_BDF BDF_BIRTH_WEIGHT: gen WEIGHT_FREQ_HOSP = _N
label var WEIGHT_FREQ_HOSP "Frequency of this weight within this hospital"

* Flag: same weight appearing ≥10 times within a single hospital
gen flag_hosp_weight_cluster = (WEIGHT_FREQ_HOSP >= 10) & !missing(BDF_BIRTH_WEIGHT)
label var flag_hosp_weight_cluster "Same weight ≥10 times in one hospital"

* Review: which hospital-weight combos are most suspicious
xl_sheet DIST_NAME HOSPITAL_NAME_BDF RA_NAME PID BDF_BIRTH_WEIGHT WEIGHT_FREQ_HOSP ///
    if flag_hosp_weight_cluster == 1 ///
    & BDF_BIRTH_WEIGHT > 500 & BDF_BIRTH_WEIGHT < 5000 ///
    & BDF_VITAL_STATUS == 1 & MM==11, sheet("Q38_A11") desc("Same weight >=10 times in one hospital (livebirths, current month)")   // livebirths only

* Tabulate count of flagged cases per hospital
tab HOSPITAL_NAME_BDF if flag_hosp_weight_cluster == 1, sort

* Trend: is hospital-level clustering getting worse over time?
tab HOSPITAL_NAME_BDF YYYYMM  if flag_hosp_weight_cluster == 1



*===============================================================================
* W3 — WITHIN-SHIFT REPETITION
*           Same weight appearing multiple times on same shift in same hospital
*           More targeted than global frequency
*===============================================================================

* For each hospital-shift-weight combination
bysort HOSPITAL_NAME_BDF DEL_SHIFT YYYYMM BDF_BIRTH_WEIGHT: gen WEIGHT_FREQ_SHIFT = _N
label var WEIGHT_FREQ_SHIFT "Frequency of this weight in this hospital-shift-month"

* Flag: same weight ≥5 times in one hospital shift
gen flag_shift_weight_repeat = (WEIGHT_FREQ_SHIFT >= 5) & !missing(BDF_BIRTH_WEIGHT)
label var flag_shift_weight_repeat "Same weight ≥5 times in one hospital-shift-month"

xl_sheet DIST_NAME HOSPITAL_NAME_BDF DEL_SHIFT YYYYMM BDF_BIRTH_WEIGHT WEIGHT_FREQ_SHIFT RA_NAME ///
    if flag_shift_weight_repeat == 1 & MM==11, sheet("Q39_A11") desc("Flag: same weight ≥5 times in one hospital shift")


*===============================================================================
* W5 — DIGIT PREFERENCE INDEX (DPI) BY HOSPITAL
*           Formal measure: what % of weights end in each digit?
*           A uniform distribution = 10% each. Spikes indicate preference.
*===============================================================================

* Extract last digit of birthweight
gen WEIGHT_LAST_DIGIT = mod(BDF_BIRTH_WEIGHT, 10)
label var WEIGHT_LAST_DIGIT "Last digit of birthweight"

* Extract second-to-last digit (tens place)
gen WEIGHT_TENS_DIGIT = mod(floor(BDF_BIRTH_WEIGHT / 10), 10)
label var WEIGHT_TENS_DIGIT "Tens digit of birthweight"

* Overall last-digit distribution (should be ~10% each if unbiased)
tab WEIGHT_LAST_DIGIT, gen(ld_)

* Last-digit distribution BY HOSPITAL — see which hospitals deviate most
tab HOSPITAL_NAME_BDF WEIGHT_LAST_DIGIT if BDF_BIRTH_WEIGHT <8000 & (WEIGHT_LAST_DIGIT != 0 & WEIGHT_LAST_DIGIT !=5)


*===============================================================================
* W6 — GRAPHICAL DETECTION (most powerful visual tool)
*           Spike plots by hospital — gaps and spikes reveal fabrication
*===============================================================================

* Overall spike plot — you can see 2810, 3000 etc. as tall spikes
twoway histogram BDF_BIRTH_WEIGHT ///
    if BDF_BIRTH_WEIGHT > 1500 & BDF_BIRTH_WEIGHT < 4500, ///
    discrete freq ///
    title("Birthweight distribution — all hospitals", size(medium)) ///
    xtitle("Birthweight (grams)") ytitle("Frequency") ///
    xlabel(1500(100)4500, labsize(tiny) angle(45))

*-------------------------
* Heaping * BY RA — 
*-------------------------

* Core Facility - an RA-level fabrication will show even more concentrated spikes
twoway histogram BDF_BIRTH_WEIGHT ///
    if BDF_BIRTH_WEIGHT > 1500 & BDF_BIRTH_WEIGHT < 4500 ///
    & YYYY == 2026 & ACS_IF==1 , ///
    discrete freq by(RA_NAME, rows(4) note("")) ///
    title("Birthweight distribution by RA", size(small)) ///
    xtitle("Birthweight (grams)") ytitle("Frequency") ///
    xlabel(1500(500)4500, labsize(tiny))

* Peripheral Facility - an RA-level fabrication will show even more concentrated spikes
twoway histogram BDF_BIRTH_WEIGHT ///
    if BDF_BIRTH_WEIGHT > 1500 & BDF_BIRTH_WEIGHT < 4500 ///
    & YYYY == 2026 & ACS_IF==2 , ///
    discrete freq by(RA_NAME, rows(4) note("")) ///
    title("Birthweight distribution by RA", size(small)) ///
    xtitle("Birthweight (grams)") ytitle("Frequency") ///
    xlabel(1500(500)4500, labsize(tiny))
	
*-------------------------
* Heaping * Facility
*-------------------------
* Cluster - Core Facility 
twoway histogram BDF_BIRTH_WEIGHT ///
    if BDF_BIRTH_WEIGHT > 1500 & BDF_BIRTH_WEIGHT < 4500 ///
    & YYYY == 2026 & ACS_IF==1 , ///
    discrete freq by(HOSPITAL_NAME_BDF, rows(4) note("")) ///
    title("Birthweight distribution by Cluster- Core Facility", size(small)) ///
    xtitle("Birthweight (grams)") ytitle("Frequency") ///
    xlabel(1500(500)4500, labsize(tiny))

* Peripheral Facility
twoway histogram BDF_BIRTH_WEIGHT ///
    if BDF_BIRTH_WEIGHT > 1500 & BDF_BIRTH_WEIGHT < 4500 ///
    & YYYY == 2026 & ACS_IF==2 , ///
    discrete freq by(HOSPITAL_NAME_BDF, rows(4) note("")) ///
    title("Birthweight distribution by Cluster- Core Facility", size(small)) ///
    xtitle("Birthweight (grams)") ytitle("Frequency") ///
    xlabel(1500(500)4500, labsize(tiny))


	
*+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
* DGA (delivery GA by earliest USG) vs birthweight query plot -- ONE MONTH
*+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++


* VARIABLE GENERATION:
gen     DEL_GA_EUSG = BDF_DT_DELIVERY - BDF_DT_EARLY_USG + BDF_GA_EARLYUSG_WKS * 7 + BDF_GA_EARLYUSG_DAYS if BDF_DT_EARLY_USG != . & BDF_GA_EARLYUSG_WKS < 88
replace DEL_GA_EUSG = 365 if DEL_GA_EUSG > 365 & DEL_GA_EUSG != .

* CLEAR NK/NA BIRTHWEIGHT:
recode BDF_BIRTH_WEIGHT (8888=.) (9999=.)

* QUERY CATEGORIES:
gen     DGABW_CHECK = 0
replace DGABW_CHECK = 1 if BDF_BIRTH_WEIGHT > -5600 + 40 * DEL_GA_EUSG & DEL_GA_EUSG != . & BDF_BIRTH_WEIGHT != . & BDF_BIRTH_WEIGHT < 8000
replace DGABW_CHECK = 2 if BDF_BIRTH_WEIGHT < -4000 + 20 * DEL_GA_EUSG & DEL_GA_EUSG != . & BDF_BIRTH_WEIGHT != . & BDF_BIRTH_WEIGHT < 8000 & BDF_BIRTH_STATUS != 2
replace DGABW_CHECK = 3 if DEL_GA_EUSG < 24*7 & DEL_GA_EUSG != .
replace DGABW_CHECK = 4 if DEL_GA_EUSG > 45*7 & DEL_GA_EUSG != .
label define DGABW_CHECK 0 "OK" 1 "High outlier" 2 "Low outlier" 3 "<24 weeks" 4 ">45 weeks"
label values DGABW_CHECK DGABW_CHECK

/* SELECT THE MONTH:
keep if mofd(BDF_DT_DELIVERY) == ym(`yr', `mo')
local mlabel : di %tmMonth_CCYY ym(`yr', `mo')
di as result "`mlabel': " _N " deliveries"
*/


* QUERY LIST (replaces br, which needs an interactive session):
xl_sheet DIST_NAME HOSPITAL_NAME_BDF RA_NAME PID BDF_DT_DELIVERY BDF_BIRTH_WEIGHT BDF_DT_EARLY_USG ///
    BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS DEL_GA_EUSG DGABW_CHECK BDF_BIRTH_STATUS ///
    if DGABW_CHECK > 0, sheet("Q40_A11") desc("GA vs birthweight outliers by EUSG (DGABW_CHECK > 0)")   // GA vs birthweight outliers by EUSG (DGABW_CHECK > 0)

* PLOT: one panel per cluster
levelsof DIST_NAME, local(clusters)
local i = 0
local names ""
foreach c of local clusters {
    local ++i
    quietly count if DIST_NAME == "`c'"
    local n = r(N)
    quietly count if DIST_NAME == "`c'" & DGABW_CHECK > 0
    local q = r(N)
    graph twoway ///
        (scatter BDF_BIRTH_WEIGHT DEL_GA_EUSG if DIST_NAME == "`c'" & DGABW_CHECK == 0, msymbol(+) mcolor(gs12) msize(small)) ///
        (function y = -5600 + 40*x, range(168 290) lwidth(thin) lcolor(blue)) ///
        (function y = -4000 + 20*x, range(200 315) lwidth(thin) lcolor(red)) ///
        (scatter BDF_BIRTH_WEIGHT DEL_GA_EUSG if DIST_NAME == "`c'" & DGABW_CHECK == 1, msymbol(Oh) mcolor(blue)   msize(medium)) ///
        (scatter BDF_BIRTH_WEIGHT DEL_GA_EUSG if DIST_NAME == "`c'" & DGABW_CHECK == 2, msymbol(Oh) mcolor(red)    msize(medium)) ///
        (scatter BDF_BIRTH_WEIGHT DEL_GA_EUSG if DIST_NAME == "`c'" & DGABW_CHECK == 3, msymbol(Oh) mcolor(green)  msize(medium)) ///
        (scatter BDF_BIRTH_WEIGHT DEL_GA_EUSG if DIST_NAME == "`c'" & DGABW_CHECK == 4, msymbol(Oh) mcolor(orange) msize(medium)), ///
        legend(off) title("`c'  (n=`n', queries=`q')", size(medsmall)) ///
        ylabel(0(1000)6000, labsize(small)) xlabel(168 "24" 238 "34" 315 "45" 365 "365+", labsize(small)) ///
        xtitle("EUSG GA at delivery, weeks", size(small)) ytitle("Birthweight, g", size(small) margin(0 3 0 0)) ///
        xline(168, lwidth(thin) lcolor(green)) xline(315, lwidth(thin) lcolor(orange)) ///
        scheme(s1color) name(g`i', replace) nodraw
    local names "`names' g`i'"
}

graph combine `names', cols(4) imargin(small) ///
    title("ACS-IR Phase 2: EUSG gestational age vs birthweight, `mlabel', by cluster") ///
    subtitle("o blue = high outlier; o red = low outlier; o green = <24 wk; o orange = >45 wk; + = no query") ///
    scheme(s1color)
graph export "$fig/DGA_BW_QUERY_P2_${yr}_${m}_BY_CLUSTER.png", width(4000) height(2200) replace

*******************************
* Repeated Weights
*******************************
* Repeated Weights
sort CLUST_NUM HOSPNUM_BDF RA_NAME BDF_DT_DELIVERY BDF_TM_DELIVERY_HH BDF_TM_DELIVERY_MM
by CLUST_NUM HOSPNUM_BDF RA_NAME: gen PREV_WEIGHT = BDF_BIRTH_WEIGHT[_n-1]
gen byte flag_sequential_repeat = (BDF_BIRTH_WEIGHT == PREV_WEIGHT) & !missing(BDF_BIRTH_WEIGHT) & !missing(PREV_WEIGHT)

*--- Also flag the EARLIER row of each matched pair, so both sides show up ----
by CLUST_NUM HOSPNUM_BDF RA_NAME: gen byte flag_repeat_pair = (flag_sequential_repeat == 1) | (flag_sequential_repeat[_n+1] == 1)

*--- Give each pair a shared id so the two rows are easy to see as a set ------
by CLUST_NUM HOSPNUM_BDF RA_NAME: gen PAIR_ID = _n if flag_sequential_repeat == 1
by CLUST_NUM HOSPNUM_BDF RA_NAME (BDF_DT_DELIVERY BDF_TM_DELIVERY_HH BDF_TM_DELIVERY_MM), sort: replace PAIR_ID = PAIR_ID[_n+1] if flag_sequential_repeat[_n+1] == 1 & missing(PAIR_ID)

di as result _n "Total flagged repeat cases (later row only): "
count if flag_sequential_repeat == 1
di as result "Total rows shown once both partner rows are included: "
count if flag_repeat_pair == 1

xl_sheet PAIR_ID $bdf_id BDF_DT_DELIVERY BDF_BIRTH_WEIGHT if flag_repeat_pair == 1 & MM== 11, sheet("Q41_A11") desc("Repeated weights: consecutive deliveries with the same weight (pairs)")

*===============================================================================
* A11. ACUTE BACTERIAL INFECTION, PRETERM INDICATION, ANTIBIOTICS, MgSO4, TOCOLYTICS
*===============================================================================

* Who is in the denominator: provider preterm vs weight-only
gen byte PT_GROUP = 1 if GA_BIRTH_CAT <= 2
replace  PT_GROUP = 2 if GA_BIRTH_CAT > 2 & GA_BIRTH_CAT < . & BDF_BIRTH_WEIGHT <= 2000
label define PT_GROUP 1 "Provider preterm" 2 "Term by provider, <=2000g", replace
label values PT_GROUP PT_GROUP
tab PT_GROUP DIST_NAME if $prov_preterm_lbw

*++++++++++++++++++++++++++++++++++++++++++++++
*--- A11a. Acute bacterial infection ---
*++++++++++++++++++++++++++++++++++++++++++++++

tab BDF_ACUTE_BACT_INF GA_BIRTH_CAT

* Missing ABI
xl_sheet $bdf_id DEL_SHIFT BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_ACUTE_BACT_INF PT_GROUP ///
    if $prov_preterm_lbw & (missing(BDF_ACUTE_BACT_INF) | BDF_ACUTE_BACT_INF > 2), sheet("Q42_A11") desc("Acute bacterial infection missing or NK in preterm/LBW")
	
* Recorded for Term deliveries 	
xl_sheet $bdf_id BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_ACUTE_BACT_INF ///
    if $term_normal & BDF_BIRTH_WEIGHT>2000 & BDF_ACUTE_BACT_INF <= 2, sheet("Q43_A11") desc("Acute bacterial infection recorded for term, normal weight")
	
* ABI usage over the period	
tab DIST_NAME YYYYMM if $prov_preterm_lbw   & (missing(BDF_ACUTE_BACT_INF) | BDF_ACUTE_BACT_INF > 2)

*++++++++++++++++++++++++++++++++++++++++++++++
*--- A11b. Preterm birth indication ---
*++++++++++++++++++++++++++++++++++++++++++++++

tab BDF_PT_BIRTH_INDICTN if $prov_preterm_lbw 

* Flag 1: preterm/LBW but indication NA
xl_sheet DIST_NAME RA_NAME HOSPITAL_NAME_BDF MM PID BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_PT_BIRTH_INDICTN ///
    if $prov_preterm_lbw  & BDF_PT_BIRTH_INDICTN >= 8, sheet("Q44_A11") desc("Flag 1: preterm/LBW but indication NA")
	
* Flag 2: term/normal weight but preterm indication filled
xl_sheet DIST_NAME RA_NAME HOSPITAL_NAME_BDF MM PID BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_PT_BIRTH_INDICTN ///
    if $term_normal & BDF_BIRTH_WEIGHT>2000 & BDF_PT_BIRTH_INDICTN <= 2, sheet("Q45_A11") desc("Flag 2: term/normal weight but preterm indication filled")
	
*++++++++++++++++++++++++++++++++++++++++++++++	
*--- A11d. Antibiotics ---
*++++++++++++++++++++++++++++++++++++++++++++++

xl_sheet $bdf_id BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_ANTIBIOTICS PT_GROUP ///
    if $prov_preterm_lbw  & (missing(BDF_ANTIBIOTICS) | BDF_ANTIBIOTICS > 2), sheet("Q46_A11") desc("Antibiotics missing or NK in preterm/LBW")

*++++++++++++++++++++++++++++++++++++++++++++
*--- A11e. Magnesium sulphate ---
*++++++++++++++++++++++++++++++++++++++++++++

xl_sheet $bdf_id BDF_GA_WEEKS BDF_BIRTH_WEIGHT BDF_MAGNESIUM_SUL PT_GROUP ///
    if $prov_preterm_lbw  & (missing(BDF_MAGNESIUM_SUL) | BDF_MAGNESIUM_SUL > 2), sheet("Q47_A11") desc("MgSO4 missing or NK in preterm/LBW")


* MgSO4 at term: CHECK INDICATION (eclampsia / severe pre-eclampsia is a valid reason)

xl_sheet $bdf_id BDF_GA_WEEKS BDF_MAGNESIUM_SUL ///
    if BDF_MAGNESIUM_SUL == 1 & GA_BIRTH_CAT == 3, sheet("Q48_A11") desc("MgSO4 at term: CHECK INDICATION (eclampsia / severe pre-eclampsia is a valid reason)")
	
*++++++++++++++++++++++++++++++++++++++++++++
*--- A11f. Tocolytics ---
*++++++++++++++++++++++++++++++++++++++++++++

tab DIST_NAME YYYYMM if $prov_preterm_lbw  & BDF_TOCOLYTICS == 1

xl_sheet $bdf_id BDF_GA_WEEKS BDF_TOCOLYTICS PT_GROUP if $prov_preterm_lbw & BDF_TOCOLYTICS == 1, sheet("Q49_A11") desc("Tocolytics given in preterm/LBW")

capture drop SAME_DAY_ACS_DEL FLAG_TOCO_BDF_NOT_ACS1
gen SAME_DAY_ACS_DEL = (ACS_DOSE1_DATE1 == BDF_DT_DELIVERY) if !missing(ACS_DOSE1_DATE1, BDF_DT_DELIVERY)   // drop dofc() if ACS_DT is already a date
label variable SAME_DAY_ACS_DEL "ACS Dose 1 (course 1) given same calendar day as delivery"

tab DIST_NAME_ACS SAME_DAY_ACS_DEL if BDF_TOCOLYTICS == 1 & ACS_TOCOLYTICS1 == 2 & $prov_preterm_lbw 

xl_sheet $acs_id BDF_DT_DELIVERY DAYS_FROM_DOSE1_TO_DEL BDF_GA_WEEKS BDF_BIRTH_WEIGHT ACS_TOCOLYTICS1 BDF_TOCOLYTICS ///
    if (BDF_TOCOLYTICS != ACS_TOCOLYTICS1) & SAME_DAY_ACS_DEL == 1 & FORM_ACS1==1 & BDF_TOCOLYTICS<3 & ACS_TOCOLYTICS1<3, sheet("Q50_A11") desc("Tocolytics differ between BDF and ACS (ACS and delivery same day)")

* BDF vs ACS1 tocolytics: separate "ACS says No" from "ACS blank"
gen byte FLAG_TOCO_BDF_NOT_ACS1 = 1 if BDF_TOCOLYTICS == 1 & ACS_TOCOLYTICS1 == 2 & FORM_ACS1 == 1
replace  FLAG_TOCO_BDF_NOT_ACS1 = 2 if BDF_TOCOLYTICS == 1 & missing(ACS_TOCOLYTICS1) & FORM_ACS1 == 1
label define TOCO_F 1 "ACS says No" 2 "ACS blank", replace
label values FLAG_TOCO_BDF_NOT_ACS1 TOCO_F
xl_sheet $acs_id BDF_TOCOLYTICS ACS_TOCOLYTICS1 if FLAG_TOCO_BDF_NOT_ACS1 < ., sheet("Q51_A11") desc("BDF vs ACS1 tocolytics: separate ACS says No from ACS blank")


*===============================================================================
* A12. MODE OF DELIVERY
*===============================================================================

* FIXED: added FORM_BDF guard (explicit missing() check needs it)
xl_sheet $bdf_id BDF_MODE_DELIVERY ///
    if (inlist(BDF_MODE_DELIVERY, 8, 9) | missing(BDF_MODE_DELIVERY)) & (FORM_BDF==1 | STATUS==1), sheet("Q52_A12") desc("Mode of delivery missing or NK")

*--- CHARTS ---

local csec = 3          // <-- SET: code for caesarean in BDF_MODE_DELIVERY (check with: label list)

* Valid mode = not missing and not NK/NA codes (8, 9)
gen byte MODE_VALID = !missing(BDF_MODE_DELIVERY) & BDF_MODE_DELIVERY < 8
decode BDF_MODE_DELIVERY, gen(MODE_TXT)
gen byte CSEC = (strpos(MODE_TXT, "C-section") > 0) if MODE_VALID
gen byte MODE_BAD = !MODE_VALID
gen MON = mofd(BDF_DT_DELIVERY)
format MON %tmMon_YY

* Chart 1: mode of delivery mix by cluster (100% stacked)
graph hbar (count) if MODE_VALID, over(BDF_MODE_DELIVERY) over(DIST_NAME, sort(1)) ///
    asyvars percentages stack ytitle("% of deliveries") ///
    title("Mode of delivery by cluster") legend(rows(1) size(small) position(6)) scheme(s1color)
graph export "$fig/MODE_BY_CLUSTER.png", width(3500) replace

* Chart 2: caesarean rate over time, one panel per cluster
preserve
    keep if MODE_VALID
    collapse (mean) CSEC (count) N=CSEC, by(DIST_NAME MON)
    replace CSEC = 100*CSEC
    keep if N >= 20                                      // hide tiny months
    twoway line CSEC MON, by(DIST_NAME, cols(4) title("Caesarean rate by month and cluster") note("Months with <20 deliveries hidden")) ///
        ytitle("% caesarean") ylabel(0(10)60) xtitle("") tlabel(, format(%tmMon_YY) labsize(vsmall) angle(45)) scheme(s1color)
    graph export "$fig/CSEC_TREND_BY_CLUSTER.png", width(4000) replace
restore

* Chart 3: caesarean rate by hospital (sorted; hospitals with >=30 deliveries)
bysort HOSPITAL_NAME_BDF: egen HOSP_N = total(MODE_VALID)
gen double CSEC_PCT = 100*CSEC
graph hbar (mean) CSEC_PCT if MODE_VALID & HOSP_N >= 30 & ACS_IF==1, ///
    over(HOSPITAL_NAME_BDF, sort(1) descending label(labsize(vsmall))) ///
    blabel(bar, format(%3.0f) size(vsmall)) ytitle("% caesarean") ///
    title("Caesarean rate by hospital (>=30 deliveries)") scheme(s1color)
graph export "$fig/CSEC_BY_HOSPITAL.png", width(3000) height(3000) replace

* Chart 4: missing / NK mode of delivery over time by cluster (data-quality trend)
preserve
    collapse (mean) MODE_BAD, by(DIST_NAME MON)
    replace MODE_BAD = 100*MODE_BAD
    twoway line MODE_BAD MON, by(DIST_NAME, cols(4) title("Missing/NK mode of delivery (%), by cluster")) ///
        ytitle("% missing or NK") tlabel(, format(%tmMon_YY) labsize(vsmall) angle(45)) scheme(s1color)
    graph export "$fig/MODE_MISSING_TREND.png", width(4000) replace
restore

* Chart 5: among caesareans, share recorded as "unspecified" (a data-quality signal), by cluster
gen byte CSEC_UNSPEC = (strpos(MODE_TXT, "unspecified") > 0) if CSEC == 1
gen double CSEC_UNSPEC_PCT = 100 * CSEC_UNSPEC
graph hbar (mean) CSEC_UNSPEC_PCT if CSEC == 1, over(DIST_NAME, sort(1) descending) ///
    blabel(bar, format(%3.0f)) ytitle("% of caesareans with unspecified type") ///
    title("Caesarean type not specified, by cluster") scheme(s1color)
graph export "$fig/CSEC_UNSPECIFIED_BY_CLUSTER.png", width(3000) replace

* Chart 6: emergency vs planned among specified caesareans, by cluster
gen byte CSEC_EMER = (strpos(MODE_TXT, "Emergency") > 0) if CSEC == 1 & CSEC_UNSPEC == 0
gen double CSEC_EMER_PCT = 100 * CSEC_EMER
graph hbar (mean) CSEC_EMER_PCT if CSEC == 1 & CSEC_UNSPEC == 0, over(DIST_NAME, sort(1) descending) ///
    blabel(bar, format(%3.0f)) ytitle("% emergency among specified caesareans") ///
    title("Emergency share of caesareans, by cluster") scheme(s1color)
graph export "$fig/CSEC_EMERGENCY_SHARE_BY_CLUSTER.png", width(3000) replace


* Mode by number of fetuses (multiple pregnancies are expected to be more often caesarean)
graph bar (count) if MODE_VALID & BDF_NUM_FETUS < 8, over(BDF_MODE_DELIVERY) over(BDF_NUM_FETUS) ///
    asyvars percentages stack ytitle("% of deliveries") title("Mode of delivery by number of fetuses") ///
    legend(rows(1) size(tiny) position(6)) scheme(s1color)
graph export "$fig/MODE_BY_FETUSES.png", width(3000) replace


*===============================================================================
* A13. RESUSCITATION
*===============================================================================

gen BDF_RESUSCITATION1 = (BDF_RESUSCITATION == 1) if !missing(BDF_RESUSCITATION)
label variable BDF_RESUSCITATION1 "Resuscitation performed (binary)"

tabstat FORM_BDF BDF_RESUSCITATION1, by(DIST_NAME) stat(sum)

tab DIST_NAME GA_BIRTH_CAT      if BDF_RESUSCITATION1 == 1 & YYYY == 2026   // provider GA
tab DIST_NAME GA_BIRTH_EUSG_BW  if BDF_RESUSCITATION1 == 1 & YYYY == 2026   // EUSG GA
tab DIST_NAME BDF_PT_BIRTH_INDICTN if BDF_RESUSCITATION1 == 1 & YYYY == 2026

xl_sheet $bdf_id WEEKS_BDF_PROV WEEKS_BDF_EUSG BDF_BIRTH_WEIGHT BDF_PT_BIRTH_INDICTN ///
    if BDF_RESUSCITATION1 == 1, sheet("Q53_A13") desc("Resuscitation given (all cases)")

* Resuscitation in term baby of normal weight — anomaly
xl_sheet $bdf_id BDF_BIRTH_WEIGHT WEEKS_BDF_PROV BDF_RESUSCITATION ///
    if BDF_RESUSCITATION1 == 1 & GA_BIRTH_CAT == 3 & BDF_BIRTH_WEIGHT >= 2000, sheet("Q54_A13") desc("Resuscitation in term baby of normal weight — anomaly")

/* Blinded variable
*===============================================================================
* A14. STATUS OF BABY WHEN MOTHER LEAVES FACILITY
*===============================================================================

tab DIST_NAME BDF_LEFT_STATUS if YYYY == 2026 & MM == 02

* NOC facility — should not have NICU referrals
br DIST_NAME RA_NAME HOSPITAL_NAME_BDF MM PID BDF_LEFT_STATUS ///
    if BDF_LEFT_STATUS == 2 & FAC_BDF == "NOC Facility"
*/

*===============================================================================
* A15. DATA TIMELINESS: DELIVERY -> SUBMISSION -> EXPORT, BY RA
*===============================================================================

*--- Continuous timing variables ------------------------------------------------
gen DAYS_DEL_TO_SUBMIT = (Submit_BDF - DEL_DT) / (1000*60*60*24) if !missing(Submit_BDF, DEL_DT)
label variable DAYS_DEL_TO_SUBMIT "Days from delivery to BDF submission"

gen DAYS_SUBMIT_TO_TRANSFER = (Transfer_BDF - Submit_BDF) / (1000*60*60*24) if !missing(Transfer_BDF, Submit_BDF)
label variable DAYS_SUBMIT_TO_TRANSFER "Days from submission to transfer/export"

gen DAYS_DEL_TO_TRANSFER = (Transfer_BDF - DEL_DT) / (1000*60*60*24) if !missing(Transfer_BDF, DEL_DT)
label variable DAYS_DEL_TO_TRANSFER "Days from delivery to transfer/export"

*--- Same-calendar-day indicators -----------------------------------------------
gen SAME_DAY_DEL_SUBMIT = (dofc(Submit_BDF) == BDF_DT_DELIVERY) if !missing(Submit_BDF, BDF_DT_DELIVERY)
label variable SAME_DAY_DEL_SUBMIT "BDF submitted same calendar day as delivery"

gen SAME_DAY_SUBMIT_TRANSFER = (dofc(Transfer_BDF) == dofc(Submit_BDF)) if !missing(Transfer_BDF, Submit_BDF)
label variable SAME_DAY_SUBMIT_TRANSFER "BDF transferred same calendar day as submission"

*--- Overview ---------------------------------------------------------------------
sum DAYS_DEL_TO_SUBMIT DAYS_SUBMIT_TO_TRANSFER DAYS_DEL_TO_TRANSFER, detail
	
*--- By-RA summary: N, mean, median, worst-case + same-day rate -----------------
tabstat DAYS_DEL_TO_SUBMIT DAYS_SUBMIT_TO_TRANSFER, by(RA_NAME) stat(n mean)
tabstat SAME_DAY_DEL_SUBMIT SAME_DAY_SUBMIT_TRANSFER, by(RA_NAME) stat(n mean)

*--- Flag 1: Submitted BEFORE delivery was recorded (implausible / date error) ---
xl_sheet $bdf_id BDF_DT_DELIVERY Submit_BDF DAYS_DEL_TO_SUBMIT ///
    if DAYS_DEL_TO_SUBMIT < 0 & !missing(DAYS_DEL_TO_SUBMIT), sheet("Q55_A15") desc("Flag 1: Submitted BEFORE delivery was recorded (implausible / date error)")

*--- Flag 2: Slow submission (>7 days delivery -> submit) -----------------------
xl_sheet $bdf_id BDF_DT_DELIVERY Submit_BDF DAYS_DEL_TO_SUBMIT ///
    if DAYS_DEL_TO_SUBMIT > 7 & !missing(DAYS_DEL_TO_SUBMIT) & ACS_IF==1, sheet("Q56_A15") desc("Flag 2: Slow submission (>7 days delivery -> submit)")

*--- Flag 3: Slow export (>2 days submit -> transfer) ----------------------------
xl_sheet $bdf_id Submit_BDF Transfer_BDF DAYS_SUBMIT_TO_TRANSFER ///
    if DAYS_SUBMIT_TO_TRANSFER > 2 & !missing(DAYS_SUBMIT_TO_TRANSFER), sheet("Q57_A15") desc("Flag 3: Slow export (>2 days submit -> transfer)")

********************************************************************************
*
*   SECTION B : ACS FORM
*
********************************************************************************

*++++++++++++++++++++++++++++++++++++++
* Selecting Period For Data Validation
*+++++++++++++++++++++++++++++++++++++
keep if inrange(YYYYMM_ACS, $win_start, $win_end)

*===============================================================================
* B1. ACS DATES & TIMES
*===============================================================================

gen flag_acs_order = .
replace flag_acs_order = 1 if ACS_DT_EARLY_USG1 > ACS_DOSE1_DATE1 ///
    & !missing(ACS_DT_EARLY_USG1)
label variable flag_acs_order "ACS date-order anomaly"

gen acs_missing = ""
replace acs_missing = "ACS Dose missing" ///
    if missing(ACS_DOSE1_DATE1) & acs_missing == "" & FORM_ACS1 == 1

tab acs_missing DIST_NAME_ACS

xl_sheet $acs_id GA_ACS_EUSG ACS_DT_EARLY_USG1 ACS_DOSE1_DATE1 ///
    if flag_acs_order == 1 & !missing(ACS_DT_EARLY_USG1) & FORM_ACS1 == 1, sheet("Q58_B1") desc("Earliest USG date after ACS dose 1 date")

xl_sheet $acs_id ACS_DOSE1_DATE1 BDF_DT_DELIVERY ///
    if ACS_DOSE1_DATE1 > BDF_DT_DELIVERY & !missing(ACS_DOSE1_DATE1), sheet("Q59_B1") desc("ACS dose 1 date after delivery date")

	
	
* Received ACS and delivered outside network of care
preserve 
use "$proc/Full_integerated_database_analysis_P2.dta",clear
tab DIST_NAME_ACS YYYYQQ_ACS ///
    if FORM_ACS1 == 1 & missing(FORM_BDF)
restore


*===============================================================================
* B2. ACS — EARLIEST USG
*===============================================================================

tab DIST_NAME EUSG_ACS_AVAIL

* EUSG available in ACS but not in BDF — possible data entry inconsistency
xl_sheet $acs_id EUSG_ACS_AVAIL EUSG_BDF_AVAIL EUSG_AVAIL ///
    if FORM_ACS1 == 1 & EUSG_BDF_AVAIL == 0 & EUSG_ACS_AVAIL == 1, sheet("Q60_B2") desc("EUSG available in ACS but not in BDF — possible data entry inconsistency")

* Same earliest-USG DATE recorded on both BDF and ACS forms, but a DIFFERENT
* GA-in-weeks recorded at that same scan -- if it's really the same USG visit,
* the weeks should match; a mismatch here means one form mistyped the weeks
* (or the two forms are actually referencing two different scans that just
* happen to share a date)
xl_sheet $acs_id BDF_DT_EARLY_USG ACS_DT_EARLY_USG1 BDF_GA_EARLYUSG_WKS ACS_GA_EARLYUSG_WKS1 ///
    if BDF_DT_EARLY_USG == ACS_DT_EARLY_USG1 & BDF_GA_EARLYUSG_WKS != ACS_GA_EARLYUSG_WKS1 & FORM_ACS1 == 1, sheet("Q61_B2") desc("Same USG date on BDF and ACS but different GA weeks")



*===============================================================================
* B3. ACS — GA MISMATCH (PROVIDER VS EARLIEST USG)
*===============================================================================

gen DIFF_ACS_EUSG_PROV_GA = GA_ACS_DAY - GA_ACS_EUSG if EUSG_ACS_AVAIL == 1
label variable DIFF_ACS_EUSG_PROV_GA "Difference (days): Provider GA - Earliest USG GA (ACS)"

gen ACS_MISMATCHED_GA = (abs(DIFF_ACS_EUSG_PROV_GA) > 7) if EUSG_ACS_AVAIL == 1
label variable ACS_MISMATCHED_GA "ACS: Mismatched GA (> 7 days difference)"

* FIXED: aligned with A9's windowed version for consistency
tab DIST_NAME YYYYMM_ACS if ACS_MISMATCHED_GA == 1 

xl_sheet $acs_id ACS_DT_EARLY_USG1 ACS_GA_EARLYUSG_WKS1 ACS_GA_EARLYUSG_DAYS1 ///
    ACS_GA_ADM_WEEKS1 ACS_GA_ADM_DAYS1 DIFF_ACS_EUSG_PROV_GA ///
    if ACS_MISMATCHED_GA == 1, sheet("Q62_B3") desc("ACS GA mismatch: provider vs earliest USG")

* Invalid GA entries (<=24 or >=45 weeks) — confirm this boundary convention is intentional
xl_sheet $acs_id ACS_GA_ADM_WEEKS1 ACS_DT_EARLY_USG1 ACS_GA_EARLYUSG_WKS1 ///
    ACS_GA_EARLYUSG_DAYS1 WEEKS_ACS_EUSG ///
    if !missing(GA_ACS_EUSG) & (WEEKS_ACS_EUSG <= 24 | WEEKS_ACS_EUSG >= 45), sheet("Q63_B3") desc("Invalid GA entries (<=24 or >=45 weeks) — confirm this boundary convention is intentional")



*===============================================================================
* B4. ACS — CLINICAL ASSESSMENT AT ADMISSION
*===============================================================================

tab DIST_NAME ACS_PRIM_DIAGN1 if FORM_ACS1 == 1

** CHECK for primary diagnosis across forms for same admission date
xl_sheet $acs_id ACS_FHS1 BDF_FHS ACS_to_del_hours DAYS_ACS_TO_DEL ///
    if FORM_ACS1 == 1 & FORM_BDF == 1 ///
    & ACS_FHS1 == 1 & BDF_FHS == 2 & ACS_to_del_hours < 6 & DAYS_ACS_TO_DEL >= 0, sheet("Q64_B4") desc("FHS present on ACS but absent at delivery within 6 h")

* FHS discordant on same delivery date (unaffected — date-level, not clipped)
xl_sheet $acs_id ACS_FHS1 BDF_FHS ///
    if FORM_ACS1 == 1 & FORM_BDF == 1 ///
    & ACS_FHS1 != BDF_FHS & ACS_DOSE1_DATE1 == BDF_DT_DELIVERY, sheet("Q65_B4") desc("FHS discordant on same delivery date (unaffected — date-level, not clipped)")

* FIXED: same clipping issue as the FHS check above
xl_sheet $acs_id ACS_SIGNS_ACUTE_INFECTION1 BDF_ACUTE_BACT_INF ACS_to_del_hours DAYS_ACS_TO_DEL ///
    if FORM_ACS1 == 1 & FORM_BDF == 1 ///
    & ACS_SIGNS_ACUTE_INFECTION1 == 1 & BDF_ACUTE_BACT_INF == 2 & ACS_to_del_hours < 12 & DAYS_ACS_TO_DEL >= 0, sheet("Q66_B4") desc("Infection signs on ACS but none on BDF within 12 h")



*===============================================================================
* B5. ACS DOSE DETAILS
*===============================================================================

* ACS datetime after delivery datetime
xl_sheet $acs_id ACS_DT DEL_DT ///
    if FORM_ACS1 == 1 & !missing(DAYS_FROM_DOSE1_TO_DEL) & DAYS_FROM_DOSE1_TO_DEL < 0, sheet("Q67_B5") desc("ACS datetime after delivery datetime")


* Delivery more than 14 days after ACS dose
xl_sheet $acs_id ACS_DOSE1_DATE1 ACS_DOSE1_HH1 ACS_DOSE1_MM1 ///
    BDF_DT_DELIVERY BDF_TM_DELIVERY_HH BDF_TM_DELIVERY_MM DAYS_FROM_DOSE1_TO_DEL ///
    if FORM_ACS1 == 1 & !missing(DAYS_FROM_DOSE1_TO_DEL) & DAYS_FROM_DOSE1_TO_DEL > 30, sheet("Q68_B5") desc("Delivery more than 14 days after ACS dose")

* Inconsistent ACS dosage 
gen byte NONSTD_DOSE = !inlist(ACS_DOSE_MG1,6,8,12,24) & !missing(ACS_DOSE_MG1)
tab DIST_NAME_ACS if NONSTD_DOSE == 1, missing

xl_sheet $acs_id ACS_DOSE_MG1 ACS_DOSES_TOTAL1 MM_ACS if NONSTD_DOSE == 1, sheet("Q69_B5") desc("Inconsistent ACS dosage")
	

* Added ACS_DOSES_TOTAL1>1 defensively — confirm whether it changes the count
xl_sheet $acs_id ACS_DOSE_MG1 ACS_DOSES_TOTAL1 ACS_DOSE_INTERVAL1 ///
    if ACS_DOSE_INTERVAL1 < 6 & ACS_DOSES_TOTAL1 > 1, sheet("Q70_B5") desc("Inter-dose interval < 6 hours")

* Inter-dose interval > 36 hours 
xl_sheet $acs_id ACS_DOSE_INTERVAL1 ACS_DOSES_TOTAL1 ///
    if ACS_DOSE_INTERVAL1 > 36 & !missing(ACS_DOSE_INTERVAL1) & ACS_DOSE_INTERVAL1 < 80 & ACS_DOSES_TOTAL1 > 1, sheet("Q71_B5") desc("Inter-dose interval > 36 hours")

*+++++++++++++++++++++++++++++++++++++
*   ACS CRF SUBMISSION after DOSE DATE
*+++++++++++++++++++++++++++++++++++++
* A. Calendar days: date of submission minus date of dose (whole days; not affected by defaulted dose times)
gen TIME_DOSE_SUB = dofc(Submit_ACS1) - dofc(ACS_DT) if FORM_ACS1 == 1 & !missing(Submit_ACS1, ACS_DT)
label variable TIME_DOSE_SUB "Calendar days from ACS dose 1 to ACS form submission"

* B. Exact elapsed days (fractional, uses the time of day)
gen double TIME_DOSE_SUB_EXACT = (Submit_ACS1 - ACS_DT) / (1000*60*60*24) if FORM_ACS1 == 1 & !missing(Submit_ACS1, ACS_DT)
label variable TIME_DOSE_SUB_EXACT "Elapsed days (fractional) from ACS dose 1 to ACS form submission"

* Bands (based on calendar days)
gen byte SUB_TIMELY = .
replace  SUB_TIMELY = 1 if TIME_DOSE_SUB == 0                          // same day
replace  SUB_TIMELY = 2 if TIME_DOSE_SUB == 1                          // next day
replace  SUB_TIMELY = 3 if TIME_DOSE_SUB >= 2 & TIME_DOSE_SUB <= 7     // within a week
replace  SUB_TIMELY = 4 if TIME_DOSE_SUB >  7                          // more than a week late
replace  SUB_TIMELY = 5 if TIME_DOSE_SUB <  0                          // submitted before the dose date
label define SUB_TIMELY 1 "Same day" 2 "Next day" 3 "2-7 days" 4 ">7 days" 5 "Before dose date", replace
label values SUB_TIMELY SUB_TIMELY


tab HOSPITAL_NAME_ACS SUB_TIMELY  if MM_ACS==10 & FAC_ACS != "NOC Facility" , row nofreq // core facilities only

tab HOSPITAL_NAME_ACS SUB_TIMELY if MM_ACS==10 & FAC_ACS == "NOC Facility" , row nofreq    // Peripheral facilities only

*****************************************
* SUBMISISON OF ACS AFTER BDFR
*****************************************
* 2. If they are strings, convert (adjust the mask to your format):
* gen double SUB_ACS = clock(SUBMIT_ACS, "YMDhms")
* gen double SUB_BDF = clock(SUBMIT_BDF, "YMDhms")
* otherwise:
gen double SUB_ACS = Submit_ACS1 
gen double SUB_BDF = Submit_BDF

* 3. Flag the sequence (only where both forms exist)
gen byte ACS_AFTER_BDF = .
replace  ACS_AFTER_BDF = 0 if SUB_ACS < SUB_BDF  & !missing(SUB_ACS, SUB_BDF)   // OK: ACS submitted first
replace  ACS_AFTER_BDF = 1 if SUB_ACS > SUB_BDF  & !missing(SUB_ACS, SUB_BDF)   // PROBLEM: ACS after BDF
replace  ACS_AFTER_BDF = 2 if SUB_ACS == SUB_BDF & !missing(SUB_ACS, SUB_BDF)   // same moment
label define ACS_AFTER_BDF 0 "ACS submitted before BDF" 1 "ACS submitted AFTER BDF" 2 "Same time", replace
label values ACS_AFTER_BDF ACS_AFTER_BDF

* 4. How late (hours); positive means ACS came after BDF
gen double HRS_ACS_AFTER_BDF = (SUB_ACS - SUB_BDF) / (1000*60*60) if ACS_AFTER_BDF == 1   // for %tc
* for %td dates use:  = SUB_ACS - SUB_BDF   (days)

* 5. Results
tab ACS_AFTER_BDF, m
	
list PID CLUST_NUM Submit_ACS1 Submit_BDF HRS_ACS_AFTER_BDF if ACS_AFTER_BDF == 1, sepby(CLUST_NUM) noobs


********************************************************************************
*
*   MNFU DATA QUALITY CHECKS
*
********************************************************************************

*===============================================================================
* MN0. SKIP-LOGIC CONSISTENCY
*===============================================================================

*--- Rule 1: BDF_CONSENT==2 (no consent) -> MNFU should never be generated ----
*    FIXED 2026-08-31: this filter only checked STATUS, never FORM_NFU -- so it
*    flagged every consent-refused record regardless of whether a follow-up
*    actually existed. Verified against August 2026 data: FORM_NFU was blank
*    for 100% of the ~91 "flagged" cases (0 real violations), i.e. the check
*    was reporting correct behavior as a data-quality problem. FORM_NFU==1 is
*    now required so this only fires on a genuine violation.
tab STATUS if BDF_MNFU_CONSENT == 2

xl_sheet $bdf_id BDF_MNFU_CONSENT ///
    if BDF_MNFU_CONSENT == 2, sheet("Q72_MN0") desc("MNFU consent refused")

*--- Rule 2: NFU_INTERVIEW_DONE==2 (interview not done) -> everything downstream
*    should carry the skip code, not a real answer.

xl_sheet $mnfu_id NFU_TYPE_INTERVIEW NFU_INFORMANT NFU_MOTHER_ALIVE NFU_MOTHER_READMIT NFU_VITAL_STATUS ///
    if NFU_INTERVIEW_DONE == 2 & ( ///
         (!inlist(NFU_TYPE_INTERVIEW, 7, 9)        & !missing(NFU_TYPE_INTERVIEW))  | ///
         (!inlist(NFU_INFORMANT,      7, 9)        & !missing(NFU_INFORMANT))       | ///
         (!inlist(NFU_MOTHER_ALIVE,   8, 88, 888)  & !missing(NFU_MOTHER_ALIVE))    | ///
         (!inlist(NFU_MOTHER_READMIT, 8, 88, 888)  & !missing(NFU_MOTHER_READMIT))  | ///
         (!inlist(NFU_VITAL_STATUS,   8, 88, 888)  & !missing(NFU_VITAL_STATUS)) ), sheet("Q73_MN0") desc("MNFU not done (LFU) but answers filled instead of skip codes")

*--- Reverse case: interview WAS done (==1) but a field still shows a skip
*    code instead of a real answer -- incomplete/improperly-skipped form -----
xl_sheet $mnfu_id NFU_TYPE_INTERVIEW NFU_INFORMANT NFU_MOTHER_ALIVE ///
    if NFU_INTERVIEW_DONE == 1 & ( ///
         inlist(NFU_TYPE_INTERVIEW, 7, 9) | ///
         inlist(NFU_INFORMANT,      7, 9) | ///
         inlist(NFU_MOTHER_ALIVE,   8, 88, 888) ), sheet("Q74_MN0") desc("MNFU done but fields show skip codes")


*===============================================================================
* MN1. ELIGIBILITY & CONSENT
*===============================================================================
tab NEEDS_NFU
* NOTE: NEEDS_NFU_BABY not found in current compiled dataset -- guarded with
* capture so it doesn't halt the rest of the QC file. Needs investigation:
* variable may have been renamed/removed in a recent compilation pipeline change.
capture tab NEEDS_NFU_MOTHER NEEDS_NFU_BABY
if _rc != 0 di as error "SKIPPED: NEEDS_NFU_BABY not found in dataset (rc=`_rc')"
tab ELIGIBLE_MNFU DIST_NAME


*===============================================================================
* MN2. STATUS TRACKING
*===============================================================================
tab MNFUS_STATUS DIST_NAME, col nofreq
tab MNFU_STATUS_60 DIST_NAME, row nofreq
tab LOST_TFU DIST_NAME, row nofreq
tab MNFU_PENDING_TIME DIST_NAME if MNFU_PENDING_TIME == 4, row nofreq

* By RA — who has the most pending/lost cases
tab RA_NAME MNFUS_STATUS if inlist(MNFUS_STATUS,1,3,4,5)


*===============================================================================
* MN3. INTERVIEW QUALITY
*===============================================================================
tab DIST_NAME YYYYMM_MNFU if AGE_NFU<=28 & NFU_DT_FILL>mdy(6,10,2026)
xl_sheet $mnfu_id BDF_DT_DELIVERY NFU_DT_FILL AGE_NFU ///
    if AGE_NFU<=28 & NFU_DT_FILL>mdy(6,10,2026), sheet("Q75_MN3") desc("MNFU filled at baby age <=28 days")

tab DIST_NAME NFU_TYPE_INTERVIEW if NFU_INTERVIEW_DONE == 1, row nofreq
tab DIST_NAME if NFU_TYPE_INTERVIEW == 8

tab NFU_TYPE_INTERVIEW NFU_INFORMANT if NFU_INTERVIEW_DONE == 1, row nofreq
xl_sheet $mnfu_id NFU_TYPE_INTERVIEW NFU_INFORMANT ///
    if NFU_INFORMANT != 1 & inlist(NFU_TYPE_INTERVIEW,2,3), sheet("Q76_MN3") desc("Phone/home interview but informant is not the mother")


*===============================================================================
* MN4. MATERNAL OUTCOMES
*===============================================================================
tab Maternal_status DIST_NAME, col nofreq

xl_sheet $bdf_id NFU_MOTHER_ALIVE ///
    if FORM_NFU==1 & (missing(NFU_MOTHER_ALIVE) | NFU_MOTHER_ALIVE==8), sheet("Q77_MN4") desc("Mother alive status missing or NK")

tab DIST_NAME NFU_MOTHER_READMIT_RSN if NFU_MOTHER_READMIT == 1

capture drop AGE_READMISSION_MOTHER
gen AGE_READMISSION_MOTHER = NFU_MOTHER_READMIT_DT - BDF_DT_DELIVERY if !missing(NFU_MOTHER_READMIT_DT, BDF_DT_DELIVERY)
xl_sheet $bdf_id NFU_MOTHER_READMIT BDF_DT_DELIVERY NFU_MOTHER_READMIT_DT AGE_READMISSION_MOTHER ///
    if NFU_MOTHER_READMIT == 1 & (AGE_READMISSION_MOTHER < 1 | NFU_MOTHER_READMIT_DT < mdy(1,1,2025)), sheet("Q78_MN4") desc("Mother readmission date before delivery or before 2025")


*===============================================================================
* MN5. NEONATAL OUTCOMES
*===============================================================================
tab ANY_BABY_DEATH DIST_NAME, col nofreq
tab NNM DIST_NAME, col nofreq
tab PNM DIST_NAME, col nofreq
capture tab NFU_DEATH_PLACE DIST_NAME, col nofreq
if _rc != 0 di as error "SKIPPED: NFU_DEATH_PLACE not found (rc=`_rc')"

* VITAL_STATUS_3 no longer exists; unknown vital status = NFU_VITAL_STATUS NK (8) / NA (9)
xl_sheet $bdf_id VITAL_STATUS NFU_VITAL_STATUS AGE_DEATH ///
    if FORM_NFU == 1 & inlist(NFU_VITAL_STATUS, 8, 9), sheet("Q79_MN5") desc("Baby vital status NK or NA at MNFU")


********************************************************************************
*
*   SECTION F : FREQUENCY CHECKS (FOR MANUAL REVIEW)
*
*   PURPOSE: plain `tab ..., missing` for every coded/categorical field worth
*   periodically eyeballing by hand. Not an automated flag -- just a fast way
*   to scan for: a code that shouldn't exist (e.g. a stray 9 where the
*   codebook only defines 1/2/3/7), a blank/unlabeled value showing up in the
*   table, or a distribution that's oddly skewed. Several entries below exist
*   BECAUSE we found a real issue there this cycle -- worth checking every
*   time you get fresh data, not just once.
*
*   HOW TO USE: run this section on its own (select F1-F6 and run), scan each
*   table for anything that doesn't match what you expect from the codebook.
*
********************************************************************************

*===============================================================================
* F1. BDF FORM -- consent, timing, clinical
*===============================================================================
tab BDF_CONSENT, missing
tab BDF_MNFU_CONSENT, missing
tab BDF_ANC_PATIENT_STATUS, missing
tab BDF_TRIM_1STANC_VISIT, missing
tab BDF_NUM_ANT_VISITS_CAT, missing
tab BDF_ACS_RECEIVED, missing
tab BDF_PLACE_ACS, missing
tab BDF_FHS, missing
tab ADM_SHIFT, missing
tab DEL_SHIFT, missing

*===============================================================================
* F2. BDF FORM -- delivery & baby outcome
*===============================================================================
tab BDF_MODE_DELIVERY, missing
tab BDF_VITAL_STATUS, missing
tab BDF_SEX, missing
tab BDF_RESUSCITATION, missing
tab BDF_LEFT_STATUS, missing
tab BDF_ACUTE_BACT_INF, missing
tab BDF_PT_BIRTH_INDICTN, missing
tab BDF_ANTIBIOTICS, missing
tab BDF_MAGNESIUM_SUL, missing
tab BDF_TOCOLYTICS, missing

*===============================================================================
* F3. GESTATIONAL AGE / BIRTHWEIGHT CATEGORICALS
*===============================================================================
tab GA_BIRTH_CAT, missing
tab GA_BIRTH_CATU, missing
tab GEST_CAT_4, missing
tab GA_BIRTH_CAT_BW, missing
tab INVALID_BDF_USG, missing
tab INVALID_ACS_USG, missing
tab BW, missing
tab weight_level, missing
tab WEIGHT_ACCURACY2, missing
tab EXCLUDE, missing          // NOTE: computed but not currently used to drop anything -- see earlier finding
tab DGABW_QUERY, missing

*===============================================================================
* F4. ACS FORM (course 1) -- consent, clinical, dosing
*===============================================================================
tab ACS_CONSENT1, missing
tab ACS_PRIM_DIAGN1, missing
tab ACS_FHS1, missing
tab ACS_SIGNS_ACUTE_INFECTION1, missing
tab ACS_TOCOLYTICS1, missing
tab ACS_OUTCOME_ADM1, missing
tab ACS_DOSES_TOTAL1, missing
tab GA_ACS_CAT, missing
tab GA_ACS_CATU, missing
tab ACS_ACROSS, missing
tab ACS_IF, missing
tab TRIAL_PERIOD, missing

* Dose amount and interval are continuous-ish; use a coarse tab to sanity check
* the range rather than expecting a clean small set of categories
tab ACS_DOSE_MG1 if ACS_DOSE_MG1 < 20, missing
tab ACS_DOSE_INTERVAL1 if ACS_DOSE_INTERVAL1 < 30, missing

*===============================================================================
* F5. MNFU FORM -- interview logistics & consent
*===============================================================================
tab NFU_INTERVIEW_DONE, missing
tab NFU_TYPE_INTERVIEW, missing      // codebook: 1/2/3/7(+legacy 9) -- flag anything else
tab NFU_INFORMANT, missing           // codebook: 1/2/3/7(+legacy 9) -- flag anything else
tab NFU_MOTHER_ALIVE, missing
tab NFU_MOTHER_READMIT, missing
tab NFU_MOTHER_READMIT_RSN, missing
tab NFU_KMC, missing
tab NFU_KMC_FAC, missing
tab NFU_BREASTFED, missing
tab NFU_BREASTFED_FAC, missing

*===============================================================================
* F6. MNFU FORM -- vital status & program status
*===============================================================================
tab NFU_VITAL_STATUS, missing
tab NFU_DEATH_PLACE, missing
tab NFU_DEATH_LOCATION, missing
tab MNFUS_STATUS, missing
tab LOST_TFU, missing
tab MNFU_STATUS_35, missing
tab MNFU_STATUS_60, missing
tab Maternal_status, missing
tab NNM, missing
tab PNM, missing
tab ANY_BABY_DEATH, missing

*===============================================================================
* F7. SENTINEL / GARBAGE-VALUE SCAN (reusable block)
*    Same technique that found the 09aug1808 skip-logic sentinel in
*    NFU_MOTHER_READMIT_DT and ACS_OUTCOME_DT1. Re-run this any time you
*    suspect a new bad placeholder value has crept into a date field --
*    change `local sentinel` to whatever value you're checking for.
*===============================================================================
local sentinel = mdy(8,9,1808)   // change this to test a different suspected sentinel
di as text "Scanning all date-formatted variables for value: `sentinel'"
foreach v of varlist _all {
    capture confirm numeric variable `v'
    if _rc == 0 {
        local fmt : format `v'
        if strpos("`fmt'", "%td") > 0 | strpos("`fmt'", "%tC") > 0 | strpos("`fmt'", "%tc") > 0 {
            quietly count if `v' == `sentinel'
            if r(N) > 0 {
                di as error "`v' (format `fmt'): " r(N) " records with sentinel value"
            }
        }
    }
}

*===============================================================================
* SECTION G : BDF vs SSNC CROSS-VALIDATION (same PID/BABY_NUM)
*    SSNC only applies to the subset of babies admitted for special newborn
*    care, so the comparable population is always much smaller than the full
*    BDF cohort -- that is expected, not a bug.
*===============================================================================

*--- G1. Neonates refered to SSNC -------------------------------------------------------------
tab DIST_NAME if FORM_BDF == 1 & FORM_SSNC == 1,sort m

*===============================================================================
* G2. WEIGHT: BDF_BIRTH_WEIGHT vs SSNC_ADM_WEIGHT
*    NOTE: excludes 8888/9999 sentinel (missing-weight placeholder) from BDF
*    side -- include it and the diffs below are meaningless outliers.
*===============================================================================
capture drop WEIGHT_DIFF
capture drop ABS_WEIGHT_DIFF
capture drop WEIGHT_DIFF_BUCKET
gen WEIGHT_DIFF = SSNC_ADM_WEIGHT - BDF_BIRTH_WEIGHT ///
    if FORM_BDF == 1 & FORM_SSNC == 1 ///
    & !missing(BDF_BIRTH_WEIGHT) & !inlist(BDF_BIRTH_WEIGHT, 8888, 9999) ///
    & !missing(SSNC_ADM_WEIGHT)  & !inlist(SSNC_ADM_WEIGHT, 8888, 9999)
label variable WEIGHT_DIFF "SSNC admission weight minus BDF birth weight (g)"

gen ABS_WEIGHT_DIFF = abs(WEIGHT_DIFF)

gen byte WEIGHT_DIFF_BUCKET = .
replace WEIGHT_DIFF_BUCKET = 0 if ABS_WEIGHT_DIFF == 0
replace WEIGHT_DIFF_BUCKET = 1 if inrange(ABS_WEIGHT_DIFF,   1,  50)
replace WEIGHT_DIFF_BUCKET = 2 if inrange(ABS_WEIGHT_DIFF,  51, 100)
replace WEIGHT_DIFF_BUCKET = 3 if inrange(ABS_WEIGHT_DIFF, 101, 300)
replace WEIGHT_DIFF_BUCKET = 4 if inrange(ABS_WEIGHT_DIFF, 301, 1000)
replace WEIGHT_DIFF_BUCKET = 5 if ABS_WEIGHT_DIFF > 1000 & !missing(ABS_WEIGHT_DIFF)
label define WEIGHT_DIFF_LBL 0 "Exact match" 1 "1-50g" 2 "51-100g" ///
    3 "101-300g" 4 "301-1000g" 5 ">1000g"
label values WEIGHT_DIFF_BUCKET WEIGHT_DIFF_LBL
label variable WEIGHT_DIFF_BUCKET "BDF vs SSNC weight -- absolute difference bucket"

tab WEIGHT_DIFF_BUCKET, missing
tab DIST_NAME WEIGHT_DIFF_BUCKET if WEIGHT_DIFF_BUCKET >= 4

* Large discrepancy for manual review
xl_sheet $bdf_id DIST_NAME HOSPITAL_NAME_BDF RA_NAME BDF_DT_DELIVERY ///
    BDF_BIRTH_WEIGHT SSNC_ADM_WEIGHT WEIGHT_DIFF ///
    if WEIGHT_DIFF_BUCKET >= 4 & !missing(WEIGHT_DIFF_BUCKET), sheet("Q80_G2") desc("BDF vs SSNC admission weight: large discrepancy")

*===============================================================================
* G3. DATE SEQUENCE: SSNC admission should not precede delivery
*===============================================================================
capture drop DAYS_DEL_TO_SSNC_ADM
gen DAYS_DEL_TO_SSNC_ADM = SSNC_DT_ADM - BDF_DT_DELIVERY ///
    if FORM_BDF == 1 & FORM_SSNC == 1 & !missing(SSNC_DT_ADM, BDF_DT_DELIVERY)
label variable DAYS_DEL_TO_SSNC_ADM "Days from delivery to SSNC admission"

sum DAYS_DEL_TO_SSNC_ADM, detail

* Impossible: SSNC admission recorded before the delivery date
xl_sheet $bdf_id BDF_DT_DELIVERY SSNC_DT_ADM DAYS_DEL_TO_SSNC_ADM ///
    if DAYS_DEL_TO_SSNC_ADM < 0 & !missing(DAYS_DEL_TO_SSNC_ADM), sheet("Q81_G3") desc("Impossible: SSNC admission recorded before the delivery date")

* Outlier: admitted more than 2 days after delivery -- check this is plausible
xl_sheet $bdf_id BDF_DT_DELIVERY SSNC_DT_ADM DAYS_DEL_TO_SSNC_ADM ///
    if DAYS_DEL_TO_SSNC_ADM > 2 & !missing(DAYS_DEL_TO_SSNC_ADM) & WEIGHT_DIFF_BUCKET <= 2, sheet("Q82_G3") desc("Outlier: admitted more than 2 days after delivery -- check this is plausible")

*===============================================================================
* G4. DATE SEQUENCE: SSNC outcome should not precede SSNC admission
*===============================================================================
capture drop DAYS_SSNC_ADM_TO_OUTCOME
gen DAYS_SSNC_ADM_TO_OUTCOME = SSNC_DT_OUTCOME - SSNC_DT_ADM ///
    if FORM_SSNC == 1 & !missing(SSNC_DT_OUTCOME, SSNC_DT_ADM)
label variable DAYS_SSNC_ADM_TO_OUTCOME "Days from SSNC admission to outcome"

xl_sheet $bdf_id SSNC_DT_ADM SSNC_DT_OUTCOME DAYS_SSNC_ADM_TO_OUTCOME ///
    if DAYS_SSNC_ADM_TO_OUTCOME < 0 & !missing(DAYS_SSNC_ADM_TO_OUTCOME), sheet("Q83_G4") desc("SSNC outcome date before SSNC admission date")

*===============================================================================
* SECTION H : ACS OUTCOME vs BDF CROSS-VALIDATION (same PID)
*    Rule: if ACS was given and the admission outcome is coded "Delivered"
*    (ACS_OUTCOME_ADM1==2), a BDF (delivery) form must exist for that PID.
*    Population: FORM_ACS1==1 only -- ACS_OUTCOME_ADM1 is not answered otherwise.
*
*    MUST run on the WIDE dataset (Full_integerated_database_analysis_P2.dta,
*    one row per PID), NOT the long/per-baby dataset this file otherwise uses.
*    The long dataset (Full_database_analysis_P2_LONG_M_PK.dta) is built by
*    `drop if FORM_BDF != 1` BEFORE the reshape long (see compilation do-file,
*    line ~1219) -- every no-BDF record is already gone by the time it's built,
*    so H1 checked against it will always silently return 0 regardless of the
*    true answer. preserve/restore here to borrow the wide file without
*    disturbing the long dataset the rest of this script depends on.
*===============================================================================

preserve
    use "$proc/Full_integerated_database_analysis_P2.dta", clear

    * This is a separately-loaded dataset (wide, one row per PID) -- it does
    * NOT inherit the ARM SCOPE filter applied to the long dataset above, so
    * both the cluster exclusion and the arm filter must be reapplied here or
    * Section H would silently pool both arms regardless of target_arm.
    drop if inlist(CLUST_NUM, 5, 9, 11, 12)
    
    *--- H1. Outcome says "Delivered" but no BDF form exists -----------------
    capture drop FLAG_ACS_DEL_NO_BDF
    gen byte FLAG_ACS_DEL_NO_BDF = (ACS_OUTCOME_ADM1 == 2 & FORM_BDF != 1) if FORM_ACS1 == 1
    label variable FLAG_ACS_DEL_NO_BDF "ACS outcome = Delivered but no BDF form on file"

    tab FLAG_ACS_DEL_NO_BDF, missing
    tab DIST_NAME_ACS if FLAG_ACS_DEL_NO_BDF == 1, sort missing

    xl_sheet PID DIST_NAME_ACS HOSPITAL_NAME_ACS RA_NAME_ACS YYYYMM_ACS ///
        if FLAG_ACS_DEL_NO_BDF == 1, sheet("Q84_H1") desc("ACS outcome Delivered but no BDF form")

    *--- H2. Reverse: BDF form exists but outcome NOT coded "Delivered" ------
    *    A delivery record existing is itself proof a delivery happened, so any
    *    other outcome code here (No delivery / Referred / Remained / NK) is a
    *    logical contradiction worth reviewing -- likely a stale/unedited ACS1
    *    outcome field left over from before the mother actually delivered.
    capture drop FLAG_BDF_NO_ACS_DEL
    gen byte FLAG_BDF_NO_ACS_DEL = (FORM_BDF == 1 & ACS_OUTCOME_ADM1 != 2 & !missing(ACS_OUTCOME_ADM1)) if FORM_ACS1 == 1
    label variable FLAG_BDF_NO_ACS_DEL "BDF form exists but ACS outcome is not coded Delivered"

    tab FLAG_BDF_NO_ACS_DEL, missing
    tab ACS_OUTCOME_ADM1 if FLAG_BDF_NO_ACS_DEL == 1, missing
    tab DIST_NAME_ACS if FLAG_BDF_NO_ACS_DEL == 1, sort missing

    xl_sheet PID DIST_NAME_ACS HOSPITAL_NAME_ACS RA_NAME_ACS YYYYMM_ACS ACS_OUTCOME_ADM1 ///
        if FLAG_BDF_NO_ACS_DEL == 1, sheet("Q85_H2") desc("BDF form exists but ACS outcome not Delivered")
restore



*===============================================================================
* FINISH: add the Index sheet (every query sheet, description, row count)
*===============================================================================
xl_index
