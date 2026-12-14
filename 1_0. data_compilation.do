
/*******************************************************************************
*
*  PROJECT    : ACS-IR Phase 2A + 2B — Data Compilation
*  FILE       : ACS_IR_Phase2_Data_Compilation.do
*  PURPOSE    : Import, merge, clean, and compile BDF / ACS / NFU / SSNC forms
*               into analysis-ready wide and long datasets
*
*  AUTHORS
*    Legacy   : Nicole MINCKAS, Juha PYYKKO, Kayleigh RYAN (WHO Geneva)
*    Current  : Aurangzeb
*    Role     : Senior Research Associate (PHC Global Pakistan)
*
*  VERSION    : 2026-12-4  (Combine P2A and P2B)
*
*------------------------------------------------------------------------------
*  CHANGE LOG
*------------------------------------------------------------------------------
*  2025-09-11
*    - In ACS form drop DT_DUE
*    - In ACS reshape add: Transfer_ACS, App_Version_ACS
*    - Add AGE_DEATH_28_W_SB
*    - Relabel NFU_INFORMANT, NFU_TYPE_INTERVIEW, BDF_MODE_DELIVERY,
*      ACS_OUTCOME_ADM with 9 "NA"
*    - Add YYYYMM_ACS
*    - Adding NFU_KM and NFU_BREASTFED
*    - Previously only those with BDF were kept; now ACS or MNFU only allowed.
*      Removed from "Missing BDF": drop if HOSPNUM == .
*    - Do not recode 8888/9999 birth weight on import
*    - Add FW_NUM_BDF and FW_NUM_ACS
*    - On Mortality: added replace AGE_DEATH = 0 if BDF_LEFT_STATUS == 3;
*      edited ANY_BABY_DEATH
*    - Corrected: gen HOSPITAL = 10000 * COUNTRY_NUM + 100 * CLUST_NUM + HOSPNUM_BDF
*    - label variable BABY_NUM "Birth order"
*    - Added to reshape: NFU_KMC NFU_KMC_FAC NFU_BREASTFED NFU_BREASTFED_FAC
*    - Remove GEST_CAT_old
*    - Added: Drop extra ACS generated due to long format (keep 1st instance,
*      i.e., BABY_NUM == 1)
*    - Reshape in ACS import to include FW_NUM_ACS
*    - Merge CLUST_NAME_ACS
*    - In terms of facility: NOC -> Peripheral
*    - Removed section where PIDs were dropped if P2B born on August or
*      P2A born on September
*    - Drop facilities not included in P2B
*
*  2025-11-17
*    - GEST_CAT: clarify — 1st based on GA_BIRTH_EUSG, then BDF_BIRTH_WEIGHT.
*      Remove category "Invalid GA"
*
*  2025-11-26  [finalised 2025-12-10]
*    - Labels for new BDF variables from v2.2 registers:
*      BDF_NUM_ANT_VISITS_CAT, BDF_GA_WRITTEN, BDF_LCG, BDF_TOCOLYTICS;
*      option 6 for BDF_LEFT_STATUS
*    - Append BDF_NUM_ANT_VISITS values into the new BDF_NUM_ANT_VISITS_CAT
*    - Edit for reshape to allow multiple ACS doses on P2B [FORM_NO]
*    - Duplicate ACS review
*
*  2025-12-10  [finalised 2026-01-19]
*    - Use CSV instead of XLSX due to increased download size causing errors
*    - CLUSTER_SEQUENCE_ID merged from facility list
*    - Label NFU_VITAL_STATUS, NFU_MOTHER_ALIVE: 7 "Missing"
*    - New MNFU variables: NFU_MOTHER_STATUS, NFU_MOTHER_DEATH_DATE
*    - BDF_SEX: combine Undetermined and NK to match latest app
*    - Import SSNC form and merge to long format [PENDING: multiple forms/baby]
*    - Added DGABW_QUERY to flag GA/BW outlier PIDs
*    - Extended category to USG_TO_ADM_GROUP
*
*  2026-01-19  [finalised 2026-03-03]
*    - SSNC_HOSPNUM: match name to number
*    - Merge SSNC and facility name already in the loop
*    - Wide format for SSNC
*    - Keep facilities on trial instead of dropping non-facilities
*    - Included NFU_DEATH_FAC in reshape long
*    - ACS duplicate removal on reading the form
*    - No upper limit to GEST_CAT on GA_BIRTH_EUSG (≥45 weeks = Term since
*      USG is the main variable; birthweight used if no USG or delivery
*      GA by USG < 24 weeks)
*
*  2026-03-03  [finalised 2026-05-08]
*    - NEEDS_MNFU: consent Yes and at least one liveborn
*    - Correcting BDF_LEFT_STATUS labels
*    - Redefining EXCLUDE condition #2 to include no birthweight
*    - Mother age at death after delivery: MOTHER_AGE_DEATH_DAYS
*    - Removed from SSNC import: drop DT_DUE
*    - import delimited with delimiter(";") for P2B CSV Semicolon Format

* 2026-17-08 [Importing the vital status variables]
*    - Cleaned and saved BDF_VITAL_STATUS & NFU_VITAL STATUS into stata format
*    - Merged both variables with master dataset
*    - Label values and variables
*
*  2026-08-18  [aligned to WHO TCU protocol update dated 2026-08-17]
*    - GA_EUSG_DAYS: fallback to ACS earliest USG only when BDF has none at
*      all (previously used GA_AB_ASSESS to prefer whichever of BDF/ACS had
*      the genuinely earlier scan, even when BDF had one)
*    - GEST_CAT_4: rebuilt with a proper 4-tier birthweight fallback matching
*      the USG bands 1-for-1 (EEPT <1000g, EPT 1000-1500g, LPT 1500-2000g,
*      Term >2000g & <8000g), replacing the old 3-tier GA_BIRTH_EUSG_BW-based
*      derivation
*    - EXCLUDE: now keys off GA_EUSG_DAYS instead of GA_BIRTH_EUSG; added
*      category 3 "no GA and no usable weight" (WHO's own new version of this
*      condition has an always-false bug; fixed here with inlist()); "no BDF
*      record" moved to category 4
*******************************************************************************/


*===============================================================================
* A1. BDF FORM (P2A)
*===============================================================================
/*
import excel "Outcome_Data_PK.xlsx", firstrow sheet("BDF") clear
	destring *, ignore("NULL") replace
	keep if STATUS      == 1
	keep if BDF_CONSENT == 1

*--- Duplicate check -----------------------------------------------------------
	sort       COUNTRY_NUM CLUST_NUM PID BDF_DATE
	quietly by COUNTRY_NUM CLUST_NUM PID: gen FORM_NUM_BDF = cond(_N==1, 1, _n)
	log using dup_BDF.log, replace
	  tab  FORM_NUM_BDF
	  list PID if FORM_NUM_BDF > 1
	log close
	keep if FORM_NUM_BDF == 1
	drop     FORM_NUM_BDF

*--- Form details --------------------------------------------------------------
	gen    FORM_BDF       = 1
	gen    APP            = "P2A"
	rename HOSPNUM          HOSPNUM_BDF
	rename FW_NUM           FW_NUM_BDF
	rename TAB_CODE         TAB_CODE_BDF
	rename DT_SUBMIT        Submit_BDF
	rename DT_TRANSFER      Transfer_BDF
	rename App_Version      App_Version_BDF

	format Submit_BDF Transfer_BDF                                          %tC
	format BDF_DATE BDF_DT_ADM BDF_DT_EARLY_USG BDF_DT_LMP BDF_DT_DELIVERY %td

	order COUNTRY_NUM CLUST_NUM
	save  "BDF.dta", replace


*===============================================================================
* A2. NFU-HOSPITALISATION FORM (P2A)
*===============================================================================

import excel "Outcome_Data_PK.xlsx", firstrow sheet("NFU-Hospitalization") clear
	destring *, ignore("NULL") replace
	drop App_Version USER_CODE STATUS DT_SUBMIT

*--- Reshape -------------------------------------------------------------------
	gen BABY_NO = substr(BABY_ID, 13, 13)
	destring BABY_NO, replace

	gen COUNTRY_NUM = substr(PID, 1, 1)
	gen CLUST_NUM   = substr(PID, 2, 2)
	destring COUNTRY_NUM CLUST_NUM, replace

	gen FAC_ID = COUNTRY_NUM * 1000 + CLUST_NUM * 100 + NFU_B1_SNCU_HOSP

	merge m:1 FAC_ID using "Facility List Phase II.dta", ///
	    nogen keepusing(HOSPITAL_NAME_BDF)

	drop if ADMIT_NO == .

*--- Single hospital name variable --------------------------------------------
	gen     NFU_SNCU_HOSP_ADM = HOSPITAL_NAME_BDF
	tostring NFU_SNCU_HOSP_ADM, replace
	replace  NFU_SNCU_HOSP_ADM = NFU_B1_SNCU_OTHER_NAME if NFU_B1_SNCU_HOSP == 0
	drop NFU_B1_SNCU_HOSP NFU_B1_SNCU_OTHER_NAME HOSPITAL_NAME_BDF COUNTRY_NUM CLUST_NUM
	rename FAC_ID NFU_SNCU_ID_ADM

*--- Sort by admission, then reshape wide on ADMIT_NO -------------------------
	sort BABY_ID PID ADMIT_NO
	reshape wide NFU_SNCU_ID_ADM NFU_SNCU_HOSP_ADM, i(BABY_ID PID) j(ADMIT_NO)
	drop BABY_ID

*--- Sort by baby, then rename to include baby suffix -------------------------
	sort PID BABY_NO

	foreach n of numlist 1/5 {
	    capture generate NFU_SNCU_ID_ADM`n'  = .
	    capture generate NFU_SNCU_HOSP_ADM`n' = ""
	    rename NFU_SNCU_HOSP_ADM`n' NFU_SNCU_HOSP_ADM`n'_B
	    rename NFU_SNCU_ID_ADM`n'   NFU_SNCU_ID_ADM`n'_B
	}

	order PID BABY_NO
	reshape wide NFU_SNCU_ID_ADM1_B-NFU_SNCU_HOSP_ADM5_B, i(PID) j(BABY_NO)

*--- Form details --------------------------------------------------------------
	gen FORM_NFU_HOSP = 1
	save "NFU_HOSP.dta", replace


*===============================================================================
* A3. NFU FORM (P2A)
*===============================================================================

import excel "Outcome_Data_PK.xlsx", firstrow sheet("NFU") clear
	destring *, ignore("NULL") replace

*--- Remove LTFU glitch (pre-August 2025 error, now corrected) ----------------
	drop if NFU_DT_FILL < date("01jan2020", "DMY")
	drop if STATUS == 0 & NFU_INTERVIEW_DONE == 1
	drop if STATUS == 0 & NFU_INTERVIEW_DONE == .

*--- Duplicate check -----------------------------------------------------------
	sort       COUNTRY_NUM CLUST_NUM PID NFU_DT_FILL
	quietly by COUNTRY_NUM CLUST_NUM PID: gen FORM_NUM_NFU = cond(_N==1, 1, _n)
	log using dup_NFU.log, replace
	  tab  FORM_NUM_NFU
	  list PID if FORM_NUM_NFU > 1
	log close
	keep if FORM_NUM_NFU == 1
	drop     FORM_NUM_NFU

*--- Form details --------------------------------------------------------------
	gen    FORM_NFU      = 1
	rename FW_NUM          FW_NUM_NFU
	rename TAB_CODE        TAB_CODE_NFU
	rename USER_CODE       USER_CODE_NFU
	rename App_Version     App_Version_NFU
	rename HOSPNUM         HOSPNUM_NFU
	rename DT_SUBMIT       Submit_NFU

	format Submit_NFU %tC
	format NFU_DT_FILL NFU_MOTHER_READMIT_DT ///
	       NFU_B1_DEATH_DATE NFU_B2_DEATH_DATE NFU_B3_DEATH_DATE ///
	       NFU_B4_DEATH_DATE NFU_B5_DEATH_DATE NFU_B6_DEATH_DATE %td
	drop STATUS

*--- Merge NFU-Hospitalisation ------------------------------------------------
	merge 1:1 PID using "NFU_HOSP.dta"
	drop _merge

	order COUNTRY_NUM CLUST_NUM
	save  "NFU.dta", replace


*===============================================================================
* A4. COMBINED DATABASE (P2A)
*===============================================================================

use "BDF.dta", clear
	merge 1:1 PID using "NFU.dta", gen(match_DAN)
	quietly destring *, ignore("NULL") replace
	save "Full_database_PIIA_Integrated.dta", replace

*/

********************************************************************************
*
*   PHASE 2B — IMPORT
*
********************************************************************************
clear
cd "$raw"


*===============================================================================
* B1. BDF FORM (P2B)
*===============================================================================

import delimited "BDF.csv", delimiter(";") varnames(1) case(preserve) encoding(UTF-8) clear

