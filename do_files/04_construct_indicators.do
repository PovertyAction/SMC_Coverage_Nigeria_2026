* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 04. SMC coverage constructs for consented, interviewed households.
*     Phase 1 definitions (03_construct_and_analyze.do) on the merged
*     file, plus the cycle-by-cycle (Section X) and other-children
*     (Section Z) indicators that the Phase 2 file now carries.
*
* Input:  $stage\NG_03_weighted.dta
* Output: $stage\NG_04_constructed.dta  (one row per interviewed
*         household; the selected 3-59 month child's constructs)
*
* Definitions follow the questionnaire's own SECTION AC (auto-
* calculated) summary, as in Phase 1:
*   AC.01 Day 1 coverage   = Day 1 receivers / (eligible - fever-deferred)
*   AC.04 full course      = 3-day completers / Day 1 receivers
*   AC.05/AC.10 all cycles = all-cycle receivers / total eligible
* Denominators for each by-state estimate are set in 06_.
*
* Changes from Phase 1 worth knowing:
*   - Survey variables carry a survey_ prefix in the merged file; the
*     ones used are renamed back to their Phase 1 names below.
*   - Cycle end dates are parsed from the survey's own cycle date text
*     (survey_cycle_date_1-3), not hand-transcribed. They are checked
*     against the Phase 1 hand-transcribed dates in this file.
*   - Z.01 (other eligible children) has 11 slots, not 6.
*   - Phase 1 and Phase 2 PSUs are both in the data (phase1 flag).
*
* LOCKED REFERENCE CYCLE (team, 2026-10-14): each state's reference
* ("last") cycle was fixed at the start of fieldwork, so every
* respondent in a state is asked about the SAME cycle regardless of
* interview date, and it was not changed mid-collection. For Gombe the
* reference cycle is cycle 2, so no Gombe respondent is asked about
* cycle 3 even though cycle 3 (21-24 Sept) ran before the Phase 2
* Gombe interviews (28 Sept-8 Oct). This is by design, not a data
* problem. Consequences: smc_cycle3_received is missing for all Gombe
* respondents, and smc_all_cycles_received / smc_card_verified_received
* are structural zeros for Gombe (excluded from the Overall rows in
* 06_). Gombe's recall period for "last cycle" is therefore longer
* than the other states'; see smc_recall_days_last_cycle.
*
* ADD NEW INDICATORS in the marked section at the bottom.
* ==============================================================

use "$stage\NG_03_weighted.dta", clear

keep if respondent == 1

* --------------------------------------------------------------
* Survey variables carry their original names in the final file (the
* interim file prefixed them survey_). Confirm every variable used here
* exists, so a changed delivery fails loudly here and not later.
* --------------------------------------------------------------
local svars a12_vist_outcome consent_given interview_start_date ///
    t01_received t01a_ingested t02_distributor_visit t03_reason_not_treated ///
    t03a_reason_refused v01_leftover v02_num_leftover y01_adverse_reaction ///
    t04_supervised u01_day2_given u04_day3_given w01_has_card w03_card_seen ///
    w04_date_marked cycle_repeat_count last_cycle ///
    x01_received_cycle_1 x01_received_cycle_2 x01_received_cycle_3 x01_received_cycle_4 ///
    cycle_date_1 cycle_date_2 cycle_date_3 cycle_date_4
