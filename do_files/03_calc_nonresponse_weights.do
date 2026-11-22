* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 03. Household disposition, nonresponse adjustment, combined
*      weight, response-rate table.
*
* Input:  $stage\NG_02_weights.dta
* Output: $stage\NG_03_weighted.dta (adds disposition, nr_cell,
*             n_base_cell, n_respondent_cell, nr_adjustment,
*             combined_weight)
*         $results\NG_response_rate.csv (.dta in $results_dta)
*
* Phase 1 read a disposition file from a colleague; here the same
* information is rebuilt from the survey/tracker fields. There is no
* single final-disposition variable, so one is derived (and is meant
* to be re-derived on the final dataset).
*
* Who is in the sample. Backup households are used to REPLACE selected
* households found to have no child aged 3-59 months, not to replace
* nonrespondents. So selected and backup households together make up
* the eligible sample (target: 11 eligible households per PSU), and a
* backup that is interviewed is an ordinary respondent.
*
* Disposition (households attempted, selected or backup, in the draw
* pool):
*   1 respondent        completed, consented, has a selected
*                       3-59 month child
*   2 ineligible        consented but no eligible child found, or
*                       dwelling vacant/destroyed/not found -- out of
*                       scope, excluded from numerator AND denominator
*   3 nonrespondent     final: refused / unable or unwilling /
*                       security concerns / consent no
*   4 non-final         not home, postponed, gatekeeper, other: may
*                       still be revisited. Excluded from both sides
*                       while the PSU is still in the field; counted as
*                       nonresponse once the PSU's fieldwork is
*                       finished (psu_fieldwork_status = "Survey target
*                       reached" or "Phase 1 (submitted data)")
*   5 selected, not yet attempted   no survey record yet -- excluded
*                       from both sides
*   6 backup not used   backup with no survey record (not needed) --
*                       excluded from both sides
*   7 nonrespondent, PSU replaced/halted   selected household with no
*                       survey record in a PSU that was replaced or
*                       halted (e.g. for security): final nonrespondent,
*                       counted in the base
*
* PSU scope. Replaced/halted PSUs (superseded in the tracker) are KEPT
* together with their replacements and treated as finished. PSUs still
* in the field (selected households still to attempt, or "Listed, not
* surveyed") are DROPPED entirely and listed in
* $results\NG_psus_dropped_unfinished.csv; they are picked up when the
* final data arrive. A PSU the tracker calls "Survey in progress" counts
* as finished when every selected household has been attempted (small
* PSUs cannot reach the 10-respondent target).
* Not drawn (outside the pool, e.g. survey-only) gets no disposition.
*
* nr_adjustment = (respondents + counted nonrespondents) / respondents
* within state x urban/rural cells, applied to respondents' design
* weight. Cell counts will change as fieldwork finishes.
* ==============================================================

use "$stage\NG_02_weights.dta", clear

assert !missing(urban_rural) & !missing(state_name)
egen nr_cell = group(state_name urban_rural), label
label var nr_cell "Nonresponse cell: state x urban/rural"

gen byte in_sample = inlist(draw_selection_status, "selected", "backup") & in_pool == 1
label var in_sample "1 if selected or backup, and in the draw pool"

* FINAL DATA: fieldwork is complete in every PSU, so there are no
* "unfinished" PSUs to drop (the interim version dropped PSUs still in
* the field). psu_fieldwork_status in the tracker was not updated at
* close of fieldwork (3,656 households still say "Survey in progress"),
* so it is NOT used here. Replaced PSUs (original replaced, fieldwork
* stopped) are flagged as halted; their selected-but-unvisited
* households are final nonrespondents.
gen byte psu_halted = psu_superseded == 1
label var psu_halted "1 if the PSU was replaced/halted (superseded in the tracker); fieldwork stopped"
gen byte psu_final = 1
label var psu_final "1 for every PSU: fieldwork complete (final data)"
tab psu_fieldwork_status psu_halted

* Switch (set in 00_master.do or here): count selected households that
* were never visited, in PSUs that were not replaced, as final
* nonrespondents (1, default) or leave them out of the base (0, the
* interim treatment, which assumed they were still to be attempted).
if "$count_unvisited_as_nonresp" == "" global count_unvisited_as_nonresp 1

* --- Pieces of the visit outcome --------------------------------
* The final data carry NO value labels on these variables, so the visit
* outcome is classified from the numeric codes (README_datasets_overview):
*   a12_vist_outcome_final: 1 present and available, 2 present but unable/
*     unwilling, 3 not home, 4 vacant/destroyed, 5 not found, 6 security,
*     7 no eligible child, 8 duplicate, -666 other
*   outcome_final: 1 completed, 2 no eligible member at home, 3 household
*     absent, 4 postponed, 5 gatekeeper not home or refused, 6 household
*     refused, 7 vacant, 9 not found, 10 no eligible child, 11 not visited
*     by distributors, -666 other
gen byte _consented  = consent_given == 1
gen byte _refused_c  = consent_given == 0
gen byte _avail      = a12_vist_outcome == 1
gen byte _unwilling  = a12_vist_outcome_final == 2 | inlist(outcome_final, 5, 6)
gen byte _security   = a12_vist_outcome_final == 6
gen byte _vacant     = inlist(a12_vist_outcome_final, 4, 5) | inlist(outcome_final, 7, 9)
gen byte _has_child  = !missing(selected_3_59_ind)

* Cross-check the eligibility marker against T.01 (should agree among
* consented interviews).
di as text "Consented interviews: selected child present vs T.01 answered:"
tab _has_child if _consented & _avail
count if _consented & _avail & _has_child != !missing(t01_received)
di as text "`r(N)' consented interviews where 'has selected child' and 'T.01 answered' disagree."

* --- Disposition ------------------------------------------------
gen byte disposition = .
replace disposition = 5 if in_sample == 1 & in_survey == 0 & draw_selection_status == "selected"
replace disposition = 6 if in_sample == 1 & in_survey == 0 & draw_selection_status == "backup"
* Selected households never interviewed in a replaced/halted PSU are final
* nonrespondents (fieldwork stopped); unused backups stay "backup not used".
replace disposition = 7 if disposition == 5 & (psu_halted == 1 | $count_unvisited_as_nonresp == 1)
replace disposition = 1 if in_sample == 1 & in_survey == 1 & _avail & _consented & _has_child
replace disposition = 2 if in_sample == 1 & in_survey == 1 & _avail & _consented & !_has_child
replace disposition = 2 if in_sample == 1 & in_survey == 1 & _vacant & missing(disposition)
replace disposition = 3 if in_sample == 1 & in_survey == 1 & missing(disposition) & (_refused_c | _unwilling | _security)
replace disposition = 4 if in_sample == 1 & in_survey == 1 & missing(disposition)
label define disposition 1 "Respondent" 2 "Ineligible / out of scope" 3 "Nonrespondent (final)" ///
    4 "Non-final (not home etc.)" 5 "Selected, not yet attempted" 6 "Backup not used" ///
    7 "Nonrespondent: selected, never visited (or PSU halted)"
label values disposition disposition
label var disposition "Household disposition (derived; see header)"
tab disposition psu_final, missing

* Every PSU left in the file is finished, so non-final cases count as nonresponse.
gen byte in_base = inlist(disposition, 1, 3, 7) | (disposition == 4 & psu_final == 1)
gen byte is_resp = disposition == 1 & !missing(design_weight)
label var in_base "In the nonresponse base: respondent or counted nonrespondent"
label var is_resp "Respondent with a design weight"

bysort nr_cell: egen n_base_cell       = total(in_base)
bysort nr_cell: egen n_respondent_cell = total(is_resp)
assert n_respondent_cell > 0
gen double nr_adjustment = n_base_cell / n_respondent_cell
label var n_base_cell       "Respondents + counted nonrespondents in the cell"
label var n_respondent_cell "Respondents with a design weight in the cell"
label var nr_adjustment     "n_base_cell / n_respondent_cell"

di as text "Nonresponse cells:"
preserve
    keep nr_cell n_base_cell n_respondent_cell nr_adjustment
    duplicates drop
    list, noobs clean
restore

* --------------------------------------------------------------
* Combined weight: eligible respondents with a design weight.
* --------------------------------------------------------------
gen double combined_weight = design_weight * nr_adjustment if is_resp == 1
label var combined_weight "design_weight x nr_adjustment; eligible respondents only"
count if respondent == 1 & missing(combined_weight)
di as text "`r(N)' interviewed household(s) have no combined weight (ineligible, or outside the pool) and drop out of weighted rows:"
tab disposition if respondent == 1 & missing(combined_weight), missing

* --------------------------------------------------------------
* Response-rate table: overall, by state, by state x urban/rural.
* rate = respondents / (respondents + counted nonrespondents).
* Also reports ineligible and still-pending counts for context.
* --------------------------------------------------------------
gen byte _n_inelig  = disposition == 2
gen byte _n_nonresp = inlist(disposition, 3, 7) | (disposition == 4 & psu_final == 1)
gen byte _n_pending = (disposition == 4 & psu_final == 0) | disposition == 5

preserve
    keep if in_sample == 1
    tempfile t_state t_cell
    collapse (sum) n_base = in_base (sum) n_respondent = is_resp (sum) n_nonrespondent = _n_nonresp ///
        (sum) n_ineligible = _n_inelig (sum) n_pending = _n_pending, by(state_name urban_rural)
    save `t_cell'
    collapse (sum) n_base n_respondent n_nonrespondent n_ineligible n_pending, by(state_name)
    gen str12 urban_rural = "All"
    save `t_state'
    collapse (sum) n_base n_respondent n_nonrespondent n_ineligible n_pending
    gen str12 state_name = "Overall"
    gen str12 urban_rural = "All"
    append using `t_state'
    append using `t_cell'
    gen double response_rate_pct = 100 * n_respondent / n_base
    gen byte _tier = 2
    replace _tier = 1 if urban_rural == "All" & state_name != "Overall"
    replace _tier = 0 if state_name == "Overall"
    sort _tier state_name urban_rural
    drop _tier
    order state_name urban_rural n_base n_respondent n_nonrespondent n_ineligible n_pending response_rate_pct
    label var n_base "Respondents + counted nonrespondents"
    label var n_respondent "Eligible respondents"
    label var n_nonrespondent "Final nonrespondents (incl. non-final in finished PSUs)"
    label var n_ineligible "Out of scope (no eligible child, vacant, not found) -- not in base"
    label var n_pending "Selected not yet attempted, or non-final in unfinished PSUs -- not in base"
    label var response_rate_pct "Response rate (%) = respondents / base"
    list, noobs clean
    save "$results_dta\NG_response_rate.dta", replace
    export delimited using "$results\NG_response_rate.csv", replace
restore

drop _consented _refused_c _avail _unwilling _security _vacant _has_child ///
    _n_inelig _n_nonresp _n_pending
label data "NG SMC: + disposition, nonresponse adjustment, combined weight (step 02c)"
compress
save "$stage\NG_03_weighted.dta", replace