*--- Fix system's "no date entered" sentinels before parsing dates ------------
*    The CSV export exposes the source system's raw "not entered" placeholder
*    dates (07-07-1777, 08-08-1808, 09-09-1909, 01-01-1900, etc.) where the old
*    Excel export used to leave the cell blank. Any parsed date/datetime whose
*    year is before 2000 is one of these placeholders, not a real study date
*    (the study runs 2024-2026) -- must null it, or it corrupts every date-
*    difference calculation downstream (e.g. GA, days-to-delivery, mortality
*    age-in-days) with a multi-century error instead of a missing value.
	foreach v of varlist BDF_DATE BDF_DT_ADM BDF_DT_EARLY_USG BDF_DT_LMP BDF_DT_DELIVERY {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        drop `v'
	        gen `v' = dofc(__tmp_`v')
	        replace `v' = . if !missing(`v') & year(`v') < 2000
	        format `v' %td
	        drop __tmp_`v'
	    }
	}
	foreach v of varlist DT_SUBMIT DT_TRANSFER {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        replace __tmp_`v' = . if !missing(__tmp_`v') & year(dofc(__tmp_`v')) < 2000
	        drop `v'
	        rename __tmp_`v' `v'
	        format `v' %tC
	    }
	}

	destring *, ignore("NULL") replace
	keep if STATUS      == 1
	keep if BDF_CONSENT == 1

*--- Duplicate check -----------------------------------------------------------
	sort       CLUST_NUM PID BDF_DATE
	quietly by CLUST_NUM PID: gen FORM_NUM_BDF = cond(_N==1, 1, _n)
	cap log close dup                         // closes it if a previous run stopped midway
	cap mkdir "$log"
	 log using "$log/dup_BDF.log", replace text name(dup)
	 tab  FORM_NUM_BDF
	 list PID if FORM_NUM_BDF > 1
     log close dup
	keep if FORM_NUM_BDF == 1
	drop     FORM_NUM_BDF

*--- Form details --------------------------------------------------------------
	gen    FORM_BDF       = 1
	gen    APP            = "P2B"
	rename HOSPNUM          HOSPNUM_BDF
	rename FW_NUM           FW_NUM_BDF
	rename TAB_CODE         TAB_CODE_BDF
	rename DT_SUBMIT        Submit_BDF
	rename DT_TRANSFER      Transfer_BDF
	rename App_Version      App_Version_BDF

	format Submit_BDF Transfer_BDF                                           %tC
	format BDF_DATE BDF_DT_ADM BDF_DT_EARLY_USG BDF_DT_LMP BDF_DT_DELIVERY  %td

	order CLUST_NUM
	save "$proc/BDF.dta", replace


*===============================================================================
* B2. ACS FORM (P2B)
*===============================================================================

import delimited "ACS.csv", delimiter(";") varnames(1) case(preserve) encoding(UTF-8) clear

*--- Fix system's "no date entered" sentinels before parsing dates ------------
*    See BDF import block above for why year < 2000 is the correct test.
	foreach v of varlist ACS_DATE ACS_DT_EARLY_USG ACS_DT_LMP ACS_DOSE1_DATE ACS_OUTCOME_DT {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        drop `v'
	        gen `v' = dofc(__tmp_`v')
	        replace `v' = . if !missing(`v') & year(`v') < 2000
	        format `v' %td
	        drop __tmp_`v'
	    }
	}
	foreach v of varlist DT_SUBMIT DT_TRANSFER {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        replace __tmp_`v' = . if !missing(__tmp_`v') & year(dofc(__tmp_`v')) < 2000
	        drop `v'
	        rename __tmp_`v' `v'
	        format `v' %tC
	    }
	}

	destring *, ignore("NULL") replace
	keep if STATUS == 1
	drop USER_CODE STATUS DT_DUE

*--- Remove non-consent -------------------------------------------------------
	drop if ACS_CONSENT == 2

*--- Form details --------------------------------------------------------------
	gen    FORM_ACS      = 1
	rename HOSPNUM         HOSPNUM_ACS
	rename FW_NUM          FW_NUM_ACS
	rename TAB_CODE        TAB_CODE_ACS
	rename DT_SUBMIT       Submit_ACS
	rename DT_TRANSFER     Transfer_ACS
	rename App_Version     App_Version_ACS

	format Submit_ACS Transfer_ACS                                            %tC
	format ACS_DATE ACS_DT_EARLY_USG ACS_DT_LMP ACS_DOSE1_DATE ACS_OUTCOME_DT %td

	save "$proc/ACS.dta", replace

*--- Reshape wide (multiple ACS courses) --------------------------------------
	sort       CLUST_NUM PID ACS_DOSE1_DATE
	quietly by CLUST_NUM PID: gen FORM_NUM_ACS = cond(_N==1, 1, _n)

	reshape wide ACS* FORM_ACS HOSPNUM_ACS FW_NUM_ACS FORM_NO ///
	             TAB_CODE_ACS Submit_ACS Transfer_ACS App_Version_ACS, ///
	             i(CLUST_NUM PID) j(FORM_NUM_ACS)

*--- Clear ACS Course 1 entries dated before the register start (30 Aug 2025) --
*    The ACS register was only introduced on this date, so any Course 1 dose-1
*    date earlier than this is test data. Null just the ACS course 1 fields —
*    do NOT drop the row, so the BDF/NFU parts of this PID are kept downstream.
	gen byte _acs1_pretest = (ACS_DOSE1_DATE1 < mdy(8,30,2025) & FORM_ACS1 == 1)
	foreach v of varlist ACS_*1 FORM_ACS1 HOSPNUM_ACS1 FW_NUM_ACS1 FORM_NO1 ///
	    TAB_CODE_ACS1 Submit_ACS1 Transfer_ACS1 App_Version_ACS1 {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        replace `v' = "" if _acs1_pretest == 1
	    }
	    else {
	        replace `v' = .  if _acs1_pretest == 1
	    }
	}
	drop _acs1_pretest

	gen APP       = "P2B"
	gen HOSPNUM_ACS = HOSPNUM_ACS1       // first ACS as main hospital
	save "$proc/ACS_WIDE.dta", replace


*===============================================================================
* B3. NFU FORM (P2B)
*===============================================================================

import delimited "NFU.csv", delimiter(";") varnames(1) case(preserve) encoding(UTF-8) clear

*--- Fix system's "no date entered" sentinels before parsing dates ------------
*    See BDF import block above for why year < 2000 is the correct test.
*    NFU_MOTHER_READMIT_DT and NFU_MOTHER_DEATH_DATE carry THREE different
*    sentinel families (07-07-1777, 08-08-1808, 09-09-1909) -- the year cutoff
*    catches all of them, and any others, in one rule.
	foreach v of varlist NFU_DT_FILL NFU_MOTHER_READMIT_DT NFU_MOTHER_DEATH_DATE DT_DUE {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        drop `v'
	        gen `v' = dofc(__tmp_`v')
	        replace `v' = . if !missing(`v') & year(`v') < 2000
	        format `v' %td
	        drop __tmp_`v'
	    }
	}
	foreach v of varlist DT_SUBMIT DT_TRANSFER {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        replace __tmp_`v' = . if !missing(__tmp_`v') & year(dofc(__tmp_`v')) < 2000
	        drop `v'
	        rename __tmp_`v' `v'
	        format `v' %tC
	    }
	}

	destring *, ignore("NULL") replace

*--- Duplicate check -----------------------------------------------------------
	sort       COUNTRY_NUM CLUST_NUM PID NFU_DT_FILL
	quietly by COUNTRY_NUM CLUST_NUM PID: gen FORM_NUM_NFU = cond(_N==1, 1, _n)
	log using "$log/dup_NFU.log", replace
	  tab  FORM_NUM_NFU
	  list PID if FORM_NUM_NFU > 1
	log close
	keep if FORM_NUM_NFU == 1
	drop     FORM_NUM_NFU

*--- Form details --------------------------------------------------------------
	gen    FORM_NFU      = 1
	rename HOSPNUM         HOSPNUM_NFU
	rename FW_NUM          FW_NUM_NFU
	rename TAB_CODE        TAB_CODE_NFU
	rename USER_CODE       USER_CODE_NFU
	rename DT_SUBMIT       Submit_NFU
	rename DT_TRANSFER     Transfer_NFU
	rename App_Version     App_Version_NFU

	format Submit_NFU Transfer_NFU %tC
	format NFU_DT_FILL NFU_MOTHER_READMIT_DT *_DATE %td

	gen APP = "P2B"
	order COUNTRY_NUM CLUST_NUM
	save  "$proc/NFU.dta", replace


*===============================================================================
* B4. COMBINED DATABASE (P2B)
*===============================================================================

use "$proc/BDF.dta", clear
	merge 1:1 PID using "$proc/ACS_WIDE.dta", gen(match_DA)
	merge 1:1 PID using "$proc/NFU.dta",      gen(match_DAN)
	quietly destring *, ignore("NULL") replace
	save "$proc/Full_database_PIIB_Integrated.dta", replace


*===============================================================================
* B5. SSNC FORM (P2B)
*===============================================================================

import delimited "$raw/SSNC.csv", delimiter(";") varnames(1) case(preserve) encoding(UTF-8) clear

*--- Fix system's "no date entered" sentinels before parsing dates ------------
*    See BDF import block above for why year < 2000 is the correct test.
	foreach v of varlist SSNC_DT_ADM SSNC_DT_OUTCOME SSNC_DT_COMPLETION {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        drop `v'
	        gen `v' = dofc(__tmp_`v')
	        replace `v' = . if !missing(`v') & year(`v') < 2000
	        format `v' %td
	        drop __tmp_`v'
	    }
	}
	foreach v of varlist DT_SUBMIT DT_TRANSFER {
	    capture confirm string variable `v'
	    if _rc == 0 {
	        gen double __tmp_`v' = clock(`v', "DMYhms")
	        replace __tmp_`v' = . if !missing(__tmp_`v') & year(dofc(__tmp_`v')) < 2000
	        drop `v'
	        rename __tmp_`v' `v'
	        format `v' %tC
	    }
	}

	destring *, ignore("NULL") replace
	keep if STATUS == 1
	drop STATUS

*--- Form details --------------------------------------------------------------
	gen    FORM_SSNC      = 1
	gen    APP            = "P2B"
	rename HOSPNUM          HOSPNUM_SSNC_BDF
	rename FW_NUM           FW_NUM_SSNC
	rename TAB_CODE         TAB_CODE_SSNC
	rename USER_CODE        USER_CODE_SSNC
	rename DT_SUBMIT        Submit_SSNC
	rename DT_TRANSFER      Transfer_SSNC
	rename App_Version      App_Version_SSNC
	rename BABY_ID          BABY_ID_SSNC

	format Submit_SSNC Transfer_SSNC %tC
	format SSNC_DT_ADM SSNC_DT_OUTCOME %td

*--- Duplicate check (Baby ID × Admission date) --------------------------------
	sort       CLUST_NUM BABY_ID SSNC_DT_ADM
	quietly by CLUST_NUM BABY_ID SSNC_DT_ADM: gen FORM_SSNC_DUP = cond(_N==1, 1, _n)
	log using "$log/dup_SSNC.log", replace
	  tab  FORM_SSNC_DUP
	  list PID if FORM_SSNC_DUP > 1
	log close
	keep if FORM_SSNC_DUP == 1
	drop     FORM_SSNC_DUP

*--- Baby number (last character of Baby ID) -----------------------------------
	gen   BABY_NUM = substr(BABY_ID_SSNC, length(BABY_ID_SSNC), 1)
	destring BABY_NUM, replace
	recast byte BABY_NUM

*--- Merge with hospital list --------------------------------------------------
	rename HOSPNUM_SSNC HOSPITAL_NAME_SSNC
	replace HOSPITAL_NAME_SSNC = "" if HOSPITAL_NAME_SSNC == ""
	merge m:1 COUNTRY_NUM CLUST_NUM HOSPITAL_NAME_SSNC ///
	    using "$proc/Facility List Phase II.dta", ///
	    nogen keepusing(FAC_SSNC HOSPNUM_SSNC HOSPITAL_NAME_SSNC)
	drop if FORM_SSNC != 1

*--- Labels --------------------------------------------------------------------
	label define SSNC_EX_BREASTFEED 1 "Yes" 2 "No"
	label values SSNC_EX_BREASTFEED SSNC_EX_BREASTFEED

	order COUNTRY_NUM CLUST_NUM PID BABY_ID BABY_NUM
	save  "$proc/SSNC.dta", replace

*--- Reshape wide (multiple SSNC admissions per baby) -------------------------
	order CLUST_NUM TAB_CODE_SSNC PID BABY_ID_SSNC ///
	      HOSPNUM_SSNC_BDF HOSPNUM_SSNC FW_NUM_SSNC SSNC_DT_ADM

	sort       CLUST_NUM BABY_ID_SSNC SSNC_DT_ADM
	quietly by CLUST_NUM BABY_ID_SSNC: gen FORM_NUM_SSNC = cond(_N==1, 1, _n)
	tab FORM_NUM_SSNC

	reshape wide SSNC* FORM_SSNC HOSPNUM_SSNC_BDF HOSPNUM_SSNC ///
	             HOSPITAL_NAME_SSNC USER_CODE_SSNC FW_NUM_SSNC ///
	             TAB_CODE_SSNC Submit_SSNC Transfer_SSNC App_Version_SSNC, ///
	             i(CLUST_NUM PID BABY_ID_SSNC) j(FORM_NUM_SSNC)

	gen HOSPNUM_SSNC_MAIN = HOSPNUM_SSNC1    // first admission as main hospital
	save "$proc/SSNC_WIDE.dta", replace


********************************************************************************
*
*   COMBINE PHASE 2A AND PHASE 2B
*
********************************************************************************

use "$proc/Full_database_PIIA_Integrated.dta"
	append using "$proc/Full_database_PIIB_Integrated.dta", force
	order APP
save  "$proc/Full_database_Complete_Integrated.dta", replace


********************************************************************************
*
*   REFERENCE FILE EXPORTS
*
********************************************************************************

*--- Facility list → Stata format ---------------------------------------------
clear
import excel "$ref/FACILITY_LIST_P2.xlsx", firstrow
saveold "$proc/Facility List Phase II.dta", replace

*--- RA name list → Stata format ----------------------------------------------
clear
import excel "$ref/RA_LIST.xlsx", firstrow
save "$proc/RA_LIST.dta", replace


*--- Trial period dates (cluster-level) → Stata format -------------------------
clear
import excel "$ref/TImeliness.xlsx", firstrow
keep CLUST_NUM BASELINE TRANSITION INTERVENTION
format BASELINE TRANSITION INTERVENTION %td
save "$proc/Timeliness.dta", replace


********************************************************************************
*
*   FACILITY & RA MERGES: STAR SCHEMA
* Fact table:       "Full_database_Complete_Integrated.dta"
* Dimension table1: Research Assocaites name
* Dimension table2: Cluster and Hospital name
* Dimension table3: Project timeline
********************************************************************************

clear
use "$proc/Full_database_Complete_Integrated.dta"

*--- Delivery facility (name, type, district) ---------------------------------
merge m:1 CLUST_NUM HOSPNUM_BDF using "$proc/Facility List Phase II.dta", ///
    nogen keepusing(FAC_BDF DIST_NAME HOSPITAL_NAME_BDF FAC_ID)

*--- ACS administration facility ----------------------------------------------
merge m:1 CLUST_NUM HOSPNUM_ACS using "$proc/Facility List Phase II.dta", ///
    nogen keepusing(FAC_ACS DIST_NAME_ACS HOSPITAL_NAME_ACS)

*--- RA at delivery facility --------------------------------------------------
merge m:1 CLUST_NUM TAB_CODE_BDF using "$proc/RA_LIST.dta", ///
    nogen keepusing(RA_NAME)

*--- RA at ACS facility -------------------------------------------------------
merge m:1 CLUST_NUM TAB_CODE_ACS1 using "$proc/RA_LIST.dta", ///
    nogen keepusing(RA_NAME_ACS)
	
*--- Trial period at delivery ---------------------------------------------------
merge m:1 CLUST_NUM using "$proc/Timeliness.dta", ///
    nogen keepusing(BASELINE TRANSITION INTERVENTION)

gen     TRIAL_PERIOD = .
replace TRIAL_PERIOD = 1 if BDF_DT_DELIVERY != . & BDF_DT_DELIVERY >= BASELINE     & BASELINE     != .
replace TRIAL_PERIOD = 2 if BDF_DT_DELIVERY != . & BDF_DT_DELIVERY >= TRANSITION   & TRANSITION   != .
replace TRIAL_PERIOD = 3 if BDF_DT_DELIVERY != . & BDF_DT_DELIVERY >= INTERVENTION & INTERVENTION != .

label define TRIAL_PERIOD 1 "Baseline" 2 "Transition" 3 "Intervention"
label values   TRIAL_PERIOD TRIAL_PERIOD
label variable TRIAL_PERIOD "Trial period at time of delivery (cluster-specific)"

*--- Cluster arm assignment -----------------------------------------------------
gen     CLUSTER_TYPE = .
replace CLUSTER_TYPE = 1 if inlist(CLUST_NUM, 2, 3, 7, 13)
replace CLUSTER_TYPE = 2 if inlist(CLUST_NUM, 4, 6, 8, 10)

label define CLUSTER_TYPE 1 "Intervention" 2 "Control"
label values   CLUSTER_TYPE CLUSTER_TYPE
label variable CLUSTER_TYPE "Cluster arm assignment (Intervention vs Control)"


********************************************************************************
*
*   DATA CLEANING
*
********************************************************************************

*--- Drop records with no PID -------------------------------------------------
drop if PID == ""

/*
*--- Recode implausible birthweights to missing --------------------------------
quietly recode BDF_BIRTH_WEIGHT1 BDF_BIRTH_WEIGHT2 BDF_BIRTH_WEIGHT3 ///
               BDF_BIRTH_WEIGHT4 BDF_BIRTH_WEIGHT5 BDF_BIRTH_WEIGHT6 ///
                (9999=.) /// (7777=.) (8888=.)

*--- Recode generic missing codes (99, 88) to missing -------------------------
ds, has(type numeric)
quietly recode `r(varlist)' (99=.) (88=.)
*/

*--- Set implausible dates to missing -----------------------------------------
*    Widened from *_DT_* *_DATE: those two patterns missed variables ending
*    exactly in "_DT" (no trailing underscore+text) or "_DT" + a course number,
*    e.g. NFU_MOTHER_READMIT_DT, ACS_OUTCOME_DT1/2/3 -- which let a skip-logic
*    sentinel date (09aug1808, i.e. mdy(8,9,1808)) survive uncleaned in 53 and
*    8 records respectively.
foreach var of varlist *_DT_* *_DATE *_DT *_DT1 *_DT2 *_DT3 {
    replace `var' = . if `var' < mdy(1, 1, 2024)
}


********************************************************************************
*
*   TODAY'S DATE
*
********************************************************************************

gen TODAY = date(c(current_date), "DMY")
format TODAY %td
label variable TODAY "Date of data download / code run"
tab TODAY


********************************************************************************
*
*   ANALYSIS VARIABLE CREATION
*
********************************************************************************

*===============================================================================
* C1. FACILITY CATEGORISATION
*===============================================================================

gen HOSPNUM = HOSPNUM_BDF

gen            ACS_IF = .
replace        ACS_IF = 1 if (FAC_BDF == "Core Facility" | FAC_BDF == "Core Facility 2")
replace        ACS_IF = 2 if FAC_BDF == "NOC Facility"
label define   ACS_IF  1 "Core Facility" 2 "NOC Facility"
label values   ACS_IF  ACS_IF
label variable ACS_IF "Facility type BDF"

gen FAC = FAC_BDF


*===============================================================================
* C2. TIMELINE VARIABLES
*===============================================================================

*--- Delivery date components -------------------------------------------------
gen    YYYY   = year(BDF_DT_DELIVERY)
gen    MM     = month(BDF_DT_DELIVERY)
gen    YYYYQQ = yq(year(BDF_DT_DELIVERY), quarter(BDF_DT_DELIVERY))
gen    YYYYMM = ym(year(BDF_DT_DELIVERY), month(BDF_DT_DELIVERY))
format YYYYMM %tm
format YYYYQQ %tq

*--- ACS date components ------------------------------------------------------
gen    YYYY_ACS   = year(ACS_DOSE1_DATE1)
gen    MM_ACS     = month(ACS_DOSE1_DATE1)
gen    YYYYQQ_ACS = yq(year(ACS_DOSE1_DATE1), quarter(ACS_DOSE1_DATE1))
gen    YYYYMM_ACS = ym(year(ACS_DOSE1_DATE1), month(ACS_DOSE1_DATE1))
format YYYYMM_ACS %tm
format YYYYQQ_ACS %tq

*--- MNFU date components -----------------------------------------------------
gen    YYYY_MNFU   = year(NFU_DT_FILL)
gen    MM_MNFU     = month(NFU_DT_FILL)
gen    YYYYMM_MNFU = ym(year(NFU_DT_FILL), month(NFU_DT_FILL))
format YYYYMM_MNFU %tm

*--- Quarter (BDF delivery) ---------------------------------------------------
gen QUARTER = .
replace QUARTER = 1  if YYYY == 2025 & inlist(MM,  1,  2,  3)
replace QUARTER = 2  if YYYY == 2025 & inlist(MM,  4,  5,  6)
replace QUARTER = 3  if YYYY == 2025 & inlist(MM,  7,  8,  9)
replace QUARTER = 4  if YYYY == 2025 & inlist(MM, 10, 11, 12)
replace QUARTER = 5  if YYYY == 2026 & inlist(MM,  1,  2,  3)
replace QUARTER = 6  if YYYY == 2026 & inlist(MM,  4,  5,  6)
replace QUARTER = 7  if YYYY == 2026 & inlist(MM,  7,  8,  9)
replace QUARTER = 8  if YYYY == 2026 & inlist(MM, 10, 11, 12)
replace QUARTER = 9  if YYYY == 2027 & inlist(MM,  1,  2,  3)
replace QUARTER = 10 if YYYY == 2027 & inlist(MM,  4,  5,  6)
replace QUARTER = 11 if YYYY == 2027 & inlist(MM,  7,  8,  9)
replace QUARTER = 12 if YYYY == 2027 & inlist(MM, 10, 11, 12)
replace QUARTER = 13 if YYYY == 2028 & inlist(MM,  1,  2,  3)
replace QUARTER = 14 if YYYY == 2028 & inlist(MM,  4,  5,  6)
replace QUARTER = 15 if YYYY == 2028 & inlist(MM,  7,  8,  9)
replace QUARTER = 16 if YYYY == 2028 & inlist(MM, 10, 11, 12)

label define monthlbl ///
    1 "January"  2 "February"  3 "March"     4 "April" ///
    5 "May"      6 "June"      7 "July"       8 "August" ///
    9 "September" 10 "October" 11 "November" 12 "December"
label values MM MM_ACS MM_MNFU monthlbl


*===============================================================================
* C3. DATETIME VARIABLES
*===============================================================================

*--- Preserve originals for audit trail ---------------------------------------
gen BDF_TM_DELIVERY_HH_original = BDF_TM_DELIVERY_HH
gen BDF_TM_DELIVERY_MM_original = BDF_TM_DELIVERY_MM
gen BDF_TM_ADM_HH_original      = BDF_TM_ADM_HH
gen BDF_TM_ADM_MM_original      = BDF_TM_ADM_MM
gen ACS_DOSE1_HH1_original      = ACS_DOSE1_HH1
gen ACS_DOSE1_MM1_original      = ACS_DOSE1_MM1

*--- Recode missing delivery time → end of day (23:59) ------------------------
replace BDF_TM_DELIVERY_HH = 23 if BDF_DT_DELIVERY != . & (BDF_TM_DELIVERY_HH > 23 | BDF_TM_DELIVERY_HH == .)
replace BDF_TM_DELIVERY_MM = 59 if BDF_DT_DELIVERY != . & (BDF_TM_DELIVERY_MM > 59 | BDF_TM_DELIVERY_MM == .)

*--- Recode missing admission time → start of day (00:00) ---------------------
replace BDF_TM_ADM_HH = 0 if BDF_DT_DELIVERY != . & (BDF_TM_ADM_HH > 23 | BDF_TM_ADM_HH == .)
replace BDF_TM_ADM_MM = 0 if BDF_DT_DELIVERY != . & (BDF_TM_ADM_MM > 59 | BDF_TM_ADM_MM == .)

*--- Recode missing ACS administration time → start of day (00:00) -----------
replace ACS_DOSE1_HH1 = 0 if ACS_DOSE1_DATE1 != . & (ACS_DOSE1_HH1 > 23 | ACS_DOSE1_HH1 == .)
replace ACS_DOSE1_MM1 = 0 if ACS_DOSE1_DATE1 != . & (ACS_DOSE1_MM1 > 59 | ACS_DOSE1_MM1 == .)

*--- Clock and datetime variables ---------------------------------------------

* Delivery
gen double     DEL_TIME = hms(BDF_TM_DELIVERY_HH, BDF_TM_DELIVERY_MM, 0)
format %tcHH:MM DEL_TIME
label variable  DEL_TIME "Delivery time"

gen double     DEL_DT = cofd(BDF_DT_DELIVERY) + DEL_TIME
format         DEL_DT %tCNN/DD/CCYY_HH:MM
label variable DEL_DT "Delivery date and time"