forvalues k = 1/11 {
    local svars `svars' z01_other_received_`k'
}
* Cycle 4 had no data in the interim file (all-missing, stored as string).
* The final delivery dropped the empty cycle-4 columns (README: empty
* fields removed), so recreate them empty; the code below then treats
* cycle 4 as it did before. Every other variable must exist.
capture confirm variable x01_received_cycle_4
if _rc gen byte x01_received_cycle_4 = .
capture confirm variable cycle_date_4
if _rc gen str1 cycle_date_4 = ""
quietly count if !missing(x01_received_cycle_4)
assert r(N) == 0
foreach v of local svars {
    confirm variable `v'
}

* --------------------------------------------------------------
* Recode the -999 refuse/don't-know sentinel to missing, not 0.
* --------------------------------------------------------------
foreach var of varlist t01_received x01_received_cycle_1 x01_received_cycle_2 ///
    x01_received_cycle_3 x01_received_cycle_4 t02_distributor_visit ///
    w01_has_card w03_card_seen w04_date_marked t04_supervised ///
    u01_day2_given u04_day3_given z01_other_received_* {
    * all-missing columns (e.g. cycle 4) are stored as strings
    capture confirm numeric variable `var'
    if !_rc replace `var' = . if `var' == -999
}

* --------------------------------------------------------------
* Selected-child constructs.
* --------------------------------------------------------------
gen byte smc_day1_received = t01_received

* The form has no fever or deferral answer: the nearest T.03 answer is 8,
* "Child was already sick" (any illness, not necessarily fever; T.03 code
* 6 is "Fears about COVID-19"). The main indicators do NOT exclude these
* children; the flag is used only for the robustness check in
* 08_robustness_indicators.do and for reasons for non-coverage.
gen byte smc_already_sick = (smc_day1_received == 0 & t03_reason_not_treated == 8)
label var smc_already_sick "Not treated because the child was already sick (T.03 = 8); not necessarily fever"
tab smc_already_sick

gen byte smc_day1_ingested = .
replace smc_day1_ingested = 0 if smc_day1_received == 0
replace smc_day1_ingested = 1 if smc_day1_received == 1 & inlist(t01a_ingested, 1, 2)
replace smc_day1_ingested = 0 if smc_day1_received == 1 & t01a_ingested == 3

rename x01_received_cycle_1 smc_cycle1_received
rename x01_received_cycle_2 smc_cycle2_received
rename x01_received_cycle_3 smc_cycle3_received
* Cycle 4 had not happened (entirely missing) as of 2026-10-13.
assert missing(x01_received_cycle_4)
drop x01_received_cycle_4

gen byte smc_all_cycles_received = .
replace smc_all_cycles_received = 1 if smc_cycle1_received == 1 & ///
    smc_cycle2_received == 1 & smc_cycle3_received == 1
replace smc_all_cycles_received = 0 if smc_cycle1_received == 0 | ///
    smc_cycle2_received == 0 | smc_cycle3_received == 0

* AC.04-style full course completion (Section U main yes/no only).
gen byte smc_full_course = .
replace smc_full_course = 1 if smc_day1_received == 1 & ///
    u01_day2_given == 1 & u04_day3_given == 1
replace smc_full_course = 0 if smc_day1_received == 1 & ///
    (u01_day2_given == 0 | u04_day3_given == 0)

* AC.06-style directly observed therapy.
gen byte smc_supervised = t04_supervised

* Unconditional twins: a confirmed non-receiver is a logical skip, so 0
* is imputed (not when T01 itself is refused/DK, which stays missing).
gen byte smc_full_course_unconditional = smc_full_course
replace smc_full_course_unconditional = 0 if smc_day1_received == 0
gen byte smc_supervised_unconditional = smc_supervised
replace smc_supervised_unconditional = 0 if smc_day1_received == 0

* Card retention / verification.
gen byte smc_has_card = w01_has_card
gen byte smc_card_seen = w03_card_seen

gen byte smc_recall_received = smc_day1_received
gen byte smc_card_verified_received = .
replace smc_card_verified_received = 1 if w01_has_card == 1 & ///
    w03_card_seen == 1 & w04_date_marked == 1
replace smc_card_verified_received = 0 if !missing(smc_day1_received) & ///
    !(w01_has_card == 1 & w03_card_seen == 1 & w04_date_marked == 1)

gen byte smc_distributor_visit = t02_distributor_visit

