

*
* * *
* * * Macros and Checking Application Updates

* Report period
global yr  = 2026
global m   = 12

*===============================================================================
* MACROS: shared definitions for ACS-IR Phase 2 QC. 
*===============================================================================
global intervention "inlist(CLUST_NUM, 2, 3, 7, 13)"     // M3H: Malakand, Hafizabad, Mandi Bahauddin, Mansehra
global control      "inlist(CLUST_NUM, 4, 6, 8, 10)"     // CNAK: Attock, Chiniot, Nankana Sahib, Khairpur

*--- Identifiers (extend your existing $bdf_id / $acs_id) ---
global ra_id   "DIST_NAME HOSPITAL_NAME_BDF RA_NAME PID"
global bdf_id  "DIST_NAME HOSPITAL_NAME_BDF RA_NAME MM PID BDF_DT_DELIVERY"
global acs_id  "DIST_NAME_ACS HOSPITAL_NAME_ACS RA_NAME MM_ACS PID ACS_DOSE1_DATE1"
global mnfu_id "DIST_NAME HOSPITAL_NAME_BDF RA_NAME YYYYMM_MNFU PID NFU_DT_FILL"

*--- Population filters (conditions, wrapped in brackets so they combine safely) ---
global bdf        "(FORM_BDF==1 | STATUS==1)"
global nfu        "(FORM_NFU==1 | STATUS==1)"
global acs        "(FORM_ACS1==1 )"
global y26        "(YYYY == 2026)"
global win        "inrange(YYYYMM, $win_start, $win_end)"       // set $win_start / $win_end

*--- Gestational age and weight, with the missing/NK guards built in ---
global bw_valid   "(BDF_BIRTH_WEIGHT < 8000)"                   // drops 8888 / 9999; missing is also false
global bw_invalid "(BDF_BIRTH_WEIGHT > 6000)"                   // invalid bw
global lbw        "(BDF_BIRTH_WEIGHT < 2500)"
global bw2000     "(BDF_BIRTH_WEIGHT <= 2000)"

global prov_ept         "(GA_BIRTH_CAT == 1)"                              // provider early preterm (<34 wk)
global prov_preterm     "(GA_BIRTH_CAT <= 2)"                             // provider preterm (<37 wk)
global term_normal      "(GA_BIRTH_CAT == 3)"                             // provider term (>37 wk)
global prov_preterm_lbw "(GA_BIRTH_CAT <= 2 | BDF_BIRTH_WEIGHT <= 2000)"  // Provider preterm logic for drug usage

global usg_ept      "(GEST_CAT_4  <= 1)"                                 // EUSG ept
global usg_preterm  "(GEST_CAT_4  <= 2)"                                 // EUSG preterm
global usg_term     "(GEST_CAT_4  >= 3 & GEST_CAT_4 < 8)"                // EUSG term
global heavy_ept    "(GEST_CAT_4  <= 1 & BDF_BIRTH_WEIGHT >= 2500 &  BDF_BIRTH_WEIGHT < 8000)" /// heavy ept (<34 wks but weight>2000g)
global acs          "(FORM_ACS1 == 1 | BDF_ACS_RECEIVED==1)"
global preterm_28 "inrange(WEEKS_BDF_EUSG, 28, 36)"

*--- Outcome and data availability ---
global live       "(BDF_VITAL_STATUS == 1)" // Alive
global still      "(BDF_VITAL_STATUS == 2)" // Stillborn
global eusg       "(EUSG_BDF_AVAIL == 1)"   // USG availability

*--- Variable lists (for br / list) ---
global del_dt     "DEL_DT"           // Delivery date
global dose_dt	  "ACS_DOSE1_DATE1"  // Dose date
global usg_bdf    "BDF_DT_EARLY_USG BDF_GA_EARLYUSG_WKS BDF_GA_EARLYUSG_DAYS"     // Ultrasound records in delivery register 
global usg_acs    "ACS_GA_EARLYUSG_WKS1  ACS_GA_EARLYUSG_DAYS1" // Ultrasound records in acs register 
global bw         "BDF_BIRTH_WEIGHT"	// Birtwweight
global bw_ssnc    "SSNC_ADM_WEIGHT"

global missed_acs "($preterm_28 & !$acs)"


*===============================================================================
* EXCEL HELPERS: one workbook per do-file, one sheet per list (replaces br)
*
*   xl_start                                  start a fresh workbook at $xlsx
*   xl_sheet varlist [if], sheet("name") desc("what the list shows")
*                                             write one list to its own sheet
*   xl_index                                  add an "Index" sheet: every sheet,
*                                             its description and row count
*
*   Set the file first, e.g.  global xlsx "$out/QC_Queries_${yr}_${m}.xlsx"
*   Close the workbook in Excel before running (otherwise error r(603)).
*===============================================================================
capture program drop xl_start
program define xl_start
    capture erase "$xlsx"
    capture frame drop xl_index
    frame create xl_index str31 sheet str244 description long rows
    display as text _n "Workbook: $xlsx"
end

capture program drop xl_sheet
program define xl_sheet
    syntax varlist [if], SHeet(string) [DESC(string)]
    marksample touse, novarlist
    local vl : list uniq varlist                   // drop repeated variables
    quietly count if `touse'
    local n = r(N)
    if `n' > 0 {
        export excel `vl' using "$xlsx" if `touse', ///
            sheet("`sheet'", replace) firstrow(variables)
    }
    display as text %-14s "`sheet'" %7.0f `n' " rows   `desc'"
    capture frame post xl_index ("`sheet'") ("`desc'") (`n')
end

capture program drop xl_index
program define xl_index
    capture confirm frame xl_index
    if _rc exit
    frame xl_index: export excel using "$xlsx", sheet("Index", replace) firstrow(variables)
    frame drop xl_index
    display as text "Index sheet written: $xlsx"
end