* Admission
gen double     ADM_TIME = hms(BDF_TM_ADM_HH, BDF_TM_ADM_MM, 0)
format %tcHH:MM ADM_TIME
label variable  ADM_TIME "Delivery admission time"

gen double     ADM_DT = cofd(BDF_DT_ADM) + ADM_TIME
format         ADM_DT %tcNN/DD/CCYY_HH:MM
label variable ADM_DT "Delivery admission date and time"

* ACS Dose 1, Course 1
gen double     ACS_TIME = hms(ACS_DOSE1_HH1, ACS_DOSE1_MM1, 0)
format %tcHH   ACS_TIME
label variable  ACS_TIME "ACS Dose 1, Course 1, time"

gen double     ACS_DT = cofd(ACS_DOSE1_DATE1) + ACS_TIME
format         ACS_DT %tcNN/DD/CCYY_HH:MM
label variable ACS_DT "ACS Dose 1, Course 1, date and time"

*--- Admission shift ----------------------------------------------------------
gen    ADM_SHIFT = .
replace ADM_SHIFT = 1 if inrange(BDF_TM_ADM_HH,  8, 13)   // 08:00–13:59
replace ADM_SHIFT = 2 if inrange(BDF_TM_ADM_HH, 14, 19)   // 14:00–19:59
replace ADM_SHIFT = 3 if BDF_TM_ADM_HH < 8 | BDF_TM_ADM_HH >= 20
label define ADM_SHIFT_LABEL 1 "Morning" 2 "Evening" 3 "Night"
label values   ADM_SHIFT ADM_SHIFT_LABEL
label variable ADM_SHIFT "Admission Shift"


*===============================================================================
* C4. TIME DIFFERENCES
*===============================================================================

gen            DAYS_ADM_TO_DEL = (DEL_DT - ADM_DT) / 864e5
label variable DAYS_ADM_TO_DEL "Days from admission to delivery (including hours and minutes)"

gen            DAYS_ACS_TO_DEL = (DEL_DT - ACS_DT) / 864e5 if FORM_ACS1==1 & FORM_BDF==1
label variable DAYS_ACS_TO_DEL "Days from Dose 1 to delivery (including hours and minutes)"

gen            DAYS_FROM_ADM_TO_DEL = BDF_DT_DELIVERY - BDF_DT_ADM if FORM_BDF == 1
label variable DAYS_FROM_ADM_TO_DEL "Days from admission to delivery"

gen            DAYS_FROM_DOSE1_TO_DEL = (DEL_DT - ACS_DT) / (1000*60*60*24) if FORM_BDF==1 & FORM_ACS1==1
label variable DAYS_FROM_DOSE1_TO_DEL "Days from ACS Dose 1 to Delivery"

*--- Readable durations: days / hours / minutes ---------------------------------
* All built from total minutes (DEL_DT, ADM_DT and ACS_DT are %tc, in milliseconds)
* Negative gaps are labelled "check"; rows without both times stay blank

* Admission to delivery
gen double ADM_TO_DEL_MIN = round((DEL_DT - ADM_DT) / 60000)
label variable ADM_TO_DEL_MIN "Minutes from admission to delivery"
gen ADM_TO_DEL_D = floor(ADM_TO_DEL_MIN / 1440)          if ADM_TO_DEL_MIN >= 0 & ADM_TO_DEL_MIN < .
gen ADM_TO_DEL_H = floor(mod(ADM_TO_DEL_MIN, 1440) / 60) if ADM_TO_DEL_MIN >= 0 & ADM_TO_DEL_MIN < .
gen ADM_TO_DEL_M = mod(ADM_TO_DEL_MIN, 60)               if ADM_TO_DEL_MIN >= 0 & ADM_TO_DEL_MIN < .
label variable ADM_TO_DEL_D "Admission to delivery: whole days"
label variable ADM_TO_DEL_H "Admission to delivery: hours (after whole days)"
label variable ADM_TO_DEL_M "Admission to delivery: minutes (after whole hours)"
gen str14 ADM_TO_DEL_DHM = ""
replace ADM_TO_DEL_DHM = string(ADM_TO_DEL_H, "%02.0f") + "h " + string(ADM_TO_DEL_M, "%02.0f") + "m" if ADM_TO_DEL_D == 0
replace ADM_TO_DEL_DHM = string(ADM_TO_DEL_D, "%1.0f") + "d " + string(ADM_TO_DEL_H, "%02.0f") + "h " + string(ADM_TO_DEL_M, "%02.0f") + "m" if ADM_TO_DEL_D >= 1 & ADM_TO_DEL_D < .
replace ADM_TO_DEL_DHM = "check" if ADM_TO_DEL_MIN < 0
label variable ADM_TO_DEL_DHM "Admission to delivery, days hours minutes"
gen str7 ADM_TO_DEL_HHMM = string(floor(ADM_TO_DEL_MIN / 60), "%02.0f") + ":" + string(mod(ADM_TO_DEL_MIN, 60), "%02.0f") if ADM_TO_DEL_MIN >= 0 & ADM_TO_DEL_MIN < .
label variable ADM_TO_DEL_HHMM "Admission to delivery, total HH:MM"

* ACS dose 1 to delivery
gen double ACS_TO_DEL_MIN = round((DEL_DT - ACS_DT) / 60000) if FORM_ACS1 == 1 & FORM_BDF == 1
label variable ACS_TO_DEL_MIN "Minutes from ACS dose 1 to delivery"
gen ACS_TO_DEL_D = floor(ACS_TO_DEL_MIN / 1440)          if ACS_TO_DEL_MIN >= 0 & ACS_TO_DEL_MIN < .
gen ACS_TO_DEL_H = floor(mod(ACS_TO_DEL_MIN, 1440) / 60) if ACS_TO_DEL_MIN >= 0 & ACS_TO_DEL_MIN < .
gen ACS_TO_DEL_M = mod(ACS_TO_DEL_MIN, 60)               if ACS_TO_DEL_MIN >= 0 & ACS_TO_DEL_MIN < .
label variable ACS_TO_DEL_D "ACS to delivery: whole days"
label variable ACS_TO_DEL_H "ACS to delivery: hours (after whole days)"
label variable ACS_TO_DEL_M "ACS to delivery: minutes (after whole hours)"
gen str14 ACS_TO_DEL_DHM = ""
replace ACS_TO_DEL_DHM = string(ACS_TO_DEL_H, "%02.0f") + "h " + string(ACS_TO_DEL_M, "%02.0f") + "m" if ACS_TO_DEL_D == 0
replace ACS_TO_DEL_DHM = string(ACS_TO_DEL_D, "%1.0f") + "d " + string(ACS_TO_DEL_H, "%02.0f") + "h " + string(ACS_TO_DEL_M, "%02.0f") + "m" if ACS_TO_DEL_D >= 1 & ACS_TO_DEL_D < .
replace ACS_TO_DEL_DHM = "check" if ACS_TO_DEL_MIN < 0
label variable ACS_TO_DEL_DHM "ACS dose 1 to delivery, days hours minutes"
gen str7 ACS_TO_DEL_HHMM = string(floor(ACS_TO_DEL_MIN / 60), "%02.0f") + ":" + string(mod(ACS_TO_DEL_MIN, 60), "%02.0f") if ACS_TO_DEL_MIN >= 0 & ACS_TO_DEL_MIN < .
label variable ACS_TO_DEL_HHMM "ACS dose 1 to delivery, total HH:MM"

*--- Delivery shift -----------------------------------------------------------
gen    DEL_SHIFT = .
replace DEL_SHIFT = 1 if inrange(BDF_TM_DELIVERY_HH,  8, 13)
replace DEL_SHIFT = 2 if inrange(BDF_TM_DELIVERY_HH, 14, 19)
replace DEL_SHIFT = 3 if BDF_TM_DELIVERY_HH < 8 | BDF_TM_DELIVERY_HH >= 20
label values   DEL_SHIFT ADM_SHIFT_LABEL
label variable DEL_SHIFT "Delivery Shift"


*===============================================================================
* C5. GESTATIONAL AGE — PROVIDER ASSESSMENT
*===============================================================================

*--- GA in days at birth (BDF provider) ---------------------------------------
gen     GA_BIRTH = BDF_GA_WEEKS * 7       if BDF_GA_WEEKS < 80 & FORM_BDF == 1
replace GA_BIRTH = GA_BIRTH + BDF_GA_DAYS if BDF_GA_DAYS  < 8  & FORM_BDF == 1
label variable GA_BIRTH "Gestational age in days at birth using provider estimate"

*--- GA category at birth (BDF provider) --------------------------------------
gen     GA_BIRTH_CAT = . if FORM_BDF != 1
replace GA_BIRTH_CAT = 1 if GA_BIRTH >= 28*7 & GA_BIRTH  < 34*7
replace GA_BIRTH_CAT = 2 if GA_BIRTH >= 34*7 & GA_BIRTH  < 37*7
replace GA_BIRTH_CAT = 3 if GA_BIRTH >= 37*7 & GA_BIRTH  < 45*7
replace GA_BIRTH_CAT = 9 if GA_BIRTH >= 45*7 & FORM_BDF == 1
replace GA_BIRTH_CAT = 9 if GA_BIRTH <  28*7 & FORM_BDF == 1
label define GA_BIRTH_CAT 1 "<34 weeks" 2 "34-<37 weeks" 3 ">37 weeks" 9 "No Provider estimate", replace
label values   GA_BIRTH_CAT GA_BIRTH_CAT
label variable GA_BIRTH_CAT "Gestational age category at birth from provider BDF"

*--- GA in days at ACS Dose 1 (provider) --------------------------------------
gen     GA_ACS_DAY = ACS_GA_ADM_WEEKS1 * 7         if ACS_GA_ADM_WEEKS1 < 80
replace GA_ACS_DAY = GA_ACS_DAY + ACS_GA_ADM_DAYS1 if ACS_GA_ADM_DAYS1  < 8
label variable GA_ACS_DAY "Gestational age in days at dose 1 course 1, provider"

*--- GA category at ACS Dose 1 -----------------------------------------------
gen     GA_ACS_CAT = .
replace GA_ACS_CAT = 1 if GA_ACS_DAY >= 24*7 & GA_ACS_DAY  < 34*7
replace GA_ACS_CAT = 2 if GA_ACS_DAY >= 34*7 & GA_ACS_DAY  < 37*7
replace GA_ACS_CAT = 3 if GA_ACS_DAY >= 37*7 & GA_ACS_DAY  < 45*7
replace GA_ACS_CAT = 9 if GA_ACS_DAY >= 45*7
replace GA_ACS_CAT = 9 if GA_ACS_DAY  < 24*7
replace GA_ACS_CAT = 9 if GA_ACS_DAY == .
replace GA_ACS_CAT = . if FORM_ACS1  != 1
label define GA_ACS_CAT 1 "<34 weeks" 2 "34-<37 weeks" 3 ">37 weeks" 9 "No Provider estimate"
label values   GA_ACS_CAT GA_ACS_CAT
label variable GA_ACS_CAT "Gestational age (HCW) at dose 1, course 1"


*===============================================================================
* C6. GESTATIONAL AGE — EARLIEST USG
*===============================================================================

*--- USG availability flags ---------------------------------------------------
gen     EUSG_BDF_AVAIL = .
replace EUSG_BDF_AVAIL = 0 if FORM_BDF  == 1
replace EUSG_BDF_AVAIL = 1 if FORM_BDF  == 1 & BDF_DT_EARLY_USG != .
label define USG_AVL_BDF 0 "No BDF USG" 1 "BDF USG"
label values EUSG_BDF_AVAIL USG_AVL_BDF

gen     EUSG_ACS_AVAIL = .
replace EUSG_ACS_AVAIL = 0 if FORM_ACS1 == 1
replace EUSG_ACS_AVAIL = 1 if FORM_ACS1 == 1 & ACS_DT_EARLY_USG1 != . & ACS_GA_EARLYUSG_WKS1 != .
label define USG_AVL_ACS 0 "No ACS USG" 1 "ACS USG"
label values EUSG_ACS_AVAIL USG_AVL_ACS

gen     EUSG_AVAIL = 0
replace EUSG_AVAIL = 1 if EUSG_BDF_AVAIL == 1
replace EUSG_AVAIL = 1 if EUSG_ACS_AVAIL == 1
label define USG_AVL 0 "No USG available" 1 "USG available"
label values EUSG_AVAIL USG_AVL

*--- Earliest USG GA in days (BDF and ACS) ------------------------------------
gen     EARLYUSG_BDF_DAYS = BDF_GA_EARLYUSG_WKS * 7                  if BDF_GA_EARLYUSG_WKS < 60 & BDF_DT_EARLY_USG != .
replace EARLYUSG_BDF_DAYS = EARLYUSG_BDF_DAYS + BDF_GA_EARLYUSG_DAYS if BDF_GA_EARLYUSG_DAYS < 8  & BDF_DT_EARLY_USG != .
label variable EARLYUSG_BDF_DAYS "Gestational age in days at earliest USG (BDF)"

gen     EARLYUSG_ACS_DAYS = ACS_GA_EARLYUSG_WKS1 * 7                  if ACS_GA_EARLYUSG_WKS1 < 60 & ACS_DT_EARLY_USG1 != .
replace EARLYUSG_ACS_DAYS = EARLYUSG_ACS_DAYS + ACS_GA_EARLYUSG_DAYS1 if ACS_GA_EARLYUSG_DAYS1 < 8  & ACS_DT_EARLY_USG1 != .
label variable EARLYUSG_ACS_DAYS "Gestational age in days at earliest USG ACS course 1"

*--- Days from USG to delivery / ACS dose ------------------------------------
gen USG_DEL = BDF_DT_DELIVERY  - BDF_DT_EARLY_USG  if EUSG_BDF_AVAIL == 1
gen USG_ACS = ACS_DOSE1_DATE1  - ACS_DT_EARLY_USG1 if EUSG_ACS_AVAIL == 1

*--- GA at birth/ACS from earliest USG ----------------------------------------
gen     GA_BIRTH_EUSG = USG_DEL + EARLYUSG_BDF_DAYS ///
    if FORM_BDF==1 & BDF_DT_DELIVERY != . & BDF_DT_EARLY_USG != . & EARLYUSG_BDF_DAYS != .
label variable GA_BIRTH_EUSG "Gestational age in days at birth using the earliest USG"

gen     GA_ACS_EUSG = USG_ACS + EARLYUSG_ACS_DAYS ///
    if FORM_ACS1==1 & ACS_DT_EARLY_USG1 != . & ACS_DOSE1_DATE1 != . & EARLYUSG_ACS_DAYS != .
label variable GA_ACS_EUSG "Gestational age in days at ACS dose 1 using the earliest USG"

*--- GA at birth using ACS USG ------------------------------------------------
gen ACS_DEL_EUSG = BDF_DT_DELIVERY - ACS_DOSE1_DATE1 if ACS_DOSE1_DATE1 != .
gen     GA_AB_EUSG = ACS_DEL_EUSG + GA_ACS_EUSG if ACS_DEL_EUSG != . & GA_ACS_EUSG != .
label variable GA_AB_EUSG "Gestational age in days at birth using the earliest USG from ACS course 1"

*--- Invalid USG flags --------------------------------------------------------
gen     INVALID_BDF_USG = 0 if GA_BIRTH_EUSG <  7*24 & EUSG_BDF_AVAIL == 1
replace INVALID_BDF_USG = 1 if GA_BIRTH_EUSG >= 7*45 & EUSG_BDF_AVAIL == 1
label define INVALID_BDF_USG 0 "<168 days by EUSG" 1 ">=315 days by EUSG"
label values INVALID_BDF_USG INVALID_BDF_USG

gen     INVALID_ACS_USG = 0 if GA_AB_EUSG <  7*24 & EUSG_ACS_AVAIL == 1
replace INVALID_ACS_USG = 1 if GA_AB_EUSG >= 7*45 & EUSG_ACS_AVAIL == 1
label define INVALID_ACS_USG 0 "<168 days by EUSG" 1 ">=315 days by EUSG"
label values INVALID_ACS_USG INVALID_ACS_USG

*--- Replace impossible values with missing -----------------------------------
/*replace GA_BIRTH_EUSG = . if GA_BIRTH_EUSG <  7*8
replace GA_BIRTH_EUSG = . if GA_BIRTH_EUSG >= 7*45
replace GA_BIRTH_EUSG = . if USG_DEL       <  0

replace GA_ACS_EUSG   = . if GA_AB_EUSG    <  7*8
replace GA_ACS_EUSG   = . if GA_AB_EUSG    >= 7*45
replace GA_ACS_EUSG   = . if USG_ACS       <  0
replace USG_DEL       = . if USG_DEL       <  0
replace USG_ACS       = . if USG_ACS       <  0
*/

*--- GA category from earliest USG -------------------------------------------
gen     GA_BIRTH_CATU = .
replace GA_BIRTH_CATU = 1 if GA_BIRTH_EUSG <  7*34
replace GA_BIRTH_CATU = 2 if GA_BIRTH_EUSG >= 7*34 & GA_BIRTH_EUSG < 7*37
replace GA_BIRTH_CATU = 3 if GA_BIRTH_EUSG >= 7*37
replace GA_BIRTH_CATU = 9 if GA_BIRTH_EUSG == .    & FORM_BDF == 1
label define GA_BIRTH_CAT_EUSG 1 "<34 Weeks" 2 "34-37 Weeks" 3 ">37 Weeks" 9 "No USG"
label values   GA_BIRTH_CATU GA_BIRTH_CAT_EUSG
label variable GA_BIRTH_CATU "Gestational age at Birth from earliest USG"

gen     GA_ACS_CATU = . if FORM_ACS1 == .
replace GA_ACS_CATU = 1 if GA_ACS_EUSG <  7*34 & FORM_ACS1 == 1
replace GA_ACS_CATU = 2 if GA_ACS_EUSG >= 7*34 & GA_ACS_EUSG < 7*37 & FORM_ACS1 == 1
replace GA_ACS_CATU = 3 if GA_ACS_EUSG >= 7*37 & FORM_ACS1 == 1
replace GA_ACS_CATU = 9 if GA_ACS_EUSG == .    & FORM_ACS1 == 1
label define GA_ACS_CAT_EUSG 1 "<34 Weeks" 2 "34-37 Weeks" 3 ">37 Weeks" 9 "No USG"
label values   GA_ACS_CATU GA_ACS_CAT_EUSG
label variable GA_ACS_CATU "Gestational age at ACS from earliest USG"

*--- Earliest USG before 24 weeks (WHO preference) ----------------------------
gen     EARLYUSG_BDF_24 = .
replace EARLYUSG_BDF_24 = 1 if EARLYUSG_BDF_DAYS <  24*7
replace EARLYUSG_BDF_24 = 2 if EARLYUSG_BDF_DAYS >= 24*7
replace EARLYUSG_BDF_24 = 9 if EUSG_BDF_AVAIL == 0 & FORM_BDF == 1
label variable EARLYUSG_BDF_24 "Timing of Earliest USG in BDF (24 weeks)"