* --------------------------------------------------------------
* Any evidence of receipt (robustness check). The caregiver may say "no"
* at T.01 and still give an answer elsewhere that implies the child got
* SMC in the reference cycle. smc_received_anyevidence = 1 if T.01 = yes
* OR any of:
*   - the reference cycle's own receipt answer in Section X (cycle 2 for
*     Gombe, cycle 3 elsewhere; the cycle that T.01 asks about) = yes
*   - V.01 = yes: the caregiver showed the blister pack (V.02, the tablets
*     left, is answered exactly when V.01 = yes)
*   - W.01 = yes: the child has an SMC card
*   - Y.01 = yes: the child had an adverse reaction to the SMC drugs
* 0 if T.01 = no and none of these; missing if T.01 is don't know/refused
* and none of these. V.03 (an enumerator note) is empty in the data, so it
* is not used. Note this differs from smc_card_verified_received, which
* requires a seen card with the last cycle's date marked.
* --------------------------------------------------------------
gen byte smc_lastcycle_received_x01 = .
replace smc_lastcycle_received_x01 = smc_cycle2_received if cycle_repeat_count == 2
replace smc_lastcycle_received_x01 = smc_cycle3_received if cycle_repeat_count == 3
label var smc_lastcycle_received_x01 "Section X receipt answer for the reference (last) cycle"

gen byte ev_x01 = smc_lastcycle_received_x01 == 1
gen byte ev_v01 = v01_leftover == 1
gen byte ev_w01 = w01_has_card == 1
gen byte ev_y01 = y01_adverse_reaction == 1
gen byte ev_any = ev_x01 | ev_v01 | ev_w01 | ev_y01
label var ev_any "Any evidence of receipt in Sections X, V, W or Y"
count if (v01_leftover == 1) != !missing(v02_num_leftover)
di as text "`r(N)' household(s) where V.01 = yes and V.02 answered disagree (expected 0)."

gen byte smc_received_anyevidence = .
replace smc_received_anyevidence = 1 if smc_day1_received == 1 | ev_any == 1
replace smc_received_anyevidence = 0 if smc_day1_received == 0 & ev_any == 0
label var smc_received_anyevidence "Received SMC: T.01 yes OR any evidence of receipt (X reference cycle, V.01, W.01, Y.01)"

di as text _n "Households saying NO at T.01 but with evidence of receipt, by source:"
foreach e in ev_x01 ev_v01 ev_w01 ev_y01 ev_any {
    quietly count if smc_day1_received == 0 & `e' == 1
    di as text "  `e': `r(N)' of " _continue
    quietly count if smc_day1_received == 0
    di as text "`r(N)' T.01 = no"
}
quietly count if missing(smc_day1_received) & ev_any == 1
di as text "  T.01 don't know/refused with evidence: `r(N)'"
tab smc_day1_received smc_received_anyevidence, missing

* --------------------------------------------------------------
* Recall-period constructs. Cycle end dates are parsed from the
* survey's own date text -- e.g. "19th - 22nd June 2026", "30th July -
* 3rd August 2026", "23rd to 28th August" (no year; 2026 assumed): the
* LAST "<day><ordinal> <month>" in the string is the end date. Text
* with no such pattern ("no date yet", "No Stated yet") stays missing.
* --------------------------------------------------------------
forvalues k = 1/3 {
    gen str10 _day`k' = regexs(1) if regexm(cycle_date_`k', "([0-9]+)(st|nd|rd|th) +([A-Za-z]+)( +[0-9][0-9][0-9][0-9])?$")
    gen str12 _mon`k' = regexs(3) if regexm(cycle_date_`k', "([0-9]+)(st|nd|rd|th) +([A-Za-z]+)( +[0-9][0-9][0-9][0-9])?$")
    gen double cycle`k'_end = date(_day`k' + " " + _mon`k' + " 2026", "DMY")
    format cycle`k'_end %td
    drop _day`k' _mon`k'
}

