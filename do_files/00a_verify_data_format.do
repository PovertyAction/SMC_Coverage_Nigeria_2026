* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 00a. Verify the delivered data match what the pipeline expects.
*
* Stops (assert) if a key, required variable, or headline count differs.
* The expected counts are those in Data/Clean_data_noPII/
* README_datasets_overview.txt (19 Nov 2026 delivery). If the team
* re-delivers the data, update the counts below deliberately.
* No data values are displayed beyond counts.
* ==============================================================

* ---- required variables (unprefixed survey names; listing_/psu_ prefixes)
local required hhid psu_id comp_id state_name lga_name ///
    merge_status in_listing in_survey in_draw draw_selection_status ///
    sample_status final_status interview_completed eligible_listing ///
    psu_phase psu_type psu_tracker_status psu_fieldwork_status psu_is_replaced ///
    psu_has_interviews psu_has_selection_list listing_el03_eligible ///
    a12_vist_outcome a12_vist_outcome_final consent_given outcome ///
    selected_3_59_ind t01_received

* Names only first (one row), so the 266 MB file is not loaded in full
* just to check variable names.
use in 1 using "$merged_file", clear
foreach v of local required {
    capture confirm variable `v'
    if _rc {
        di as error "Required variable missing from File A: `v'"
        exit 111
    }
}

* ---- the interim 'survey_' prefix must not be present
capture ds survey_*
if _rc == 0 {
    di as error "Unexpected survey_-prefixed variables found; the pipeline assumes unprefixed survey names."
    exit 459
}

* Every survey variable the pipeline uses must exist (list built by
* tools/make_keep_vars.py).
do "$code/keep_survey_vars.do"
foreach v of global keep_svy {
    capture confirm variable `v'
    if _rc {
        di as error "Survey variable used by the pipeline is missing from File A: `v'"
        exit 111
    }
}

* ---- keys and size (only the variables the checks below need)
use `required' using "$merged_file", clear
isid hhid
assert !missing(psu_id) & !missing(state_name)
assert _N == 10818

* ---- headline counts (README, Sections 1-2)
quietly count if interview_completed == 1
assert r(N) == 3775
quietly count if in_survey == 1
assert r(N) == 4021
quietly count if in_listing == 1
assert r(N) == 10808
quietly count if psu_phase == 1
assert r(N) == 1057
quietly count if sample_status == 1
assert r(N) == 4095
quietly count if sample_status == 2
assert r(N) == 594
egen byte _pt = tag(psu_id)
quietly count if _pt
assert r(N) == 517
quietly count if _pt & psu_has_interviews == 1
assert r(N) == 500
drop _pt

* ---- internal consistency
* respondent definition used since Phase 1 reproduces interview_completed
gen byte _r = a12_vist_outcome == 1 & consent_given == 1
assert _r == interview_completed
drop _r
* draw flags agree
assert (in_draw == 1) == inlist(sample_status, 1, 2)
assert (draw_selection_status == "selected") == (sample_status == 1)
assert (draw_selection_status == "backup")   == (sample_status == 2)

* ---- other files exist
foreach f in psu_tracker psu_popest preload_p12 preload_reserve preload_extended preload_niger ///
    sample_p1 sample_p2 sample_reserve sample_extended {
    confirm file "${`f'}"
}

di as result "00a: File A format and headline counts verified."