gen     EARLYUSG_ACS_24 = .
replace EARLYUSG_ACS_24 = 1 if EARLYUSG_ACS_DAYS <  24*7
replace EARLYUSG_ACS_24 = 2 if EARLYUSG_ACS_DAYS >= 24*7
replace EARLYUSG_ACS_24 = 9 if EUSG_ACS_AVAIL == 0 & FORM_ACS1 == 1
label variable EARLYUSG_ACS_24 "Timing of Earliest USG in ACS (24 weeks)"

label define USG24 1 "USG <24 weeks" 2 "USG ≥24 weeks" 9 "No USG"
label values EARLYUSG_BDF_24 EARLYUSG_ACS_24 USG24


*===============================================================================
* C7. LIVEBIRTHS AND DISCHARGE STATUS
*===============================================================================

gen     NUM_LIVEBIRTH = 0 if FORM_BDF == 1
replace NUM_LIVEBIRTH = 1                 if BDF_BIRTH_STATUS1 == 1
replace NUM_LIVEBIRTH = NUM_LIVEBIRTH + 1 if BDF_BIRTH_STATUS2 == 1
replace NUM_LIVEBIRTH = NUM_LIVEBIRTH + 1 if BDF_BIRTH_STATUS3 == 1
replace NUM_LIVEBIRTH = NUM_LIVEBIRTH + 1 if BDF_BIRTH_STATUS4 == 1
replace NUM_LIVEBIRTH = NUM_LIVEBIRTH + 1 if BDF_BIRTH_STATUS5 == 1
replace NUM_LIVEBIRTH = NUM_LIVEBIRTH + 1 if BDF_BIRTH_STATUS6 == 1

gen     NUM_LEFT_ALIVE = 0 if FORM_BDF == 1
replace NUM_LEFT_ALIVE = 1                  if BDF_BIRTH_STATUS1 == 1 & BDF_LEFT_STATUS1 != 3
replace NUM_LEFT_ALIVE = NUM_LEFT_ALIVE + 1 if BDF_BIRTH_STATUS2 == 1 & BDF_LEFT_STATUS2 != 3
replace NUM_LEFT_ALIVE = NUM_LEFT_ALIVE + 1 if BDF_BIRTH_STATUS3 == 1 & BDF_LEFT_STATUS3 != 3
replace NUM_LEFT_ALIVE = NUM_LEFT_ALIVE + 1 if BDF_BIRTH_STATUS4 == 1 & BDF_LEFT_STATUS4 != 3
replace NUM_LEFT_ALIVE = NUM_LEFT_ALIVE + 1 if BDF_BIRTH_STATUS5 == 1 & BDF_LEFT_STATUS5 != 3
replace NUM_LEFT_ALIVE = NUM_LEFT_ALIVE + 1 if BDF_BIRTH_STATUS6 == 1 & BDF_LEFT_STATUS6 != 3


*===============================================================================
* C8. MATERNAL DEATH AGE
*===============================================================================

gen MOTHER_AGE_DEATH_DAYS = NFU_MOTHER_DEATH_DATE - BDF_DT_DELIVERY ///
    if NFU_MOTHER_DEATH_DATE != .



*===============================================================================
* C10. ANC VISITS — RECODE OLDER ENTRIES TO NEW CATEGORIES (v2.2)
*===============================================================================

replace BDF_NUM_ANT_VISITS_CAT = 0 if BDF_NUM_ANT_VISITS_CAT == . & BDF_NUM_ANT_VISITS == 0
replace BDF_NUM_ANT_VISITS_CAT = 1 if BDF_NUM_ANT_VISITS_CAT == . & inrange(BDF_NUM_ANT_VISITS,  1,  3)
replace BDF_NUM_ANT_VISITS_CAT = 2 if BDF_NUM_ANT_VISITS_CAT == . & inrange(BDF_NUM_ANT_VISITS,  4,  7)
replace BDF_NUM_ANT_VISITS_CAT = 3 if BDF_NUM_ANT_VISITS_CAT == . & BDF_NUM_ANT_VISITS >= 8 & BDF_NUM_ANT_VISITS < 88
replace BDF_NUM_ANT_VISITS_CAT = 8 if BDF_NUM_ANT_VISITS_CAT == . & inrange(BDF_NUM_ANT_VISITS, 88, 99)
label define BDF_NUM_ANT_VISITS_CAT1 ///
    0 "Woman has no ANC visits" 1 "1–3 visits" 2 "4–7 visits" 3 "8+ visits" 8 "Missing"
label values BDF_NUM_ANT_VISITS_CAT BDF_NUM_ANT_VISITS_CAT1


*===============================================================================
* C11. VALUE LABELS
*===============================================================================

label define YESNONKNA 1 "Yes" 2 "No" 8 "NK" 9 "NA"

label values BDF_CONSENT          YESNONKNA
label values BDF_ACS_RECEIVED     YESNONKNA
label values BDF_ACUTE_BACT_INF   YESNONKNA
label values BDF_RESUSCITATION1   YESNONKNA
label values BDF_RESUSCITATION2   YESNONKNA
label values BDF_RESUSCITATION3   YESNONKNA
label values BDF_RESUSCITATION4   YESNONKNA
label values BDF_RESUSCITATION5   YESNONKNA
label values BDF_RESUSCITATION6   YESNONKNA
label values BDF_MNFU_CONSENT     YESNONKNA

label define BDF_BIRTH_STATUS 1 "Liveborn" 2 "Stillborn" 8 "NK" 9 "NA"
label values BDF_BIRTH_STATUS1 BDF_BIRTH_STATUS
label values BDF_BIRTH_STATUS2 BDF_BIRTH_STATUS
label values BDF_BIRTH_STATUS3 BDF_BIRTH_STATUS
label values BDF_BIRTH_STATUS4 BDF_BIRTH_STATUS
label values BDF_BIRTH_STATUS5 BDF_BIRTH_STATUS
label values BDF_BIRTH_STATUS6 BDF_BIRTH_STATUS

label define BDF_MODE_DELIVERY ///
    1 "Vaginal" 2 "C-section (unspecified)" ///
    3 "Emergency C-section" 4 "Planned C-section" 8 "NK"
label values BDF_MODE_DELIVERY1 BDF_MODE_DELIVERY
label values BDF_MODE_DELIVERY2 BDF_MODE_DELIVERY
label values BDF_MODE_DELIVERY3 BDF_MODE_DELIVERY
label values BDF_MODE_DELIVERY4 BDF_MODE_DELIVERY
label values BDF_MODE_DELIVERY5 BDF_MODE_DELIVERY
label values BDF_MODE_DELIVERY6 BDF_MODE_DELIVERY

label define BDF_ANC_PATIENT_STATUS 1 "Booked" 2 "Un-booked" 8 "NK" 9 "NA"
label values BDF_ANC_PATIENT_STATUS BDF_ANC_PATIENT_STATUS

label define BDF_PLACE_ACS ///
    1 "Current facility" 2 "Other in NOC" 3 "Other outside NOC" 8 "NK" 9 "NA"
label values BDF_PLACE_ACS BDF_PLACE_ACS

label define BDF_PT_BIRTH_INDICTN ///
    1 "PPROM" 2 "Spontaneous preterm labour" 3 "Pre-eclampsia" ///
    4 "Antepartum haemorrhage" 5 "Other" 8 "NK" 9 "NA"
label values BDF_PT_BIRTH_INDICTN BDF_PT_BIRTH_INDICTN

label define BDF_FHS 1 "FHS present" 2 "FHS absent" 3 "Not documented" 8 "NK" 9 "NA"
label values BDF_FHS BDF_FHS

label define BDF_LEFT_STATUS ///
    1 "Alive in Postnatal Ward" ///
    2 "Referred to NICU (Current)" ///
    3 "Dead" ///
    4 "Discharged" ///
    5 "Referred to NICU (other)" ///
    6 "Alive in another ward for extra newborn care" ///
    8 "NK" 9 "NA"
label values BDF_LEFT_STATUS1 BDF_LEFT_STATUS
label values BDF_LEFT_STATUS2 BDF_LEFT_STATUS
label values BDF_LEFT_STATUS3 BDF_LEFT_STATUS
label values BDF_LEFT_STATUS4 BDF_LEFT_STATUS
label values BDF_LEFT_STATUS5 BDF_LEFT_STATUS
label values BDF_LEFT_STATUS6 BDF_LEFT_STATUS

label define SEX 1 "Female" 2 "Male" 3 "Undetermined" 8 "NK" 9 "NA"
label values BDF_SEX1 SEX
label values BDF_SEX2 SEX
label values BDF_SEX3 SEX
label values BDF_SEX4 SEX
label values BDF_SEX5 SEX
label values BDF_SEX6 SEX

label define TRIMM 1 "1st" 2 "2nd" 3 "3rd" 8 "NK" 9 "NA"
label values BDF_TRIM_1STANC_VISIT TRIMM

label define NUM_LEFT_ALIVE_LABEL ///
    1 "Alive in Postnatal Ward" ///
    2 "Referred to NICU/SNCU in current facility" ///
    3 "Dead" ///
    4 "Discharged" ///
    5 "Referred to NICU/SNCU in another facility" ///
    6 "Alive in another ward for extra newborn care"
label values NUM_LEFT_ALIVE NUM_LEFT_ALIVE_LABEL

label define NFU_INTERVIEW_DONE 1 "Yes" 3 "Lost to follow-up (60 days)"
label values NFU_INTERVIEW_DONE NFU_INTERVIEW_DONE

label define NFU_TYPE_INTERVIEW 1 "Telephonic" 2 "Home visit" 3 "Other" 7 "Missing" 9 "Missing (legacy)"
label values NFU_TYPE_INTERVIEW NFU_TYPE_INTERVIEW

label define NFU_INFORMANT 1 "Mother" 2 "Other family member" 3 "Other" 7 "Missing" 9 "Missing (legacy)"
label values NFU_INFORMANT NFU_INFORMANT

label define NFU_MOTHER_READMIT_RSN 1 "Infection/Fever" 2 "Other" 8 "NK" 9 "NA"
label values NFU_MOTHER_READMIT_RSN NFU_MOTHER_READMIT_RSN

label define NFU_VITAL_STATUS 1 "Alive" 2 "Dead" 8 "NK" 9 "NA"
label values NFU_B1_VITAL_STATUS NFU_VITAL_STATUS
label values NFU_B2_VITAL_STATUS NFU_VITAL_STATUS
label values NFU_B3_VITAL_STATUS NFU_VITAL_STATUS
label values NFU_B4_VITAL_STATUS NFU_VITAL_STATUS
label values NFU_B5_VITAL_STATUS NFU_VITAL_STATUS
label values NFU_B6_VITAL_STATUS NFU_VITAL_STATUS

label define NFU_DEATH_PLACE 1 "Facility" 2 "In transit" 3 "Community/Home" 8 "NK" 9 "NA"
label values NFU_B1_DEATH_PLACE NFU_DEATH_PLACE
label values NFU_B2_DEATH_PLACE NFU_DEATH_PLACE
label values NFU_B3_DEATH_PLACE NFU_DEATH_PLACE
label values NFU_B4_DEATH_PLACE NFU_DEATH_PLACE
label values NFU_B5_DEATH_PLACE NFU_DEATH_PLACE
label values NFU_B6_DEATH_PLACE NFU_DEATH_PLACE

label define NFU_DEATH_LOCATION ///
    1 "Labour room" 2 "Gyn/postnatal ward" ///
    3 "Neonatal care unit/SNCU/Nursery" 4 "Other" 8 "NK" 9 "NA"
label values NFU_B1_DEATH_LOCATION NFU_DEATH_LOCATION
label values NFU_B2_DEATH_LOCATION NFU_DEATH_LOCATION
label values NFU_B3_DEATH_LOCATION NFU_DEATH_LOCATION
label values NFU_B4_DEATH_LOCATION NFU_DEATH_LOCATION
label values NFU_B5_DEATH_LOCATION NFU_DEATH_LOCATION
label values NFU_B6_DEATH_LOCATION NFU_DEATH_LOCATION

label values NFU_MOTHER_ALIVE    YESNONKNA
label values NFU_MOTHER_READMIT  YESNONKNA
label values NFU_B1_SNCU         YESNONKNA
label values NFU_B2_SNCU         YESNONKNA
label values NFU_B3_SNCU         YESNONKNA
label values NFU_B4_SNCU         YESNONKNA
label values NFU_B5_SNCU         YESNONKNA
label values NFU_B6_SNCU         YESNONKNA

*--- P2B-specific labels ------------------------------------------------------
label values BDF_ANTIBIOTICS              YESNONKNA
label values BDF_ANTIB_PPROM              YESNONKNA
label values BDF_ANTIB_CS                 YESNONKNA
label values BDF_ANTIB_OTHER              YESNONKNA
label values BDF_MAGNESIUM_SUL            YESNONKNA
label values BDF_MAG_NEURO                YESNONKNA
label values BDF_MAG_SPE                  YESNONKNA
label values BDF_MAG_OTHER                YESNONKNA
label values ACS_TOCOLYTICS1              YESNONKNA
label values ACS_SIGNS_ACUTE_INFECTION1   YESNONKNA
label values BDF_TOCOLYTICS               YESNONKNA

label values ACS_FHS1        BDF_FHS
label values ACS_PRIM_DIAGN1 BDF_PT_BIRTH_INDICTN

label define ACS_OUTCOME_ADM ///
    1 "No delivery (Discharged/LAMA alive prior to delivery)" ///
    2 "Delivered" ///
    3 "Referred to a higher-level facility" ///
    4 "Maternal death" ///
    5 "Miscarriage/Abortion" ///
    6 "Remained in the facility for another treatment" ///
    8 "NK"
label values ACS_OUTCOME_ADM1 ACS_OUTCOME_ADM

label define BINARY  0 "No" 1 "Yes"
label define BINARY1 2 "No" 1 "Yes"
label values EUSG_AVAIL BINARY
label values BDF_LCG    BINARY1

*--- Drop test-version data ---------------------------------------------------
drop if BDF_DT_ADM < mdy(6, 3, 2025)


*===============================================================================
* C13. ACS DELIVERY STATUS AND CROSS-FORM CONSISTENCY FLAGS
*===============================================================================

*--- Delivered within / outside NOC -------------------------------------------
gen     DELIVERY_STATUS = 0 if FORM_ACS1 == 1
replace DELIVERY_STATUS = 1 if FORM_ACS1 == 1 & FORM_BDF == 1
label define DELIVERY_STATUS1 1 "Delivered Within NOC" 0 "Delivered Outside NOC"
label values DELIVERY_STATUS DELIVERY_STATUS1

*--- ACS receipt variables (from BDF) ----------------------------------------
gen RECV_ACS_BDF = (BDF_ACS_RECEIVED == 1) if FORM_BDF == 1
replace RECV_ACS_BDF = . if FORM_BDF != 1
label variable RECV_ACS_BDF "ACS information recorded in delivery register"

gen RECV_ACS_NOC_BDF     = (RECV_ACS_BDF  == 1 & inrange(BDF_PLACE_ACS, 1, 2))
gen RECV_ACS_CURRENT_BDF = (RECV_ACS_BDF  == 1 & BDF_PLACE_ACS == 1)
gen RECV_ACS_PERI_BDF    = (RECV_ACS_BDF  == 1 & BDF_PLACE_ACS == 2)
gen RECV_ACS_OUT_NOC_BDF = (RECV_ACS_BDF  == 1 & BDF_PLACE_ACS == 3)

label variable RECV_ACS_NOC_BDF     "Received ACS in NOC recorded in delivery register"
label variable RECV_ACS_CURRENT_BDF "Received ACS in Current Facility recorded in delivery register"
label variable RECV_ACS_PERI_BDF    "Received ACS in Peripheral Facility recorded in delivery register"
label variable RECV_ACS_OUT_NOC_BDF "Received ACS outside NOC in delivery register"

gen ACS_ADMINISTRATION = (FORM_ACS1 == 1)
label variable ACS_ADMINISTRATION "Received records in the ACS Register"

*--- ACS–BDF consistency flag (categorical) -----------------------------------
gen ACS_ACROSS = .
label variable ACS_ACROSS "ACS–BDF consistency flags"

replace ACS_ACROSS = 1 if FORM_BDF != 1             & ACS_ADMINISTRATION == 1 & ACS_DT >= mdy(9,1,2025)
replace ACS_ACROSS = 2 if BDF_ACS_RECEIVED == 2     & ACS_ADMINISTRATION == 1 & ACS_DT >= mdy(9, 1,2025)
replace ACS_ACROSS = 3 if RECV_ACS_CURRENT_BDF == 1 & ACS_ADMINISTRATION == 1 & HOSPNUM_ACS1 != HOSPNUM_BDF & ACS_DT >= mdy(9,1,2025)
replace ACS_ACROSS = 4 if RECV_ACS_PERI_BDF    == 1 & ACS_ADMINISTRATION == 1 & HOSPNUM_ACS1 == HOSPNUM_BDF & ACS_DT >= mdy(9,1,2025)
replace ACS_ACROSS = 5 if RECV_ACS_NOC_BDF     == 1 & ACS_ADMINISTRATION == 0 & BDF_DT_DELIVERY >= mdy(10,1,2025)
label define ACS_BDF_FLAG_LBL ///
    1 "ACS given but no BDF (Delivered outside NOC)" ///
    2 "ACS given but BDF says not received" ///
    3 "ACS given in current facility (BDF),(ACS) hospital different" ///
    4 "ACS given in peripheral facility (BDF),(ACS) hospital different" ///
    5 "ACS received in NOC (BDF) but ACS form missing"  ///
	
label values ACS_ACROSS ACS_BDF_FLAG_LBL

*--- ACS doses before 30 August 2025 are now cleared in section B2 (ACS_WIDE) -
*    instead of dropped here, so BDF/NFU data for that PID is no longer lost.


*===============================================================================
* C14. SAVE FULL WIDE DATA
*===============================================================================

*--- Drop excluded clusters ---------------------------------------------------
gen     DROP_CLUSTER = 0
replace DROP_CLUSTER = 1 if inlist(CLUST_NUM, 5, 9, 11, 12)
drop if DROP_CLUSTER == 1
drop if HOSPNUM_BDF >= 2 & HOSPNUM_BDF <= 4 & CLUST_NUM == 10

keep if PID != ""
replace APP = "" if BDF_DT_DELIVERY < mdy(9,1,2025) & APP == "P2B"
keep if YYYY>=2026

*--- PRETERM_RULE: form skip logic for BDF questions 3d-3h (wide format) ---------
*    GA at birth < 37 weeks OR any birth weight <= 2000 g (weights 1-4)

* Make sure all four weights are numbers (does nothing if they already are)
capture destring BDF_BIRTH_WEIGHT1, replace force
capture destring BDF_BIRTH_WEIGHT2, replace force
capture destring BDF_BIRTH_WEIGHT3, replace force
capture destring BDF_BIRTH_WEIGHT4, replace force

gen byte PRETERM_RULE = 0