* Check against the Phase 1 hand-transcribed dates (from
* Documents\SMC 2026 Campaign Dates - Nigeria.csv): every parsed date
* must equal it. A mismatch means the survey text or the parser changed.
local chk_n 0
foreach s in "Benue" "Gombe" "Kaduna" "Kebbi" "Niger" {
    if "`s'" == "Benue"  local e1 = mdy(6,22,2026)
    if "`s'" == "Benue"  local e2 = mdy(7,20,2026)
    if "`s'" == "Benue"  local e3 = mdy(8,28,2026)
    if "`s'" == "Gombe"  local e1 = mdy(7,30,2026)
    if "`s'" == "Gombe"  local e2 = mdy(8,27,2026)
    if "`s'" == "Gombe"  local e3 = mdy(9,24,2026)
    if "`s'" == "Kaduna" local e1 = mdy(6,27,2026)
    if "`s'" == "Kaduna" local e2 = mdy(7,26,2026)
    if "`s'" == "Kaduna" local e3 = mdy(8,23,2026)
    if "`s'" == "Kebbi"  local e1 = mdy(7,5,2026)
    if "`s'" == "Kebbi"  local e2 = mdy(8,3,2026)
    if "`s'" == "Kebbi"  local e3 = mdy(8,30,2026)
    if "`s'" == "Niger"  local e1 = mdy(7,1,2026)
    if "`s'" == "Niger"  local e2 = mdy(7,28,2026)
    if "`s'" == "Niger"  local e3 = mdy(8,25,2026)
    forvalues k = 1/3 {
        quietly count if state_name == "`s'" & !missing(cycle`k'_end)
        * Gombe's cycle 3 date field is blank (cycle 3 had not been asked
        * about); every other state/cycle must parse for someone.
        if !("`s'" == "Gombe" & `k' == 3) assert r(N) > 0
        assert cycle`k'_end == `e`k'' if state_name == "`s'" & !missing(cycle`k'_end)
    }
}
di as text "Parsed cycle end dates match the Phase 1 hand-transcribed table for all 5 states."

gen interview_date = date(interview_start_date, "YMD")
format interview_date %td

gen smc_recall_days_cycle1 = interview_date - cycle1_end
gen smc_recall_days_cycle2 = interview_date - cycle2_end
gen smc_recall_days_cycle3 = interview_date - cycle3_end

* "Last cycle" (what Day 1 receipt asked about) is cycle 2 or 3 per the
* survey's own cycle_repeat_count (numeric in this file).
gen smc_recall_days_last_cycle = .
replace smc_recall_days_last_cycle = smc_recall_days_cycle2 if cycle_repeat_count == 2
replace smc_recall_days_last_cycle = smc_recall_days_cycle3 if cycle_repeat_count == 3

* --------------------------------------------------------------
* Household-level numerator/denominator for the all-children ratio:
* the selected child + up to 11 other eligible children (Z.01).
* --------------------------------------------------------------
* Listed individually: the z01_other_received_# variables are not
* contiguous in storage order (z01a_/z01b_ fall between), so a range
* would pull in the wrong variables.
local zlist
forvalues k = 1/11 {
    local zlist `zlist' z01_other_received_`k'
}
egen n_received_alleligible = rowtotal(smc_day1_received `zlist')
egen n_eligible_alleligible = rownonmiss(smc_day1_received `zlist')
label var n_received_alleligible "N children in hh (selected + Z.01 others) who received SMC last cycle"
label var n_eligible_alleligible "N eligible children in hh (selected + Z.01 others), i.e. non-missing slots"

* ==============================================================
* NEW INDICATORS -- add specs here, then register them in
* 06_coverage_indicators.do (the `indicators' list and its subpop rules).
* ==============================================================


label data "NG SMC: interviewed households with weights and SMC constructs (step 03)"
compress
save "$stage\NG_04_constructed.dta", replace
