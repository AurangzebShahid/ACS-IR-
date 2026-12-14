/*******************************************************************************
*
*  PROJECT      : ACS-IR Phase II
*  FILE         : 2_1 duplicate_check.do
*  PURPOSE      : Find records that share the same values on a set of variables
*                 (combinations that should be unique) and list their PIDs.
*  INPUT        : $wide  (wide integrated dataset, one row per PID)
*  OUTPUT       : $out/Duplicate_Checks_<yr>_<m>.xlsx  one sheet per check,
*                 plus an Index sheet with the number of rows in each
*                 $log/duplicate_check.log
*  RUN          : from 0_0_master.do (needs globals + xl_* helpers from
*                 0_1_init_setup.do), or on its own after running those two.
*
*  HOW TO ADD A CHECK
*    Copy one dup_check block in SECTION 2 and change:
*      vars(...)   the variables that together should be unique
*      if          which records to check (e.g. if FORM_BDF == 1)
*      name(...)   Excel sheet name, max 31 characters, no spaces needed
*      desc(...)   one line explaining the check
*
********************************************************************************/


*===============================================================================
* SECTION 0 : SETUP
*===============================================================================
if "$wide" == "" global wide "$proc/Full_integerated_database_analysis_P2.dta"
global xlsx "$out/Duplicate_Checks_${yr}_${m}.xlsx"

* Columns shown for every duplicate record (added in front of the check variables)
global dup_id "PID Submit_BDF CLUST_NUM DIST_NAME HOSPNUM"

set linesize 200                               // one row per record in the log listing
cap log close dup
log using "$log/duplicate_check.log", replace text name(dup)

use "$wide", clear
xl_start                                       // fresh workbook each run


*===============================================================================
* SECTION 1 : PROGRAM  (no need to edit)
*
*   dup_check [if], vars(varlist) name(sheet) [desc(text) id(varlist)]
*
*   - Marks every record that shares ALL values in vars() with another record
*   - Numbers each set of duplicates (dup_group) so you can see who matches whom
*   - Lists them in the log and writes them to their own Excel sheet
*   - Records with a missing value in vars() are still compared (missing = missing)
*===============================================================================
capture program drop dup_check
program define dup_check
    syntax [if], VARS(varlist) NAME(string) [DESC(string) ID(string)]
    marksample touse, novarlist
    if "`id'" == "" local id "$dup_id"

    tempvar tag
    quietly duplicates tag `vars' if `touse', gen(`tag')
    capture drop dup_group
    quietly egen dup_group = group(`vars') if `touse' & `tag' > 0, missing

    quietly count if !missing(dup_group)
    local nrec = r(N)
    quietly tab dup_group
    local ngrp = r(r)
    if `nrec' == 0 local ngrp = 0

    display as text _n "{hline 78}"
    display as result "`name'" as text "  `desc'"
    display as text "Variables: `vars'"
    display as text "Duplicate sets: " as result `ngrp' as text "   Records involved: " as result `nrec'
    display as text "{hline 78}"

    if `nrec' > 0 {
        sort dup_group PID
        list dup_group `id' if !missing(dup_group), sepby(dup_group) noobs abbrev(16)
    }

    xl_sheet dup_group `id' `vars' if !missing(dup_group), sheet("`name'") desc("`desc'")
    drop dup_group
end


*===============================================================================
* SECTION 2 : DUPLICATE CHECKS   <-- add your combinations here
*===============================================================================

* D1. Same PID entered more than once (PID must be unique)
dup_check if FORM_BDF == 1, ///
    vars(PID) ///
    name("D1_PID") ///
    desc("PID appears more than once")

* D2. Same mother and delivery entered under different PIDs
*     (same facility, admission, maternal details and delivery date/time)
dup_check if FORM_BDF == 1, ///
    vars(CLUST_NUM HOSPNUM BDF_DT_ADM BDF_TM_ADM_HH BDF_TM_ADM_MM BDF_AGE      ///
         BDF_NUM_PRV_DEL BDF_NUM_ANT_VISITS_CAT BDF_TRIM_1STANC_VISIT           ///
         BDF_ANC_PATIENT_STATUS BDF_DT_DELIVERY BDF_TM_DELIVERY_HH BDF_TM_DELIVERY_MM) ///
    name("D2_BDF_admission_delivery") ///
    desc("Same facility, admission, mother and delivery details, different PID") ///
    id(PID Submit_BDF CLUST_NUM DIST_NAME HOSPNUM BDF_NUM_FETUS)   // NUM_FETUS 2 = twins, check before querying

* D3. TEMPLATE: copy, uncomment and edit
/*
dup_check if FORM_BDF == 1, ///
    vars(VAR1 VAR2 VAR3) ///
    name("D3_short_name") ///
    desc("What makes these records duplicates")
*/


*===============================================================================
* SECTION 3 : FINISH
*===============================================================================
xl_index                                       // Index sheet: every check + row count
log close dup