replace PRETERM_RULE = 1 if STATUS == 1 & !missing(BDF_GA_WEEKS)       & BDF_GA_WEEKS < 37
replace PRETERM_RULE = 1 if STATUS == 1 & !missing(BDF_BIRTH_WEIGHT1)  & BDF_BIRTH_WEIGHT1 <= 2000
replace PRETERM_RULE = 1 if STATUS == 1 & !missing(BDF_BIRTH_WEIGHT2)  & BDF_BIRTH_WEIGHT2 <= 2000
replace PRETERM_RULE = 1 if STATUS == 1 & !missing(BDF_BIRTH_WEIGHT3)  & BDF_BIRTH_WEIGHT3 <= 2000
replace PRETERM_RULE = 1 if STATUS == 1 & !missing(BDF_BIRTH_WEIGHT4)  & BDF_BIRTH_WEIGHT4 <= 2000

label define PRETERM_RULE_LBL 0 "Not preterm / not low weight" 1 "GA<37 wk or weight<=2000 g"
label values PRETERM_RULE PRETERM_RULE_LBL
label variable PRETERM_RULE "Preterm rule (GA<37 or any weight<=2000g); opens BDF 3d-3h"


save   "$proc/Full_integerated_database_analysis_P2.dta", replace
export delimited using "$pbi/Full_integerated_database_analysis_P2.csv", nolabel replace


********************************************************************************
*
*   LONG FORMAT — KEY VARIABLES
*
********************************************************************************

count if FORM_BDF != 1
display as text "Records with no BDF form dropped before reshape long: " r(N)
tab FORM_ACS1 FORM_NFU if FORM_BDF != 1, missing

drop if FORM_BDF != 1

*--- Exclude records with unknown fetus count ---------------------------------
drop if BDF_NUM_FETUS == 8

