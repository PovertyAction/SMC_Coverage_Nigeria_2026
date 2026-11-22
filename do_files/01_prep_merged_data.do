* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 01. Load the merged listing+survey+tracker file, attach PSU frame
*     attributes, and define respondents.
*
* Input:  $merged_file, the preload workbooks and sample files (see
*         00_master.do)
* Output: $stage\NG_01_prepped.dta
*
* PSU frame attributes come from two places, joined in two steps:
*   1. psu_id -> EZ_ID, state, urban_rural, pop (est_pop), N from the
*      SurveyCTO preload workbooks (Phase 1+2, Reserve, Reserve
*      Extended). psu_id is unique across them (checked 2026-10-13).
*   2. EZ_ID + state -> area_km2, incl_prob, base_weight from the
*      PSU sample files. EZ_ID alone is NOT a key: it repeats across
*      states (e.g. 29441 is both a Gombe and a Niger PSU), so the
*      pair is used, and must be unique.
* Every PSU in the data must match in step 1; step 2 is reported.
*
* Respondent: visit outcome 1 (interview with an available household
* member) and consent given -- the Phase 1 definition.
* ==============================================================

* --------------------------------------------------------------
* Step 1 input: PSU -> EZ_ID/state/urban_rural/pop/N, from the three
* preload workbooks. The workbooks also carry polygon vertices in extra
* columns and blank continuation rows (psu_id empty); keep only rows
* with a psu_id and only the columns used here.
* --------------------------------------------------------------
tempfile preload
local first 1
foreach f in p12 reserve extended niger {
    import excel "${preload_`f'}", firstrow clear allstring
    foreach v in EZ_ID psu_id state_name urban_rural pop N phase {
        capture confirm variable `v'
        if _rc gen `v' = ""
    }
    keep EZ_ID psu_id state_name urban_rural pop N phase
    drop if psu_id == ""
    gen str12 preload_source = "`f'"
    if `first' == 0 append using `preload'
    save `preload', replace
    local first 0
}
* A PSU can appear in more than one preload (e.g. Niger-only is a subset
* of the reserve list); identical rows are collapsed, conflicting rows stop.
duplicates drop EZ_ID psu_id state_name urban_rural pop N phase, force
isid psu_id
destring EZ_ID pop N, replace
rename pop est_pop
rename N frame_hh_N
rename phase frame_phase
rename state_name frame_state
tempfile preload_psu
save `preload_psu'

* --------------------------------------------------------------
* Step 2 input: area_km2 + stage-1 probabilities by EZ_ID + state.
* --------------------------------------------------------------
tempfile area
use "$sample_p1", clear
append using "$sample_p2"
append using "$sample_reserve"
keep EZ_ID state area_km2 incl_prob base_weight
gen str12 area_source = "dta"
save `area'

import excel "$sample_extended", firstrow clear allstring
keep EZ_ID state area_km2 incl_prob base_weight
drop if EZ_ID == ""
destring EZ_ID area_km2 incl_prob base_weight, replace
gen str12 area_source = "extended"
append using `area'
rename state frame_state
duplicates tag EZ_ID frame_state, gen(_d)
count if _d > 0
if r(N) > 0 {
    di as error "NOTE: `r(N)' EZ_ID+state row(s) appear in more than one sample file; keeping the first (checking they agree)."
    bysort EZ_ID frame_state: egen _sdarea = sd(area_km2)
    assert _sdarea == 0 | missing(_sdarea)
    drop _sdarea
    duplicates drop EZ_ID frame_state, force
}
drop _d
isid EZ_ID frame_state
tempfile area_psu
save `area_psu'

use `preload_psu', clear
merge 1:1 EZ_ID frame_state using `area_psu', keep(master match) generate(_merge_area)
tab _merge_area
label var est_pop     "PSU population, frame size measure (preload 'pop')"
label var frame_hh_N  "N from the preload (frame count)"
label var area_km2    "PSU area, sq km"
label var incl_prob   "Stage-1 PSU inclusion probability (sample file)"
label var base_weight "Stage-1 base weight = 1/incl_prob (sample file)"
tempfile psu_frame
save `psu_frame'
save "$stage\NG_psu_frame.dta", replace

* --------------------------------------------------------------
* Main file.
* --------------------------------------------------------------
* Load only what the pipeline uses: the non-survey block (identifiers, psu_,
* listing_, derived fields: everything up to p1_disposition_status) plus the
* survey variables in keep_survey_vars.do. File A has 2,249 variables, of
* which ~2,090 are survey variables nothing here touches; loading them made
* steps 01-03 slow and the stage files 120+ MB. Regenerate the list with
* tools/make_keep_vars.py after using a new survey variable.
use in 1 using "$merged_file", clear
quietly ds
local all `r(varlist)'
local pos : list posof "p1_disposition_status" in all
assert `pos' > 0
local nxt : word `=`pos'+1' of `all'
assert "`nxt'" == "submissiondate"    // survey block starts here
quietly ds hhid-p1_disposition_status
local base `r(varlist)'
do "$code/keep_survey_vars.do"
use `base' $keep_svy using "$merged_file", clear
di as text "Loaded `c(k)' of `: word count `all'' variables."
replace hhid = strtrim(hhid)
isid hhid

assert !missing(psu_id)
merge m:1 psu_id using `psu_frame', keep(master match) generate(_merge_psu)
count if _merge_psu == 1
if r(N) > 0 {
    di as error "`r(N)' household row(s) belong to PSU(s) with no preload match -- listing the PSU IDs:"
    levelsof psu_id if _merge_psu == 1
    exit 459
}
drop _merge_psu

* state in the tracker should agree with the preload's state.
assert state_name == frame_state
drop frame_state

count if missing(area_km2)
egen byte _pt = tag(psu_id)
count if _pt & missing(area_km2)
di as text "PSUs missing area_km2 / stage-1 probabilities (not needed for the current estimates): `r(N)'"
drop _pt

* --------------------------------------------------------------
* PSU status flags from the tracker. "Superseded" PSUs were replaced
* but still have data in the file; they are KEPT (all completed surveys
* are in scope) and flagged so they can be dropped or examined.
* --------------------------------------------------------------
gen byte psu_superseded = inlist(psu_tracker_status, "Original - replaced", "Replacement - rejected (superseded)")
label var psu_superseded "1 if the PSU was replaced/superseded in the tracker (data kept)"
gen byte phase1 = psu_phase == 1
label var phase1 "1 if Phase 1 PSU (tracker), 0 if Phase 2"

* --------------------------------------------------------------
* Respondent definition (Phase 1): visit outcome 1 and consent.
* --------------------------------------------------------------
gen byte respondent = a12_vist_outcome == 1 & consent_given == 1
assert respondent == interview_completed
label var respondent "1 if interviewed (A.12 == 1) and consented"

* Where each row comes from. in_listing / in_survey / in_draw already
* exist in the delivered file.
tab merge_status respondent, missing
tab psu_phase respondent, missing
tab state_name urban_rural if respondent, missing

label data "NG SMC: merged listing+survey+tracker, PSU frame attributes attached (step 01)"
compress
save "$stage\NG_01_prepped.dta", replace
