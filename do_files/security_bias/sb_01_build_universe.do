* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* sb_01. Build the PSU universe and classify every PSU.
*
* Input:  $psu_tracker (File B, one row per PSU)
* Output: $stage/NG_SB_universe.dta (one row per PSU)
*         $results/SB_universe_flow.csv (counts by class, state, original/reserve)
*
* Classes (sb_class), in priority order:
*   security        replaced for reason 1 (PSU not safe) or 2 (access route not
*                   safe), or replaced for reason 3 or 4 with a field note that
*                   describes insecurity or access (back-coded; sb_basis shows which)
*   out_of_scope    replaced for reason 3 or 4 (no structures or eligible households,
*                   farmland, river, military base, commercial area, institution)
*                   with no security note, OR listed with no eligible households.
*                   Dropped from the universe; never counted as excluded.
*   other_replaced  replaced for another reason (5 refused entry, 6 outside the
*                   state) or with no reason recorded
*   completed       not replaced, with at least one completed interview
*   no_data         not replaced and no interviews
* A PSU with interviews is never out of scope: it contributed data.
*
* is_original = 1 for the PSUs drawn from the frame (no predecessor); 0 for the
* reserve PSUs that replaced others. observed = at least one completed interview.
* ==============================================================

use "$psu_tracker", clear

foreach v in state_name urban_rural lga_name {
    capture confirm string variable `v'
    if _rc decode `v', gen(_`v')
    else gen str60 _`v' = `v'
    drop `v'
    rename _`v' `v'
}
replace urban_rural = lower(trim(urban_rural))
gen str244 note = lower(trim(substr(replacement_reason_note, 1, 244)))

keep psu_id original_psu_id psu_type state_name lga_name urban_rural est_pop area_km2 ez_id replaced ///
     replaces_psu_id replacement_step replacement_reason_code note was_listed n_hh_listed ///
     n_hh_eligible n_hh_surveyed n_interviews_completed security_interrupted ///
     work_started_before_replacement phase_original

* Original draw = the four Phase 1 / Phase 2 PSU types. The 5 reserve PSUs fielded
* outside the field tracker have no predecessor either, so psu_type, not
* replaces_psu_id, defines the original draw.
gen byte is_original = regexm(psu_type, "^Phase")
gen byte observed = n_interviews_completed > 0 & !missing(n_interviews_completed)
gen byte r12 = inlist(replacement_reason_code, 1, 2)
gen byte r34 = inlist(replacement_reason_code, 3, 4)
* field notes that describe insecurity or access problems
gen byte sec_note = regexm(note, "insecur|unsafe|not safe|security|bandit|kidnap|attack|violen|conflict|not accessible|inaccessible|no access|accessb|accessble|cut off")

gen str16 sb_class = ""
gen str16 sb_basis = ""
replace sb_class = "security" if replaced == 1 & r12
replace sb_basis = "reason_code_" + string(replacement_reason_code) if sb_class == "security"
replace sb_class = "security" if sb_class == "" & replaced == 1 & r34 & sec_note
replace sb_basis = "note_backcoded" if sb_class == "security" & sb_basis == ""
replace sb_class = "out_of_scope" if sb_class == "" & replaced == 1 & r34 & !observed
replace sb_class = "out_of_scope" if sb_class == "" & replaced == 0 & was_listed == 1 & ///
    n_hh_listed > 0 & n_hh_eligible == 0 & security_interrupted == 0 & !observed
replace sb_class = "other_replaced" if sb_class == "" & replaced == 1
replace sb_class = "completed" if sb_class == "" & replaced == 0 & observed
replace sb_class = "no_data" if sb_class == ""

gen byte in_universe = sb_class != "out_of_scope"
gen byte is_security = sb_class == "security"
* a security-excluded PSU that was partly worked
gen byte security_partial = is_security & (was_listed == 1 | observed)

* frame covariates
gen double ln_estpop = ln(est_pop) if est_pop > 0
gen double density = est_pop / area_km2 if area_km2 > 0
gen byte rural = urban_rural == "rural"
replace rural = . if !inlist(urban_rural, "rural", "urban")
gen str12 psu_id_str = string(psu_id, "%06.0f")

isid psu_id
assert inlist(sb_class, "security", "out_of_scope", "other_replaced", "completed", "no_data")
* the original draw is 500 PSUs (50 Phase 1 + 450 Phase 2)
count if is_original
assert r(N) == 500

* ---- diagnostics --------------------------------------------------------
di _n as text "All " _N " PSUs in File B by class and original/reserve (is_original):"
tab sb_class is_original, missing
di _n as text "Security PSUs by basis:"
tab sb_basis if is_security
di _n as text "Security PSUs by state and whether the PSU was partly worked:"
tab state_name security_partial if is_security
di _n as text "PSUs with interviews whose class is not 'completed':"
tab sb_class if observed & sb_class != "completed"
di _n as text "Check: non-security PSUs whose field note mentions security (should be few):"
count if sec_note & !is_security
di _n as text "Original-draw PSUs in the universe, by state:"
tab state_name sb_class if is_original & in_universe

* ---- flow table ------------------------------------------------------
preserve
gen byte one = 1
collapse (sum) n_psu = one n_observed = observed n_security_partial = security_partial, ///
    by(state_name sb_class is_original)
export delimited using "$results/SB_universe_flow.csv", replace
restore

label var sb_class "Class: security, out_of_scope, other_replaced, completed, no_data"
label var sb_basis "How a security PSU was identified"
label var in_universe "1 = not out of scope"
label var is_security "1 = excluded for security reasons"
label var is_original "1 = drawn from the frame, 0 = reserve PSU used as a replacement"
save "$stage/NG_SB_universe.dta", replace