*--- Rename NFU variables to fit long format ----------------------------------
foreach suffix in VITAL_STATUS DEATH_PLACE DEATH_DATE SNCU SNCU_NUM DEATH_LOCATION {
    forvalues b = 1/6 {
        capture rename NFU_B`b'_`suffix' NFU_`suffix'`b'
    }
}

*--- Fix tostring for multi-character baby IDs --------------------------------
foreach var of varlist BDF_CHILD_ID3 BDF_CHILD_ID4 BDF_CHILD_ID5 BDF_CHILD_ID6 {
    tostring `var', replace format("%11.1f") force
}

foreach b of numlist 1/3 {
    foreach a of numlist 1/5 {
        tostring NFU_SNCU_HOSP_ADM`a'_B`b', replace format("%9.0g") force
    }
}

*--- Reshape long (one row per baby) ------------------------------------------
reshape long ///
    BDF_CHILD_ID BDF_BIRTH_ORDER BDF_MODE_DELIVERY BDF_BIRTH_STATUS ///
    BDF_BIRTH_WEIGHT BDF_SEX BDF_RESUSCITATION BDF_LEFT_STATUS ///
    NFU_VITAL_STATUS NFU_DEATH_PLACE NFU_DEATH_DATE NFU_DEATH_LOCATION ///
    NFU_KMC NFU_KMC_FAC NFU_BREASTFED NFU_BREASTFED_FAC ///
    NFU_SNCU NFU_SNCU_NUM ///
    NFU_SNCU_ID_ADM1_B NFU_SNCU_HOSP_ADM1_B ///
    NFU_SNCU_ID_ADM2_B NFU_SNCU_HOSP_ADM2_B ///
    NFU_SNCU_ID_ADM3_B NFU_SNCU_HOSP_ADM3_B ///
    NFU_SNCU_ID_ADM4_B NFU_SNCU_HOSP_ADM4_B ///
    NFU_SNCU_ID_ADM5_B NFU_SNCU_HOSP_ADM5_B, ///
    i(PID) j(BABY_NUM)
label variable BABY_NUM "Birth order"

*--- Rename SNCU variables to drop _B suffix ----------------------------------
forvalues a = 1/5 {
    rename NFU_SNCU_ID_ADM`a'_B   NFU_SNCU_ID_ADM`a'
    rename NFU_SNCU_HOSP_ADM`a'_B NFU_SNCU_HOSP_ADM`a'
    label variable NFU_SNCU_HOSP_ADM`a' "SNCU admission `a' hospital"
}

*--- Re-apply labels to long variables ----------------------------------------
label values BDF_SEX           SEX
label value  BDF_MODE_DELIVERY BDF_MODE_DELIVERY
label values NFU_VITAL_STATUS  NFU_VITAL_STATUS
label values NFU_DEATH_PLACE   NFU_DEATH_PLACE


*--- Drop empty baby records --------------------------------------------------
drop if FORM_BDF == 1 & BDF_BIRTH_STATUS == . & BDF_BIRTH_WEIGHT == .
drop if BDF_BIRTH_STATUS == 9

*--- Drop extra ACS/NFU rows from long format (keep BABY_NUM == 1 only) ------
drop if FORM_BDF != 1 & FORM_ACS1 == 1 & BABY_NUM > 1
drop if FORM_BDF != 1 & FORM_NFU  == 1 & BABY_NUM > 1

drop if PID == ""


*===============================================================================
* D1. VARIABLE LABELS — BDF
*===============================================================================

label variable BDF_CONSENT              "Verbal consent for delivery register"
label variable BDF_DATE                 "Date of register completion"
label variable BDF_DT_ADM              "1a. Date of admission"
label variable BDF_TM_ADM_HH           "1b. Time of admission (hours)"
label variable BDF_TM_ADM_MM           "1b. Time of admission (minutes)"
label variable BDF_AGE                 "2a. Age"
label variable BDF_NUM_PRV_DEL         "2b. Number of previous deliveries"
label variable BDF_NUM_ANT_VISITS      "2c. Number of antenatal visits"
label variable BDF_TRIM_1STANC_VISIT   "2d1. Trimester of first ANC visit"
label variable BDF_ANC_PATIENT_STATUS  "2d2. Patient status at delivery facility"
label variable BDF_ACS_RECEIVED        "2e. Woman received ACS anywhere during current pregnancy?"
label variable BDF_PLACE_ACS           "2f. Hospital of ACS"
label variable BDF_FHS                 "2g. Fetal heart sounds on admission"
label variable BDF_DT_EARLY_USG        "3a. Date of earliest USG"
label variable BDF_GA_EARLYUSG_WKS     "3a.w. Weeks at earliest USG"
label variable BDF_GA_EARLYUSG_DAYS    "3a.d. Days at earliest USG"
label variable BDF_GA_WEEKS            "3b.w. Weeks"
label variable BDF_GA_DAYS             "3b.d. Days"
label variable BDF_DT_LMP              "3d. Date of LMP"
label variable BDF_ACUTE_BACT_INF      "3d. Signs of chorioamnionitis / other severe acute bacterial infection at time of birth"
label variable BDF_PT_BIRTH_INDICTN    "3e. Main reason for preterm birth (provider assessment)"
label variable BDF_ANTIBIOTICS         "3f1. Antibiotics used antenatally"
label variable BDF_MAGNESIUM_SUL       "3g1. Magnesium sulfate used antenatally"
label variable BDF_DT_DELIVERY         "4a. Delivery date"
label variable BDF_TM_DELIVERY_HH      "4b. Delivery time (hours)"
label variable BDF_TM_DELIVERY_MM      "4b. Delivery time (minutes)"
label variable BDF_NUM_FETUS           "4c. Number of neonates"
label variable BDF_MODE_DELIVERY       "5a. Mode of delivery"
label variable BDF_BIRTH_STATUS        "5b. Baby born alive"
label variable BDF_BIRTH_WEIGHT        "5c. Birth weight (grams)"
label variable BDF_SEX                 "5d. Sex"
label variable BDF_RESUSCITATION       "5e. Neonatal resuscitation (bag & mask) at birth"
label variable BDF_LEFT_STATUS         "5f. Status of newborn when mother left delivery room"


*===============================================================================
* D2. VARIABLE LABELS — MNFU
*===============================================================================

label variable BDF_MNFU_CONSENT         "6. Verbal consent for maternal & neonatal follow-up"
label variable NFU_DT_FILL              "1. Date of filling the form"
label variable NFU_INTERVIEW_DONE       "2. Could the interview be done?"
label variable NFU_TYPE_INTERVIEW       "3a. Type of interview"
label variable NFU_INFORMANT            "3b. Informant"
label variable NFU_MOTHER_ALIVE         "3c. Was the mother discharged alive after birth?"
label variable NFU_MOTHER_READMIT       "4a. Was the mother readmitted to hospital after discharge?"
label variable NFU_MOTHER_READMIT_DT    "4b. Date of the first readmission"
label variable NFU_MOTHER_READMIT_RSN   "4c. Main reason for rehospitalisation"
label variable BABY_ID1                 "0.7.1 Baby's ID-1"
label variable NFU_KMC                  "5a_1. Did baby receive KMC at any point up to 28 days of life?"
label variable NFU_KMC_FAC              "5a2_1. Did the baby receive KMC before discharge from the birthing facility?"
label variable NFU_BREASTFED            "5b_1. Was the baby exclusively breastfed until 28 days of life?"
label variable NFU_BREASTFED_FAC        "Q5c_1. Was the baby fed with mother's own milk before discharge from the birthing facility?"
label variable NFU_VITAL_STATUS         "6a. Vital status of baby at time of interview"
label variable NFU_DEATH_DATE           "6b. Date of death"
label variable NFU_DEATH_PLACE          "6c. Place of death"


*===============================================================================
* D3. VARIABLE LABELS — ACS (forvalues loop for 3 courses)
*===============================================================================

forvalues i = 1/3 {
    label variable ACS_DT_EARLY_USG`i'         "`i'a. Date of earliest USG"
    label variable ACS_GA_EARLYUSG_WKS`i'       "`i'a.w. Weeks at earliest USG"
    label variable ACS_GA_EARLYUSG_DAYS`i'      "`i'a.d. Days at earliest USG"
    label variable ACS_DT_LMP`i'                "`i'b. Date of LMP"
    label variable ACS_GA_ADM_WEEKS`i'          "`i'c.w. Weeks"
    label variable ACS_GA_ADM_DAYS`i'           "`i'c.d. Days"
    label variable ACS_PRIM_DIAGN`i'            "`i'd. Primary diagnosis at admission"
    label variable ACS_FHS`i'                   "`i'e. Any foetal heart sounds on admission"
    label variable ACS_SIGNS_ACUTE_INFECTION`i' "`i'f. Signs of chorioamnionitis / other severe acute bacterial infection at time of ACS"
    label variable ACS_DOSE1_DATE`i'            "`i'g. Date of Dose 1"
    label variable ACS_DOSE1_HH`i'              "`i'h. Time of Dose 1 (HH)"
    label variable ACS_DOSE1_MM`i'              "`i'i. Time of Dose 1 (MM)"
    label variable ACS_DOSE_MG`i'               "`i'j. Dose (mg per dose)"
    label variable ACS_DOSES_TOTAL`i'           "`i'k. Total number of doses in this admission"
    label variable ACS_DOSE_INTERVAL`i'         "`i'l. Time between each dose (hours)"
    label variable ACS_TOCOLYTICS`i'            "`i'm. Nifedipine for tocolysis given"
    label variable ACS_OUTCOME_ADM`i'           "`i'n. Outcome of admission"
}


*===============================================================================
* D4. GA CATEGORISATION — PROVIDER + BIRTHWEIGHT FALLBACK
*===============================================================================

gen     GA_BIRTH_CAT_BW = .
replace GA_BIRTH_CAT_BW = 1 if GA_BIRTH >= 28*7 & GA_BIRTH  < 34*7
replace GA_BIRTH_CAT_BW = 2 if GA_BIRTH >= 34*7 & GA_BIRTH  < 37*7
replace GA_BIRTH_CAT_BW = 3 if GA_BIRTH >= 37*7 & GA_BIRTH  < 45*7
replace GA_BIRTH_CAT_BW = 1 if GA_BIRTH == .    & BDF_BIRTH_WEIGHT <= 1500 
replace GA_BIRTH_CAT_BW = 2 if GA_BIRTH == .    & BDF_BIRTH_WEIGHT >  1500 
replace GA_BIRTH_CAT_BW = 3 if GA_BIRTH == .    & BDF_BIRTH_WEIGHT >  2000 & BDF_BIRTH_WEIGHT < 8000
replace GA_BIRTH_CAT_BW = 9 if GA_BIRTH == .    & BDF_BIRTH_WEIGHT == . & FORM_BDF == 1
label define GA_BIRTH_CAT_BW ///
    1 "EPT" 2 "LPT" 3 "TERM" 9 "No Provider estimate or birthweight"
label values   GA_BIRTH_CAT_BW GA_BIRTH_CAT_BW
label variable GA_BIRTH_CAT_BW "Provider GA at birth & birthweight"

*--- GA from ACS EUSG at birth ------------------------------------------------
gen     GA_AB_CAT = 0
replace GA_AB_CAT = 1 if GA_AB_EUSG <  34*7 & FORM_ACS1 == 1
replace GA_AB_CAT = 2 if GA_AB_EUSG >= 34*7 & GA_AB_EUSG < 37*7 & FORM_ACS1 == 1
replace GA_AB_CAT = 3 if GA_AB_EUSG >= 37*7 & FORM_ACS1 == 1
replace GA_AB_CAT = 9 if GA_ACS_EUSG == .
replace GA_AB_CAT = . if FORM_ACS1  != 1
label define GA_AB_CAT 1 "<34 Weeks" 2 "34-37 Weeks" 3 ">37 Weeks" 9 "No USG"
label values   GA_AB_CAT GA_AB_CAT
label variable GA_AB_CAT "Gestational age at birth using earliest USG at ACS D1"

*--- Assess which form has the more reliable/earlier EUSG ---------------------
gen     GA_AB_ASSESS = . if FORM_ACS1 != 1
replace GA_AB_ASSESS = 0 if ACS_DT_EARLY_USG1  > BDF_DT_EARLY_USG & GA_ACS_EUSG   != .
replace GA_AB_ASSESS = 1 if ACS_DT_EARLY_USG1  < BDF_DT_EARLY_USG & GA_BIRTH_EUSG != .
replace GA_AB_ASSESS = 2 if GA_ACS_EUSG        != . & GA_BIRTH_EUSG == .
replace GA_AB_ASSESS = 3 if GA_ACS_EUSG        == . & GA_BIRTH_EUSG != .
replace GA_AB_ASSESS = 4 if ACS_DT_EARLY_USG1  == BDF_DT_EARLY_USG & EUSG_AVAIL != 0
replace GA_AB_ASSESS = 5 if GA_ACS_EUSG        == . & GA_BIRTH_EUSG == .
label define GA_AB_ASSESS ///
    0 "EUSG at ACS later than EUSG at birth" ///
    1 "EUSG at ACS earlier than EUSG at birth" ///
    2 "Earliest USG only recorded at ACS" ///
    3 "Earliest USG only recorded at birth" ///
    4 "Same EUSG on ACS and BDF form" ///
    5 "No EUSG on ACS or BDF Form"
label values   GA_AB_ASSESS GA_AB_ASSESS
label variable GA_AB_ASSESS "Assessing the reliable earliest USG in both forms"

*--- Final GA in days: BDF earliest USG first; ACS earliest USG only as a ----
*    fallback when BDF has none at all (aligned to WHO TCU protocol update
*    2026-08-17 -- previously used GA_AB_ASSESS to prefer whichever of the
*    two forms had the genuinely earlier scan, even when BDF had one)
gen     GA_EUSG_DAYS = GA_BIRTH_EUSG
replace GA_EUSG_DAYS = GA_AB_EUSG if GA_BIRTH_EUSG == . & GA_AB_EUSG != .
label variable GA_EUSG_DAYS "Gestational age in days from earliest USG (BDF first, ACS fallback if BDF missing)"

*--- Earliest USG timing from reliable source ---------------------------------
gen     EARLY_USG_24 = EARLYUSG_BDF_24
replace EARLY_USG_24 = EARLYUSG_ACS_24 if GA_AB_ASSESS == 1
replace EARLY_USG_24 = EARLYUSG_ACS_24 if GA_AB_ASSESS == 2
label variable EARLY_USG_24 "Earliest USG based on reliable USG source"

*--- GA category from reliable EUSG only --------------------------------------
gen     GA_BIRTH_CAT_EUSG_CX = 0
replace GA_BIRTH_CAT_EUSG_CX = 1 if GA_EUSG_DAYS <  7*34
replace GA_BIRTH_CAT_EUSG_CX = 2 if GA_EUSG_DAYS >= 7*34 & GA_EUSG_DAYS < 7*37
replace GA_BIRTH_CAT_EUSG_CX = 3 if GA_EUSG_DAYS >= 7*37
replace GA_BIRTH_CAT_EUSG_CX = 9 if GA_EUSG_DAYS == .
label define GA_BIRTH_CAT_EUSG_CX 1 "<34 weeks" 2 "34-<37 weeks" 3 ">=37 weeks" 9 "No USG"
label values   GA_BIRTH_CAT_EUSG_CX GA_BIRTH_CAT_EUSG_CX
label variable GA_BIRTH_CAT_EUSG_CX "Gestational age categorisation based on reliable USG only"

*--- GA category from reliable EUSG with birthweight fallback ----------------
gen     GA_BIRTH_EUSG_BW = .
replace GA_BIRTH_EUSG_BW = 1 if GA_EUSG_DAYS <  7*34
replace GA_BIRTH_EUSG_BW = 2 if GA_EUSG_DAYS >= 7*34 & GA_EUSG_DAYS < 7*37
replace GA_BIRTH_EUSG_BW = 3 if GA_EUSG_DAYS >= 7*37 & GA_EUSG_DAYS != .
replace GA_BIRTH_EUSG_BW = 1 if GA_EUSG_DAYS == . & BDF_BIRTH_WEIGHT <= 1500
replace GA_BIRTH_EUSG_BW = 2 if GA_EUSG_DAYS == . & BDF_BIRTH_WEIGHT >  1500
replace GA_BIRTH_EUSG_BW = 3 if GA_EUSG_DAYS == . & BDF_BIRTH_WEIGHT >  2000 & BDF_BIRTH_WEIGHT != .
replace GA_BIRTH_EUSG_BW = 9 if GA_BIRTH_EUSG_BW == . & FORM_BDF == 1
label define GA_BIRTH_EUSG_BW 1 "EPT" 2 "LPT" 3 "Term" 9 "No USG or BW"
label values   GA_BIRTH_EUSG_BW GA_BIRTH_EUSG_BW
label variable GA_BIRTH_EUSG_BW "Gestational age categorisation based on reliable USG, birthweight fallback"

*--- Final 4-category GA (including extremely early preterm) ------------------
*    Rebuilt to match WHO TCU protocol update 2026-08-17: direct 4-tier split
*    on GA_EUSG_DAYS, with a birthweight fallback that mirrors the same 4
*    bands one-for-one (previously the birthweight fallback was only 3-tier
*    via GA_BIRTH_EUSG_BW, with EEPT handled as a separate <1000g override).
gen     GEST_CAT_4 = .
replace GEST_CAT_4 = 0 if GA_EUSG_DAYS >= 0    & GA_EUSG_DAYS < 28*7
replace GEST_CAT_4 = 1 if GA_EUSG_DAYS >= 28*7 & GA_EUSG_DAYS < 34*7
replace GEST_CAT_4 = 2 if GA_EUSG_DAYS >= 34*7 & GA_EUSG_DAYS < 37*7
replace GEST_CAT_4 = 3 if GA_EUSG_DAYS >= 37*7 & GA_EUSG_DAYS != .
replace GEST_CAT_4 = 0 if missing(GEST_CAT_4) & BDF_BIRTH_WEIGHT <  1000 & BDF_BIRTH_WEIGHT != .
replace GEST_CAT_4 = 1 if missing(GEST_CAT_4) & BDF_BIRTH_WEIGHT >= 1000 & BDF_BIRTH_WEIGHT <= 1500
replace GEST_CAT_4 = 2 if missing(GEST_CAT_4) & BDF_BIRTH_WEIGHT >  1500 & BDF_BIRTH_WEIGHT <= 2000
replace GEST_CAT_4 = 3 if missing(GEST_CAT_4) & BDF_BIRTH_WEIGHT >  2000 & BDF_BIRTH_WEIGHT <  8000
replace GEST_CAT_4 = 9 if missing(GEST_CAT_4) & FORM_BDF == 1
label define GEST_CAT_4 0 "EEPT" 1 "EPT" 2 "LPT" 3 "TERM" 9 "No USG/BW"
label values   GEST_CAT_4 GEST_CAT_4
label variable GEST_CAT_4 "Final GA categorisation based on earliest EUSG or BW"

*--- EPT detection (provider vs USG) -----------------------------------------
gen     DETECT_EPT = 1 if GA_BIRTH_CAT == 1 & GA_BIRTH_CAT_EUSG_CX == 1
replace DETECT_EPT = 0 if GA_BIRTH_CAT != 1 & GA_BIRTH_CAT_EUSG_CX == 1
label define DETECT 0 "Misclassified EPT" 1 "Assessed EPT"
label values DETECT DETECT_EPT

*--- EPT detection (provider vs USG) -----------------------------------------
gen     DETECT_PRETERM = 1 if GA_BIRTH_CAT <= 2 & GA_BIRTH_CAT_EUSG_CX <= 2
replace DETECT_PRETERM = 0 if GA_BIRTH_CAT == 3 & GA_BIRTH_CAT_EUSG_CX <= 2
label define DETECT1 0 "Misclassified Preterm" 1 "Assessed Preterm"
label values DETECT_PRETERM DETECT1 

*===============================================================================
* D5. WEEK VARIABLES
*===============================================================================

gen WEEKS_BDF_EUSG = floor(GA_BIRTH_EUSG / 7)  // BDF earliest USG only
gen WEEKS_BDF_PROV = floor(GA_BIRTH / 7)        // BDF provider assessment
gen WEEKS_ACS_EUSG = floor(GA_ACS_EUSG / 7)    // ACS earliest USG only
gen WEEKS_EUSG     = floor(GA_EUSG_DAYS / 7)   // reliable USG (BDF or ACS)

gen            DGA_WEEKS = floor(WEEKS_EUSG)
label variable DGA_WEEKS "DGA EUSG weeks"

gen            DGA_DAYS = GA_EUSG_DAYS
label variable DGA_DAYS "DGA EUSG days"

*---- Export and Transfer----------------------
gen AGE_TODAY = TODAY - BDF_DT_DELIVERY
label variable AGE_TODAY "Age of baby at export date (days)"

* Option C: Integer days (cleaner for tabs and browse)
gen TRANSFER_AFTER_DAYS_INT = (floor((Transfer_BDF - DEL_DT) / (1000 * 60 * 60 * 24)))>7 if FORM_BDF == 1
label variable TRANSFER_AFTER_DAYS_INT "Days from delivery to BDF form transfer (integer)"

gen SUBMIT_TO_TRANSFER_AFTER_2D = (floor((Transfer_BDF - Submit_BDF) / (1000 * 60 * 60 * 24)))>2 if FORM_BDF == 1
label variable SUBMIT_TO_TRANSFER_AFTER_2D "Form exported to transfer more than 2 days after delivery"

*--- Baby age milestones ------------------------------------------------------
foreach days in 28 35 45 60 {
    gen     BABY_`days'_DAYS = (AGE_TODAY >= `days')
    replace BABY_`days'_DAYS = 0 if BABY_`days'_DAYS == .
}
label define BABY_DAYS 0 "No" 1 "Yes"
label values BABY_28_DAYS BABY_35_DAYS BABY_45_DAYS BABY_60_DAYS BABY_DAYS


*===============================================================================
* D7. EXCLUSION CRITERIA
*===============================================================================

*    Aligned to WHO TCU protocol update 2026-08-17: keys off GA_EUSG_DAYS
*    (now BDF-first/ACS-fallback, see above) instead of GA_BIRTH_EUSG
*    (BDF-only), and adds category 3 for "no GA and no usable weight"
*    (WHO's own version of this condition has a bug -- it tests
*    BDF_BIRTH_WEIGHT == 8888 & BDF_BIRTH_WEIGHT == ., which can never be
*    true since a variable can't equal 8888 and be missing at once; fixed
*    here with inlist()). "No BDF record" moves to category 4 to match.
gen     EXCLUDE = 0
replace EXCLUDE = 1 if GA_EUSG_DAYS <  28*7 & GA_EUSG_DAYS != .                            // < 28 weeks by USG
replace EXCLUDE = 2 if BDF_BIRTH_WEIGHT < 1000 & BDF_BIRTH_WEIGHT != . & GA_EUSG_DAYS == .  // < 1000g without USG
replace EXCLUDE = 3 if inlist(BDF_BIRTH_WEIGHT, 8888, .) & GA_EUSG_DAYS == .                // no GA and no usable weight
replace EXCLUDE = 4 if FORM_BDF != 1                                                        // no BDF record
label define EXCLUDE ///
    0 "Valid, keep" ///
    1 "Invalid GA (<28 EUSG), drop" ///
    2 "Invalid weight (<1000) without EUSG, drop" ///
    3 "No GA and no usable weight, drop" ///
    4 "Invalid place of birth (no BDF), drop"
label values   EXCLUDE EXCLUDE
label variable EXCLUDE "Exclusion criteria"

duplicates tag PID, gen(dup_flag)


*===============================================================================
* D8. GA / BIRTHWEIGHT QUERY FLAG
*===============================================================================

gen     DGABW_QUERY = 0
replace DGABW_QUERY = 1 if BDF_BIRTH_WEIGHT >  -5600 + 40 * GA_BIRTH_EUSG & GA_BIRTH_EUSG != . & BDF_BIRTH_WEIGHT != . & BDF_BIRTH_WEIGHT < 8000
replace DGABW_QUERY = 2 if BDF_BIRTH_WEIGHT <  -4000 + 20 * GA_BIRTH_EUSG & GA_BIRTH_EUSG != . & BDF_BIRTH_WEIGHT != . & BDF_BIRTH_WEIGHT < 8000 & BDF_BIRTH_STATUS != 2
replace DGABW_QUERY = 3 if GA_BIRTH_EUSG <  24*7 & GA_BIRTH_EUSG != . & (BDF_GA_WEEKS > 23 | BDF_BIRTH_WEIGHT >  1000)
replace DGABW_QUERY = 0 if GA_BIRTH_EUSG <  24*7 & GA_BIRTH_EUSG != . &  BDF_GA_WEEKS < 24  & BDF_BIRTH_WEIGHT <= 1000
replace DGABW_QUERY = 4 if GA_BIRTH_EUSG > 45*7  & GA_BIRTH_EUSG != .
replace DGABW_QUERY = .  if FORM_BDF != 1
label define DGABW_QUERY 0 "OK" 1 "High outlier" 2 "Low outlier" 3 "<24 weeks" 4 ">45 weeks"
label values   DGABW_QUERY DGABW_QUERY

*===============================================================================
* D9. BABY ID AND SSNC MERGE
*===============================================================================

*--- Build BABY_ID BEFORE SSNC merge ------------------------------------------
*    CHANGE: original used concat(PID BDF_BIRTH_ORDER) if BDF_BIRTH_ORDER != .
*            After SSNC merge, SSNC-only rows have BDF_BIRTH_ORDER == .
*            causing concat() to silently produce BABY_ID = "" for those rows
*            ACS/NFU-only rows are already dropped above (drop if FORM_BDF != 1)
*            so BABY_NUM is now always populated — safe to use as the suffix
*            BABY_NUM comes from reshape long j() variable and is always 1/2/3...

capture drop BABY_ID
gen BABY_ID = PID + string(BABY_NUM) ///
    if !missing(BABY_NUM) & PID != ""
label variable BABY_ID "Unique baby identifier (PID + BABY_NUM)"

*--- Verify uniqueness before SSNC merge --------------------------------------
duplicates report BABY_ID
count if missing(BABY_ID) | BABY_ID == ""
* Both must be 0 — if not, stop and investigate

*--- SSNC merge ---------------------------------------------------------------
merge 1:1 PID BABY_NUM using "$proc/SSNC_WIDE.dta", gen(match_SNC)
*    match_SNC == 1 → baby in long format, no SSNC admission
*    match_SNC == 2 → SSNC record with no matching baby → drop
*    match_SNC == 3 → matched
drop if match_SNC == 2

*--- Verify uniqueness after SSNC merge ---------------------------------------
duplicates report BABY_ID
count if missing(BABY_ID) | BABY_ID == ""
* Both must still be 0

order APP App_Version_BDF App_Version_NFU App_Version_ACS1 ///
      PID BABY_NUM BDF_BIRTH_ORDER BABY_ID ///
      COUNTRY_NUM CLUST_NUM DIST_NAME HOSPNUM_BDF FORM_BDF FORM_NFU

save "$proc/Full_database_analysis_P2_LONG_PK.dta", replace

******************************************************
*   MERGING WITH VITAL STATUS DATASET
******************************************************

*--- BDF vital status ----------------------------------------------------------
import excel "$ref/vital_status.xlsx", firstrow sheet("BDF_VITAL_STATUS") clear

    destring *, ignore("NULL") replace
	
	* CHANGE: strtrim BEFORE duplicates drop
    capture confirm string variable BABY_ID
    if _rc == 0 replace BABY_ID = strtrim(BABY_ID)

    * Remove duplicates on merge key
    duplicates report  BABY_ID         // see how many before dropping
    duplicates drop    BABY_ID, force   // keep first instance
	drop if missing(BABY_ID)
    
	keep BABY_ID M_BDF_VITAL_STATUS         // only bring what is needed

    save "$proc/bdf_vital_status.dta", replace


*--- MNFU vital status ---------------------------------------------------------
import excel "$ref/vital_status.xlsx", firstrow sheet("MNFU_VITAL_STATUS") clear

    destring *, ignore("NULL") replace

    * CHANGE: strtrim BEFORE duplicates drop — also added to this sheet
    capture confirm string variable BABY_ID
    if _rc == 0 replace BABY_ID = strtrim(BABY_ID)

    duplicates report BABY_ID
    duplicates drop   BABY_ID, force
    drop if missing(BABY_ID)

    *--- Fix M_NFU_DEATH_DATE ---------------------------------------------------
    * CHANGE: Excel serial detection + conversion
    * Excel serials (~45000 for 2026) need 21916 subtracted to get Stata date
    * (difference between Excel origin 30Dec1899 and Stata origin 1Jan1960)
    capture confirm variable M_NFU_DEATH_DATE
    if _rc == 0 {
        capture confirm numeric variable M_NFU_DEATH_DATE
        if _rc == 0 {
            quietly summarize M_NFU_DEATH_DATE
            if r(mean) > 40000 & r(N) > 0 {
                display "M_NFU_DEATH_DATE: Excel serial detected — converting"
                replace M_NFU_DEATH_DATE = M_NFU_DEATH_DATE - 21916
            }
            format M_NFU_DEATH_DATE %td
        }
        else {
            gen double M_NFU_DEATH_DATE_NUM = date(strtrim(M_NFU_DEATH_DATE), "DMY")
            format M_NFU_DEATH_DATE_NUM %td
            drop   M_NFU_DEATH_DATE
            rename M_NFU_DEATH_DATE_NUM M_NFU_DEATH_DATE
        }
        * Plausibility check
        quietly summarize M_NFU_DEATH_DATE
        display "M_NFU_DEATH_DATE range: " %td r(min) " to " %td r(max)
        count if M_NFU_DEATH_DATE < mdy(12,6,2025) & !missing(M_NFU_DEATH_DATE)
        if r(N) > 0 display as error r(N) " death dates before study start"
        count if M_NFU_DEATH_DATE > today() & !missing(M_NFU_DEATH_DATE)
        if r(N) > 0 display as error r(N) " death dates in the future"
    }

    drop PID 

    save "$proc/mnfu_vital_status.dta", replace


*--- Load main dataset and merge both ------------------------------------------
use "$proc/Full_database_analysis_P2_LONG_PK.dta", clear

*--- Verify BABY_ID exists and is clean in main dataset ------------------------
capture confirm variable BABY_ID
if _rc != 0 {
    display as error "BABY_ID does not exist in main dataset — check variable name"
    exit 111
}

capture confirm string variable BABY_ID
if _rc == 0 replace BABY_ID = strtrim(BABY_ID)

duplicates report BABY_ID

*--- Merge 1: BDF vital status ------------------------------------------------
merge 1:1 BABY_ID using "$proc/bdf_vital_status.dta", ///
    keepusing(M_BDF_VITAL_STATUS)               ///
    gen(match_BDF_VS)

	tab match_BDF_VS
/*
  _merge == 1 → in main only → not in vital status → ALIVE (expected majority)
  _merge == 2 → vital status only → BABY_ID with no match in master → investigate
  _merge == 3 → matched → STILLBORN (staff recorded this baby)
*/

* Inspect unmatched vital status records (potential ID mismatch or data entry error)
count if match_BDF_VS == 2
if r(N) > 0 {
    display as error r(N) " BDF vital status records with no matching baby in master"
    list BABY_ID M_BDF_VITAL_STATUS YYYYMM if match_BDF_VS == 2
}

*--- BDF vital status variable: alive by default, stillborn if matched ---------
capture drop BDF_VITAL_STATUS
gen     BDF_VITAL_STATUS = 1                        // everyone alive by default
replace BDF_VITAL_STATUS = 2 if BDF_BIRTH_STATUS == 2
replace BDF_VITAL_STATUS = 2 if match_BDF_VS == 3  // vital status match → stillborn
label define BDF_VS_LBL 1 "Alive" 2 "Stillborn"
label values   BDF_VITAL_STATUS BDF_VS_LBL
label variable BDF_VITAL_STATUS "BDF vital status — alive unless in vital status file"
	
*--- Merge 2: MNFU vital status (deaths during follow-up) ----------------------

* CHANGE: gen() used to avoid _merge conflict with first merge
merge 1:1 BABY_ID using "$proc/mnfu_vital_status.dta", ///
      gen(match_MNFU_VS)

tab match_MNFU_VS
/*
  _merge == 1 → in main only → not in MNFU vital status → ALIVE (expected)
  _merge == 2 → MNFU vital status only → no matching baby in master → investigate
  _merge == 3 → matched → DIED DURING FOLLOW-UP
*/


*--- MNFU vital status variable: alive by default, dead if matched -------------

* CHANGE: replaces old M_NFU_VITAL_STATUS from paste — same blind-record logic
capture drop MNFU_VITAL_STATUS
gen     MNFU_VITAL_STATUS = .
replace MNFU_VITAL_STATUS = 1 if NFU_VITAL_STATUS == 1               // alive per NFU
replace MNFU_VITAL_STATUS = 2 if NFU_VITAL_STATUS == 2               // dead per NFU
replace MNFU_VITAL_STATUS = 1 if missing(NFU_VITAL_STATUS) & FORM_NFU == 1  // form done, status not recorded
replace MNFU_VITAL_STATUS = 2 if match_MNFU_VS == 3                  // vital status file match → dead
label define MNFU_VS_LBL 1 "Alive at follow-up" 2 "Died during follow-up"
label values   MNFU_VITAL_STATUS MNFU_VS_LBL
label variable MNFU_VITAL_STATUS "MNFU vital status — alive unless recorded as died"


*--- Drop orphaned vital status records ----------------------------------------
* CHANGE: both drops moved to AFTER both merges complete
*         doing first drop before second merge changes universe for second merge
drop if match_BDF_VS  == 2    // vital status record with no baby in master
drop if match_MNFU_VS == 2    // same


* Plausibility check on death dates
replace M_NFU_DEATH_DATE  = NFU_DEATH_DATE  if MNFU_VITAL_STATUS == 2
* replace M_NFU_DEATH_PLACE = string(NFU_DEATH_PLACE) if MNFU_VITAL_STATUS == 2
* replace M_NFU_DEATH_LOCATION = NFU_DEATH_LOCATION if NFU_DEATH_PLACE == 1


*===============================================================================
* C9. NFU ELIGIBILITY AND TIMING
*===============================================================================

*--- NEEDS_NFU: consent + at least one livebirth + valid BDF record ------------
* CHANGE: added FORM_BDF == 1 guard to prevent consent on incomplete
*         BDF records from propagating into the eligible denominator
gen     NEEDS_NFU = 0
replace NEEDS_NFU = 1 if BDF_MNFU_CONSENT == 1                          ///
    & BDF_VITAL_STATUS==1 ///
    & FORM_BDF == 1
label variable NEEDS_NFU "MNFU consent given with at least one livebirth"
label values NEEDS_NFU  BINARY

*--- DEL_NOW_DATE: age of baby at export date ----------------------------------
* CHANGE: uses frozen local `run_date' instead of today() inline
*         to ensure consistency within a single do file run
*         Added + 1 to match your QC do file convention (day 1 = delivery day)
gen DEL_NOW_DATE = TODAY - BDF_DT_DELIVERY + 1 ///
    if !missing(BDF_DT_DELIVERY)
label variable DEL_NOW_DATE "Age of baby at export date (days)"

*--- ELIGIBLE_MNFU: consented, livebirth, window open (>=29 days) --------------
* CHANGE: added FORM_BDF == 1 and !missing(DEL_NOW_DATE) guards
gen byte ELIGIBLE_MNFU = 0
replace ELIGIBLE_MNFU = 1 if NEEDS_NFU == 1          ///
                           & DEL_NOW_DATE >= 29       ///
                           & !missing(DEL_NOW_DATE)   ///
                           & FORM_BDF == 1
label variable ELIGIBLE_MNFU "Eligible Deliveries for the MNFU"

*--- MNFU_WINDOW_NOT_OPEN: pipeline variable -----------------------------------
* NEW: tracks consented babies whose 28-day window has not yet opened
* Use this to forecast next month's eligible pool and DC workload
gen byte MNFU_WINDOW_NOT_OPEN = 0
replace MNFU_WINDOW_NOT_OPEN = 1 if NEEDS_NFU == 1      ///
                                  & DEL_NOW_DATE > 0     ///
                                  & DEL_NOW_DATE < 29    ///
                                  & !missing(DEL_NOW_DATE) ///
                                  & FORM_BDF == 1
label variable MNFU_WINDOW_NOT_OPEN "Consented livebirth <29 days — MNFU window not yet open"

*--- AGE_NFU: baby age at time of NFU visit ------------------------------------
gen AGE_NFU = NFU_DT_FILL - BDF_DT_DELIVERY
label variable AGE_NFU "Age at NFU, days"

*--- FLAG: NFU form filled before delivery date --------------------------------
* NEW: detects impossible records where NFU_DT_FILL < BDF_DT_DELIVERY
gen FLAG_NFU_BEFORE_DEL = 0
replace FLAG_NFU_BEFORE_DEL = 1 if AGE_NFU < 0 & !missing(AGE_NFU)
label variable FLAG_NFU_BEFORE_DEL "NFU form date before delivery date — impossible"

gen AGE_READMISSION_MOTHER = NFU_MOTHER_READMIT_DT - BDF_DT_DELIVERY

*===============================================================================
* C12. MNFU STATUS
*===============================================================================

*--- MNFUS_STATUS: composite follow-up status ----------------------------------
* CHANGE 1: STATUS=0 (no consent) added explicitly
* CHANGE 2: STATUS=5 (NFU_INTERVIEW_DONE==2) now fires for ANY DEL_NOW_DATE
*           — LFU/refused can happen before 90 days too
* CHANGE 3: STATUS=6 (>90 days no interview) restricted to ELIGIBLE_MNFU==1
*           so only WHO-reportable records are flagged as high-risk LFU
* CHANGE 4: Replace order preserved — STATUS=5 overwrites STATUS=4 correctly
*           because NFU_INTERVIEW_DONE==2 is a definitive outcome
* NOTE:     STATUS=5 (LFU/Refused) combines both outcomes — to separate them
*           you need the raw NFU variable distinguishing refusal from non-contact
*           Run: tab NFU_BABY_STATUS if NFU_INTERVIEW_DONE==2
*           to assess feasibility of splitting when raw data permits

gen byte MNFUS_STATUS = .
replace MNFUS_STATUS = 0 if NEEDS_NFU == 0 & FORM_BDF == 1                                   // not in the MNFU pool

* Eligible (consented livebirth, >= 29 days): pending by window
replace MNFUS_STATUS = 1 if ELIGIBLE_MNFU == 1 & DEL_NOW_DATE <= 45                          // 29-45 days
replace MNFUS_STATUS = 3 if ELIGIBLE_MNFU == 1 & DEL_NOW_DATE >  45 & DEL_NOW_DATE <= 60     // 45-60 days
replace MNFUS_STATUS = 4 if ELIGIBLE_MNFU == 1 & DEL_NOW_DATE >  60 & DEL_NOW_DATE <= 90     // 60-90 days
replace MNFUS_STATUS = 6 if ELIGIBLE_MNFU == 1 & DEL_NOW_DATE >  90                          // >90 days, high risk

* Outcomes override pending (last one wins)
replace MNFUS_STATUS = 2 if ELIGIBLE_MNFU == 1 & FORM_NFU == 1                               // completed
replace MNFUS_STATUS = 5 if ELIGIBLE_MNFU == 1 & NFU_INTERVIEW_DONE == 2                     // LFU / refused


label define mnfu_status ///
    0 "No Consent"                ///
    1 "Pending: 29-45 Days"       ///
    2 "MNFU Completed"            ///
    3 "Pending: 45-60 Days"       ///
    4 "Pending: 60-90 Days"       ///
    5 "LFU / Refused"             ///
    6 "High Risk: >90 Days"       ///
    , replace
label values   MNFUS_STATUS mnfu_status
label variable MNFUS_STATUS "MNFU status (0=no consent, 1-4=pending by window, 5=LFU/refused, 6=>90d high risk)"

*--- Composition check — every eligible record must have a status --------------

*--- MNFU pipeline variables: due soon -----------------------------------------
* Tracks babies approaching eligibility — field team workload forecasting
gen byte MNFU_DUE_7D = 0
replace MNFU_DUE_7D = 1 if NEEDS_NFU == 1      ///
    & DEL_NOW_DATE >= 22 & DEL_NOW_DATE < 29   ///
    & !missing(DEL_NOW_DATE)
label variable MNFU_DUE_7D "MNFU window opens within 7 days"

gen byte MNFU_DUE_14D = 0
replace MNFU_DUE_14D = 1 if NEEDS_NFU == 1     ///
    & DEL_NOW_DATE >= 15 & DEL_NOW_DATE < 29   ///
    & !missing(DEL_NOW_DATE)
label variable MNFU_DUE_14D "MNFU window opens within 14 days"

*--- DAYS_PASSED_DUE_DT: restricted to eligible records only -------------------
* CHANGE: was applying to all records where DEL_NOW_DATE >= 29
*         including non-consented — now restricted to ELIGIBLE_MNFU == 1
gen     DAYS_PASSED_DUE_DT = .
replace DAYS_PASSED_DUE_DT = DEL_NOW_DATE - 29 ///
    if ELIGIBLE_MNFU == 1 & DEL_NOW_DATE >= 29
label variable DAYS_PASSED_DUE_DT "Days overdue from MNFU due date (eligible records only)"

*===============================================================================
* D6. MNFUs Bloc
*===============================================================================
*--- NFU needs ----------------------------------------------------------------
gen     NEEDS_NFU_MOTHER = 0
replace NEEDS_NFU_MOTHER = 1 if BDF_MNFU_CONSENT == 1  & BDF_VITAL_STATUS == 1 
label variable NEEDS_NFU_MOTHER "Consent is Yes — mother needs to be followed up"

*--- MNFU pending time --------------------------------------------------------
*    Fixed 2026-08-19: was `NFU_INTERVIEW_DONE != 1`, which wrongly folded in
*    NFU_INTERVIEW_DONE==2 (attempted, call unsuccessful/refused -- a resolved
*    outcome, already tracked separately via LOST_TFU==1). "Pending" should
*    only mean genuinely unresolved -- interview never attempted/recorded.
*--- MNFU pending time (based on MNFUS_STATUS: pending = 1, 3, 4, 6) -----------
gen byte MNFU_PENDING_TIME = .
replace  MNFU_PENDING_TIME = 1 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE <= 35
replace  MNFU_PENDING_TIME = 2 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE >  35 & DEL_NOW_DATE <= 45
replace  MNFU_PENDING_TIME = 3 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE >  45 & DEL_NOW_DATE <= 60
replace  MNFU_PENDING_TIME = 4 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE >  60
label define MNFU_PENDING_TIME 1 "29-35 days" 2 "36-45 days" 3 "46-60 days" 4 ">60 days", replace
label values   MNFU_PENDING_TIME MNFU_PENDING_TIME
label variable MNFU_PENDING_TIME "Time of pending MNFU (eligible, unresolved)"


*--- Lost to follow-up --------------------------------------------------------
*--- Lost to follow-up (eligible MNFU only; based on MNFUS_STATUS) -------------
gen byte LOST_TFU = .
replace  LOST_TFU = 3 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE <= 120   // pending 29-120 days
replace  LOST_TFU = 2 if ELIGIBLE_MNFU == 1 & inlist(MNFUS_STATUS, 1, 3, 4, 6) & DEL_NOW_DATE >  120   // pending, not reported, >120 days
replace  LOST_TFU = 4 if ELIGIBLE_MNFU == 1 & MNFUS_STATUS == 2                                         // complete
replace  LOST_TFU = 1 if ELIGIBLE_MNFU == 1 & MNFUS_STATUS == 5                                         // LFU / refused (reported)
label define LOST_TFU ///
    1 "Lost to follow-up (reported)" ///
    2 "Lost to follow-up (not reported but >120 days)" ///
    3 "Pending MNFU 29-120 days" ///
    4 "MNFU complete", replace
label values   LOST_TFU LOST_TFU
label variable LOST_TFU "Status of MNFUs for lost to follow-up (eligible MNFU only)"

*--- MNFU completion intervals ------------------------------------------------
*--- MNFU completion intervals --------------------------------------------------
* AGE_NFU (line 1913) is the age at form fill
local done "NEEDS_NFU == 1 & NFU_INTERVIEW_DONE == 1 & !missing(AGE_NFU)"     // interview completed

gen byte MNFU_COMPLETE_TIME = .
replace  MNFU_COMPLETE_TIME = 6 if `done' & AGE_NFU >= 0   & AGE_NFU <=  28     // done early
replace  MNFU_COMPLETE_TIME = 1 if `done' & AGE_NFU >  28  & AGE_NFU <=  35
replace  MNFU_COMPLETE_TIME = 2 if `done' & AGE_NFU >  35  & AGE_NFU <=  45
replace  MNFU_COMPLETE_TIME = 3 if `done' & AGE_NFU >  45  & AGE_NFU <=  60
replace  MNFU_COMPLETE_TIME = 4 if `done' & AGE_NFU >  60  & AGE_NFU <= 100
replace  MNFU_COMPLETE_TIME = 5 if `done' & AGE_NFU > 100
replace  MNFU_COMPLETE_TIME = 8 if `done' & AGE_NFU < 0                         // form date before delivery: invalid
replace  MNFU_COMPLETE_TIME = 7 if ELIGIBLE_MNFU == 1 & missing(MNFU_COMPLETE_TIME)   // eligible but not completed (incl. LFU/refused)

label define MNFU_COMPLETE_TIME ///
    1 "29-35 days" 2 "36-45 days" 3 "46-60 days" ///
    4 "61-100 days" 5 ">100 days" 6 "<=28 days (early)" 7 "Incomplete (eligible)" 8 "Invalid date (before delivery)", replace
label values   MNFU_COMPLETE_TIME MNFU_COMPLETE_TIME
label variable MNFU_COMPLETE_TIME "When was the MNFU done"


*--- MNFU status at 35 and 60 days -------------------------------------------
*--- MNFU status among babies aged >= 35 days (current form status) -------------
label define MNFU_STATUS 0 "Pending MNFU" 1 "Complete MNFU" 2 "LFU / Refused", replace

gen byte MNFU_STATUS_35 = .
replace  MNFU_STATUS_35 = 0 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 35 & FORM_NFU != 1                              // no form submitted yet
replace  MNFU_STATUS_35 = 1 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 35 & FORM_NFU == 1 & NFU_INTERVIEW_DONE == 1    // interview done
replace  MNFU_STATUS_35 = 2 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 35 & FORM_NFU == 1 & NFU_INTERVIEW_DONE == 2    // unsuccessful / refused
label values   MNFU_STATUS_35 MNFU_STATUS
label variable MNFU_STATUS_35 "MNFU status among babies aged >= 35 days"

* Eligible records that got no status (form submitted but interview outcome blank or another code)
count if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 35 & missing(MNFU_STATUS_35)

clonevar MNFU_STATUS = MNFU_STATUS_35                  // keeps the value label

*--- MNFU status among babies aged >= 60 days (current form status) -------------
label define mnfu_60_lbl 0 "Pending at >=60 days" 1 "Complete (Interview Done)" 2 "LFU / Refused", replace

gen byte MNFU_STATUS_60 = .
replace  MNFU_STATUS_60 = 0 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 60 & FORM_NFU != 1                              // no form submitted yet
replace  MNFU_STATUS_60 = 1 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 60 & FORM_NFU == 1 & NFU_INTERVIEW_DONE == 1    // interview done
replace  MNFU_STATUS_60 = 2 if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 60 & FORM_NFU == 1 & NFU_INTERVIEW_DONE == 2    // unsuccessful / refused
label values   MNFU_STATUS_60 mnfu_60_lbl
label variable MNFU_STATUS_60 "MNFU Form Submission Status at >= 60 Days"

* Eligible records that got no status
count if NEEDS_NFU == 1 & !missing(AGE_TODAY) & AGE_TODAY >= 60 & missing(MNFU_STATUS_60)

* Livebirths aged >= 60 days (same threshold as MNFU_STATUS_60)
gen byte BIRTH_60 = (AGE_TODAY >= 60) if BDF_VITAL_STATUS == 1 & !missing(AGE_TODAY)




********************************************************************************
*
*   MONITORING VARIABLES
*
********************************************************************************

*===============================================================================
* E1. ADMISSION-TO-DELIVERY HOURS (TRUNCATED)
*===============================================================================

gen     admission_to_del_hours = DAYS_ADM_TO_DEL * 24
replace admission_to_del_hours = 24 if DAYS_ADM_TO_DEL >  1
replace admission_to_del_hours = 0  if DAYS_ADM_TO_DEL <  0
label variable admission_to_del_hours "Number of hours from admission to delivery"
gen admission_to_del_hours2 = floor(admission_to_del_hours)

gen     ACS_to_del_hours = DAYS_ACS_TO_DEL * 24 if FORM_ACS1==1 & FORM_BDF==1
replace ACS_to_del_hours = 24 if DAYS_ACS_TO_DEL >  1
replace ACS_to_del_hours = 0  if DAYS_ACS_TO_DEL <  0
label variable ACS_to_del_hours "Number of hours from ACS to delivery"
gen ACS_to_del_hours2 = floor(ACS_to_del_hours)

gen     ACS_DEL_6 = 0 if FORM_ACS1 == 1
replace ACS_DEL_6 = 1 if ACS_to_del_hours  <  6
replace ACS_DEL_6 = .  if ACS_to_del_hours == .
label define ACS_DEL_6 0 ">=6 hours" 1 "<6 hours"
label values ACS_DEL_6 ACS_DEL_6


*===============================================================================
* E2. USG-TO-DELIVERY GROUPS
*===============================================================================
gen USG_TO_BDF = BDF_DT_DELIVERY - BDF_DT_EARLY_USG

gen     USG_TO_BDF_BIN = .
replace USG_TO_BDF_BIN = 1 if USG_TO_BDF <= 0
replace USG_TO_BDF_BIN = 2 if USG_TO_BDF == 1
replace USG_TO_BDF_BIN = 3 if USG_TO_BDF >  1
replace USG_TO_BDF_BIN = 9 if EUSG_AVAIL == 0
label define USG_TO_BDF_BIN1 ///
    1 "Delivery day USG" 2 "USG one day before delivery" ///
    3 "USG 2+ days before delivery" 9 "No USG"
label values USG_TO_BDF_BIN USG_TO_BDF_BIN1


*===============================================================================
* E3. USG-TO-ADMISSION GROUPS
*===============================================================================

gen USG_TO_ADM = BDF_DT_ADM - BDF_DT_EARLY_USG if EUSG_AVAIL == 1 & BDF_DT_ADM != .
label variable USG_TO_ADM "Days from BDF EUSG to admission"

gen     USG_TO_ADM_GROUP = .
replace USG_TO_ADM_GROUP = 1 if USG_TO_ADM <= 0
replace USG_TO_ADM_GROUP = 2 if USG_TO_ADM == 1
replace USG_TO_ADM_GROUP = 3 if USG_TO_ADM >= 2  & USG_TO_ADM <= 7
replace USG_TO_ADM_GROUP = 4 if USG_TO_ADM >= 8  & USG_TO_ADM <= 28
replace USG_TO_ADM_GROUP = 5 if USG_TO_ADM >= 29 & USG_TO_ADM <= 59
replace USG_TO_ADM_GROUP = 6 if USG_TO_ADM >= 60 & USG_TO_ADM != .
label define USG_TO_ADM_Label ///
    1 "Admission day USG" 2 "1 day before" 3 "2-7 days before" ///
    4 "8-28 days before"  5 "29-59 days before" 6 "60+ days before"
label values USG_TO_ADM_GROUP USG_TO_ADM_Label


*===============================================================================
* E4. BIRTHWEIGHT CATEGORIES
*===============================================================================

gen     BW = .
replace BW = 1 if BDF_BIRTH_WEIGHT >    0 & BDF_BIRTH_WEIGHT <  500
replace BW = 2 if BDF_BIRTH_WEIGHT >= 500 & BDF_BIRTH_WEIGHT < 1000
replace BW = 3 if BDF_BIRTH_WEIGHT >= 1000 & BDF_BIRTH_WEIGHT < 1500
replace BW = 4 if BDF_BIRTH_WEIGHT >= 1500 & BDF_BIRTH_WEIGHT < 2000
replace BW = 5 if BDF_BIRTH_WEIGHT >= 2000 & BDF_BIRTH_WEIGHT < 2500
replace BW = 6 if BDF_BIRTH_WEIGHT >= 2500 & BDF_BIRTH_WEIGHT < 7000
replace BW = 7 if BDF_BIRTH_WEIGHT >= 7000
replace BW = 8 if BDF_BIRTH_WEIGHT == 8888
replace BW = 9 if BDF_BIRTH_WEIGHT == 9999 | BDF_BIRTH_WEIGHT == .
label define BW ///
    1 "0-499" 2 "500-999" 3 "1,000-1,499" 4 "1,500-1,999" ///
    5 "2,000-2,499" 6 "2,500-7,000" 7 "Over 7,000" 8 "NK" 9 "Missing"
label values BW BW


*===============================================================================
* E5. BIRTHWEIGHT PRECISION / ROUNDING
*===============================================================================

foreach r in 1 5 10 50 100 500 1000 {
    gen rounded_`r' = round(BDF_BIRTH_WEIGHT, `r')
}

gen     weight_level = .
replace weight_level = 1 if BDF_BIRTH_WEIGHT == rounded_1
replace weight_level = 2 if BDF_BIRTH_WEIGHT == rounded_5
replace weight_level = 3 if BDF_BIRTH_WEIGHT == rounded_10
replace weight_level = 4 if BDF_BIRTH_WEIGHT == rounded_50
replace weight_level = 5 if BDF_BIRTH_WEIGHT == rounded_100
replace weight_level = 6 if BDF_BIRTH_WEIGHT == rounded_500
replace weight_level = 7 if BDF_BIRTH_WEIGHT == rounded_1000
replace weight_level = 8 if inlist(BDF_BIRTH_WEIGHT, ., 8888, 9999)
drop rounded_1 rounded_5 rounded_10 rounded_50 rounded_100 rounded_500 rounded_1000

label define weight_level ///
    1 "1 g" 2 "5 g" 3 "10 g" 4 "50 g" ///
    5 "100 g" 6 "500 g" 7 "1,000 g" 8 "NK"
label values   weight_level weight_level
label variable weight_level "Weight measured to accuracy"

*--- Two-way accuracy flag (<=10g vs >10g) ------------------------------------
gen     WEIGHT_ACCURACY2 = .
replace WEIGHT_ACCURACY2 = 1 if inlist(weight_level, 1, 2, 3)   // <=10 g
replace WEIGHT_ACCURACY2 = 2 if weight_level == 4                // 50 g
replace WEIGHT_ACCURACY2 = 3 if weight_level == 5                // 100 g
replace WEIGHT_ACCURACY2 = 4 if weight_level == 6                // 500 g
replace WEIGHT_ACCURACY2 = 5 if weight_level == 7                // 1,000 g
replace WEIGHT_ACCURACY2 = 9 if weight_level == 8                // Missing/sentinel (., 8888, 9999)
label define WEIGHT_ACCURACY2 1 "<=10g" 2 "50g" 3 "100g" 4 "500g" 5 "1000g" 9 "Missing BW"
label values WEIGHT_ACCURACY2 WEIGHT_ACCURACY2

gen     WEIGHT_ACCURACY_10 = 1 if WEIGHT_ACCURACY2 == 1
replace WEIGHT_ACCURACY_10 = 0 if inrange(WEIGHT_ACCURACY2, 2, 5)
replace WEIGHT_ACCURACY_10 = 9 if WEIGHT_ACCURACY2 == 9
label define WEIGHT_ACCURACY_10 0 ">10g" 1 "<=10g" 9 "Missing BW"
label values WEIGHT_ACCURACY_10 WEIGHT_ACCURACY_10

gen LAST_TWO_DIGITS = mod(BDF_BIRTH_WEIGHT, 100) ///
    if BDF_BIRTH_WEIGHT < 8000 & BDF_BIRTH_WEIGHT != .


*===============================================================================
* E6. FACILITY-LEVEL DELIVERY DATE RANGE
*===============================================================================

bysort CLUST_NUM HOSPITAL_NAME_BDF: egen OLDEST_DEL_DATE = min(BDF_DT_DELIVERY)
bysort CLUST_NUM HOSPITAL_NAME_BDF: egen RECENT_DEL_DATE = max(BDF_DT_DELIVERY)
format OLDEST_DEL_DATE RECENT_DEL_DATE %td

*--- Birthweight rounding flag ------------------------------------------------
gen weight_remainder = mod(BDF_BIRTH_WEIGHT, 5)
gen weight_is_fudged = (weight_remainder != 0) if BDF_BIRTH_WEIGHT<6000


*===============================================================================
* E7. CLINICAL MONITORING FLAGS
*===============================================================================

*--- Missed preterms (provider vs EUSG/BW) ------------------------------------
gen     M_MISSED_PRETERMS_TOT = 0
replace M_MISSED_PRETERMS_TOT = 1 if DETECT_PRETERM == 0
label variable M_MISSED_PRETERMS_TOT "Mismatched Preterms: EUSG/BW vs Provider GA"

*--- GA mismatch > 7 days (provider vs EUSG) ----------------------------------
gen M_Missmatched_GA = abs(GA_BIRTH - GA_BIRTH_EUSG) > 7 if GA_BIRTH_EUSG != .

*--- Tocolysis (nifedipine) ---------------------------------------------------
gen toc_BDF = (BDF_TOCOLYTICS == 1) if FORM_BDF == 1
gen toc_ACS = (ACS_TOCOLYTICS1==1 | ACS_TOCOLYTICS2==1 | ACS_TOCOLYTICS3==1) if FORM_ACS1 == 1

gen     NIFEDIPINE_ADM = .
replace NIFEDIPINE_ADM = 1 if toc_BDF==1 & (toc_ACS==0 | missing(toc_ACS))   // BDF only
replace NIFEDIPINE_ADM = 2 if toc_ACS==1 & (toc_BDF==0 | missing(toc_BDF))   // ACS only
replace NIFEDIPINE_ADM = 3 if toc_BDF==1 & toc_ACS==1                         // both
label define NEP_LABEL1 ///
    1 "Tocolysis in BDF only" ///
    2 "Tocolysis in ACS only" ///
    3 "Tocolysis in both ACS & BDF"
label values NIFEDIPINE_ADM NEP_LABEL1


*===============================================================================
* E8. RENAME SSNC VARIABLES (1ST ADMISSION → DASHBOARD NAMES)
*===============================================================================

rename FORM_SSNC1              FORM_SSNC
rename TAB_CODE_SSNC1          TAB_CODE_SSNC
rename HOSPNUM_SSNC_BDF1       HOSPNUM_SSNC_BDF
rename FW_NUM_SSNC1            FW_NUM_SSNC
rename SSNC_DT_ADM1            SSNC_DT_ADM
rename SSNC_ADM_WEIGHT1        SSNC_ADM_WEIGHT
rename SSNC_ADM_TEMP1          SSNC_ADM_TEMP
rename SSNC_DAY_MOM1           SSNC_DAY_MOM
rename SSNC_EX_BREASTFEED1     SSNC_EX_BREASTFEED
rename SSNC_FDAYS_HYPOTHERMIA1 SSNC_FDAYS_HYPOTHERMIA
rename SSNC_FDAYS_GLUCOSE1     SSNC_FDAYS_GLUCOSE
rename SSNC_DAYS_CPAP1         SSNC_DAYS_CPAP
rename SSNC_DAYS_OXYGEN1       SSNC_DAYS_OXYGEN
rename SSNC_DAYS_GLUCOSE1      SSNC_DAYS_GLUCOSE
rename SSNC_DAYS_HYPOGLYCEMIA1 SSNC_DAYS_HYPOGLYCEMIA
rename SSNC_DAYS_KMC1          SSNC_DAYS_KMC
rename SSNC_DAYS_TEMP1         SSNC_DAYS_TEMP
rename SSNC_DAYS_HYPOTHERMIA1  SSNC_DAYS_HYPOTHERMIA
rename SSNC_DAYS_ANTIBIO1      SSNC_DAYS_ANTIBIO
//rename SSNC_OUTCOME1           SSNC_OUTCOME
rename SSNC_DT_COMPLETION1     SSNC_DT_COMPLETION
rename SSNC_DT_OUTCOME1        SSNC_DT_OUTCOME
rename HOSPITAL_NAME_SSNC1     HOSPITAL_NAME_SSNC
rename USER_CODE_SSNC1         USER_CODE_SSNC
rename App_Version_SSNC1       App_Version_SSNC
rename Submit_SSNC1            Submit_SSNC
rename Transfer_SSNC1          Transfer_SSNC

*--- SSNC derived variables ---------------------------------------------------
gen SSNC_DURATION = SSNC_DT_OUTCOME - SSNC_DT_ADM + 1

gen DAYS_DEL_TO_SSNC_ADM = SSNC_DT_ADM - BDF_DT_DELIVERY ///
    if FORM_BDF == 1 & FORM_SSNC == 1 & !missing(SSNC_DT_ADM, BDF_DT_DELIVERY)
label variable DAYS_DEL_TO_SSNC_ADM "Days from delivery (BDF) to SSNC admission"

*--- WHO TCU weight-discrepancy audit (email from Juha, 2026-08-19) ------------
*    BDF vs SSNC admission weight, flagged when |diff| >= 500g and SSNC
*    admission was within 7 days of birth. Variable names match WHO TCU's own
*    code exactly for cross-country comparability. Their snippet has a typo
*    (generates WEIGHT_DIFF but tests abs(W_DIFF), which is never defined) --
*    fixed here to reference WEIGHT_DIFF consistently. SSNC_ADM_AGE_IN uses
*    WHO's own "+1" inclusive-day convention, which differs by one day from
*    DAYS_DEL_TO_SSNC_ADM above -- kept separate deliberately so this flag
*    stays numerically identical to WHO's audit.
*    NOTE: does not exclude the 8888/9999 sentinel birthweight -- matches
*    WHO's own approach of flagging it for manual review rather than
*    dropping it (their email: "ignore if no BDF birthweight found").
gen SSNC_ADM_AGE_IN = SSNC_DT_ADM - BDF_DT_DELIVERY + 1 if FORM_SSNC == 1
label variable SSNC_ADM_AGE_IN "Age at SSNC admission, days (WHO TCU convention, delivery day = day 1)"

gen WEIGHT_DIFF = SSNC_ADM_WEIGHT - BDF_BIRTH_WEIGHT if BDF_BIRTH_WEIGHT<8000 & FORM_SSNC == 1
label variable WEIGHT_DIFF "SSNC admission weight minus BDF birth weight (g)"

gen     W_DIFF_300 = 0 if abs(WEIGHT_DIFF) <  300
replace W_DIFF_300 = 1 if abs(WEIGHT_DIFF) >= 300
replace W_DIFF_300 = . if WEIGHT_DIFF == .
replace W_DIFF_300 = . if SSNC_ADM_AGE_IN >= 7
label variable W_DIFF_300 "BDF vs SSNC weight |diff| >=300g within 7 days of birth (internal query flag)"

gen     W_DIFF_500 = 0 if abs(WEIGHT_DIFF) <  500
replace W_DIFF_500 = 1 if abs(WEIGHT_DIFF) >= 500
replace W_DIFF_500 = . if WEIGHT_DIFF == .
replace W_DIFF_500 = . if SSNC_ADM_AGE_IN >= 7
label define W_DIFF_500 0 "No" 1 "Yes"
label values   W_DIFF_500 W_DIFF_300 W_DIFF_500
label variable W_DIFF_500 "BDF vs SSNC weight |diff| >=500g within 7 days of birth (WHO TCU query flag)"

gen    YYYY_SSNC   = year(SSNC_DT_ADM)
gen    MM_SSNC     = month(SSNC_DT_ADM)
gen    YYYYMM_SSNC = ym(year(SSNC_DT_ADM), month(SSNC_DT_ADM))
format YYYYMM_SSNC %tm

*===============================================================================
* D6. MORTALITY VARIABLES
*===============================================================================



*--- Death date ---------------------------------------------------------------
gen     DEATH_DATE = M_NFU_DEATH_DATE
format  DEATH_DATE %td
label variable DEATH_DATE "Date of death of baby — either after birth or at 28 days of life"

*--- Age at death (days) ------------------------------------------------------
gen     AGE_DEATH = M_NFU_DEATH_DATE - BDF_DT_DELIVERY if MNFU_VITAL_STATUS == 2
label variable AGE_DEATH "Age at death, days"

*--- Age at death categories --------------------------------------------------
gen     AGE_DEATH_CAT = 1 if AGE_DEATH == 1
replace AGE_DEATH_CAT = 2 if AGE_DEATH == 2
replace AGE_DEATH_CAT = 3 if AGE_DEATH == 3
replace AGE_DEATH_CAT = 4 if AGE_DEATH >  3
replace AGE_DEATH_CAT = 5 if AGE_DEATH >  7
replace AGE_DEATH_CAT = 6 if AGE_DEATH > 28
replace AGE_DEATH_CAT = .  if AGE_DEATH == .
label define AGE_DEATH_CAT 1 "Day 1" 2 "Day 2" 3 "Day 3" 4 "Day 4-7" 5 "Day 8-28" 6 ">28 days"
label values   AGE_DEATH_CAT AGE_DEATH_CAT
label variable AGE_DEATH_CAT "Days after birth when baby died"

gen     AGE_DEATH_CAT_2 = 1 if AGE_DEATH <= 7
replace AGE_DEATH_CAT_2 = 2 if AGE_DEATH >   7
replace AGE_DEATH_CAT_2 = 3 if AGE_DEATH >  28
replace AGE_DEATH_CAT_2 = .  if AGE_DEATH == .
label define AGE_DEATH_CAT_2 1 "Day 1-7" 2 "Day 8-28" 3 ">28 days"
label values   AGE_DEATH_CAT_2 AGE_DEATH_CAT_2
label variable AGE_DEATH_CAT_2 "Date bracket when baby died"

*--- Vital status (current) ---------------------------------------------------
gen     VITAL_STATUS = 1 if MNFU_VITAL_STATUS == 1
replace VITAL_STATUS = 2 if BDF_VITAL_STATUS == 2
replace VITAL_STATUS = 3 if MNFU_VITAL_STATUS == 2 & AGE_DEATH        <= 28
replace VITAL_STATUS = 4 if LOST_TFU         <= 3 
label define VITAL_STATUS ///
    1 "Alive" 2 "Stillborn" ///
    3 "Died after discharge from LR" 4 "Pending MNFU"
label values   VITAL_STATUS VITAL_STATUS
label variable VITAL_STATUS "Vital status of the baby now"


*--- Maternal status ----------------------------------------------------------
gen     Maternal_status = .
replace Maternal_status = 1 if (NFU_MOTHER_ALIVE==1 | NFU_INFORMANT==1) & FORM_NFU==1 & AGE_NFU >= 28 & AGE_NFU != .
replace Maternal_status = 2 if NFU_MOTHER_ALIVE == 2 & FORM_NFU == 1 & AGE_NFU >= 28 & AGE_NFU != .
label define Maternal_status 1 "Alive" 2 "Dead"
label values   Maternal_status Maternal_status
label variable Maternal_status "Maternal mortality: liveborn, verified status at 28 days"

*--- Neonatal mortality -------------------------------------------------------
gen     NNM = .
replace NNM = 1 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_NFU   >= 28 & MNFU_VITAL_STATUS==1 & AGE_NFU   != .
replace NNM = 1 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_DEATH >= 29  & MNFU_VITAL_STATUS==2 & AGE_DEATH != .
replace NNM = 2 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_DEATH <= 28  & MNFU_VITAL_STATUS==2 & AGE_DEATH != .
replace NNM = 2 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_DEATH == .   & AGE_NFU <= 28 & MNFU_VITAL_STATUS==2 & AGE_NFU != .
label define NNM 1 "Alive at 28 days" 2 "Dead at 28 days"
label values   NNM NNM
label variable NNM "Neonatal mortality: liveborn, verified status at 28 days"

*--- Perinatal mortality ------------------------------------------------------
gen     PNM = .
replace PNM = 1 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_NFU   >= 7 & MNFU_VITAL_STATUS==1 & AGE_NFU   != .
replace PNM = 1 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_DEATH  > 7 & MNFU_VITAL_STATUS==2 & AGE_DEATH != .
replace PNM = 2 if BDF_VITAL_STATUS==1 & FORM_NFU==1 & AGE_DEATH <= 7 & MNFU_VITAL_STATUS==2 & AGE_DEATH != .
replace PNM = 3 if BDF_VITAL_STATUS == 2
label define PNM 1 "Alive 7d" 2 "Died 0-7d" 3 "Stillborn"
label values   PNM PNM
label variable PNM "Perinatal mortality: verified status at 7 days"

*--- Any baby death -----------------------------------------------------------
gen     ANY_BABY_DEATH = .
replace ANY_BABY_DEATH = 1 if BDF_VITAL_STATUS == 1
replace ANY_BABY_DEATH = 2 if BDF_VITAL_STATUS == 2
replace ANY_BABY_DEATH = 3 if NNM == 1
replace ANY_BABY_DEATH = 4 if NNM == 2
label define ANY_BABY_DEATH ///
    1 "Alive at birth" 2 "Stillborn" 3 "Alive at 28 days" 4 "Dead at 28 days"
label values   ANY_BABY_DEATH ANY_BABY_DEATH
label variable ANY_BABY_DEATH "Any mortality: status at birth or 28 days"


*--- Age at death 0-28 days (including stillbirths and LR deaths) -------------
gen     AGE_DEATH_28_W_SB = M_NFU_DEATH_DATE - BDF_DT_DELIVERY
replace AGE_DEATH_28_W_SB = 0 if BDF_VITAL_STATUS == 2
label variable AGE_DEATH_28_W_SB "Age at death 0-28 days"
*===============================================================================
* E9. FMS COORDINATES MERGE
*===============================================================================

merge m:1 FAC_ID using "$proc/FMS_ACSIR_FMS.dta", ///
    nogen keepusing(FMS_LONGDITUDE FMS_LATITUDE)

drop if PID == ""

* Keep facilities on the trial
keep if APP == "P2B" 
	 
*
* *

* * * Number of ACS/SSNC forms
egen    ACS_FORMS = rowtotal(FORM_ACS1 FORM_ACS2 FORM_ACS3)
//replace SSNC_FORMS = 0 if SSNC_FORMS==.

*------------------------------------------------------------------------------
* COVERAGE: denominator = ALL live EPT delivered in the NOC (same for all three)
*------------------------------------------------------------------------------
* 1. ACS received (anywhere)
gen byte COVERAGE = 0 if (FORM_BDF == 1 & BDF_VITAL_STATUS == 1 & GEST_CAT_4 == 1)
replace  COVERAGE = 1 if (FORM_BDF == 1 & BDF_VITAL_STATUS == 1 & GEST_CAT_4 == 1) ///
	& GA_AB_ASSESS != 5 & (FORM_ACS1 == 1 | BDF_ACS_RECEIVED == 1)      // GA_AB_ASSESS != 5: keep only if confirmed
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

*------------------------------------------------------------------------------
* SAFETY 1: women who received ACS in the NOC and delivered in the NOC
* Unsafe = ACS at >=34 weeks by earliest USG, or no earliest USG (GA_ACS_CATU)
*------------------------------------------------------------------------------
gen byte SAFETY1 = 1 if FORM_BDF == 1 & (BDF_ACS_RECEIVED == 1 | FORM_ACS1 == 1)
replace SAFETY1  = 0 if FORM_BDF == 1 &  BDF_ACS_RECEIVED == 1   ///
    & EUSG_ACS_AVAIL == 1 & GA_ACS_CATU == 1 & ACS_TO_DEL_D <= 7 & ACS_IF == 1
label variable SAFETY1 "Safety 1: at time of ACS administration"
label define SAFETY1 0 "Safe ACS: Received ACS <34 weeks confirmed by USG and delivered ≤7 days in facility with SSNC" 1 "Unsafe ACS", replace
label values SAFETY1 SAFETY1


********************************************************************************
*
*   SAVE FINAL OUTPUTS
*
********************************************************************************

save "$proc/Full_database_analysis_P2_LONG_M_PK.dta", replace
export delimited using "$pbi/Full_database_analysis_P2_LONG_M_PK.csv", nolabel replace

********************************************************************************
* END
********************************************************************************
* ── Set your export folder (match your VS Code project folder) ──────────────
global export_path "D:\ACSIR Data Management\Phase 2"

* ── Option 1: Export as Stata .dta (preserves labels, value labels) ─────────
* Python reads this with pyreadstat — all variable labels come through intact.
save "$export_path\latest_data.dta", replace



********************************************************************************
* LATEST APP VERSION BY RA / TABLET
********************************************************************************
* Exclusions: add names here, with a note on why (left project, test account, etc.)
global drop_ras `" "Quratulain Jamro" "'            // <-- consider moving to a private list file

* ---- BDF ----
preserve
	keep if !missing(Submit_BDF) & !inlist(RA_NAME, $drop_ras)
    bysort RA_NAME (Submit_BDF): keep if _n == _N         // last real BDF submission per RA
    format Submit_BDF %tc
    tab RA_NAME App_Version_BDF
    list DIST_NAME RA_NAME Submit_BDF App_Version_BDF,sepby(Submit_BDF)
restore

* ---- NFU ----
preserve
    keep if !missing(Submit_NFU) & !inlist(RA_NAME, $drop_ras)
    bysort RA_NAME (Submit_NFU): keep if _n == _N
    format Submit_NFU %tc
    tab RA_NAME App_Version_NFU
restore

* ---- SSNC (by tablet code) ----
preserve
    keep if !missing(Submit_SSNC) & !missing(TAB_CODE_SSNC)
    bysort TAB_CODE_SSNC (Submit_SSNC): keep if _n == _N
    format Submit_SSNC %tc
    tab TAB_CODE_SSNC App_Version_SSNC
restore




* Mostly Used Snippets
* Subsets based on PIDs
/*
local excl_pids ///
    303PCB134321  /// 
    303PCD130161  ///
    303PCB136141  
gen byte EXCL_PID = 0
foreach p of local excl_pids {
    replace EXCL_PID = 1 if PID == "`p'"
}
label variable EXCL_PID "PID excluded from analysis — per exclusion list"
count if EXCL_PID == 1
*/


