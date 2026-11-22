* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* sb_03. How much could the security exclusions move the coverage estimates?
*
* Input:  $stage/NG_05_covariates.dta   (weighted respondents from the coverage pipeline)
*         $stage/NG_SB_universe.dta     (from sb_01 and sb_02)
* Output: $results/SB_composition_factors.csv   cell factors for adjustment (1a)
*         $results/SB_slot_nr_factors.csv       cell factors for adjustment (1b)
*         $results/SB_coverage_adjusted.csv     base and adjusted estimates
*         $results/SB_tipping_grid.csv          estimates under assumed gaps (2)
*         $results/SB_tipping_delta_needed.csv  gap needed to move an estimate (2)
*         $results/SB_partial_psus.csv          PSUs excluded for security but partly
*                                               worked (3)
*         $results/SB_partial_vs_rest.csv       coverage there vs elsewhere (3)
*
* All approaches rest on explicit assumptions: coverage is unobserved in almost
* every security-excluded PSU, so none is assumption-free.
*
* Terms. The original draw (500 PSUs) is the probability sample. A "slot" is an
* original PSU that is in scope (see sb_01). Each observed PSU stands in for the
* original named in original_psu_id (itself, or the original it replaced).
*
* (1a) Composition. Reserve PSUs replaced the excluded and the out-of-scope PSUs
*      but need not match them in state or urban/rural type. Each observed PSU's
*      weight is multiplied by N_slots / N_observed_PSUs in its own state x
*      urban/rural cell, so the observed PSUs reproduce the composition of the
*      original in-scope draw. It mixes the effect of security exclusions with
*      that of replacing out-of-scope PSUs.
* (1b) Slot nonresponse. Isolates the security (and other) exclusions: a slot is
*      "filled" if at least one observed PSU stands in for it. Observed PSUs that
*      stand in for a slot are multiplied by N_slots / N_filled_slots in the
*      slot's cell. PSUs standing in for out-of-scope originals keep factor 1.
*      Assumption: within a cell, unfilled slots resemble filled ones.
* (2) Tipping grid. If coverage in the security-excluded PSUs that were never
*     worked were DELTA percentage points below the estimate, the estimate would be
*     base - share * DELTA, where share is the unworked security PSUs' share of
*     original in-scope PSUs.
* (3) The PSUs excluded for security that were partly worked give a small direct
*     look at coverage in places that turned out to be insecure.
* ==============================================================

* ---- slot lookups from the universe ------------------------------------------------
use "$stage/NG_SB_universe.dta", clear
tempfile cells states slots standin

* original-draw PSUs: their cell and scope
preserve
keep if is_original
keep psu_id state_name urban_rural in_universe
rename (psu_id state_name urban_rural in_universe) (original_psu_id slot_state slot_ur slot_inscope)
save `slots'
restore

* which original each PSU stands in for
preserve
keep psu_id_str original_psu_id
save `standin'
restore

keep if is_original & in_universe
gen byte sec_unobs = is_security & !observed
gen byte one = 1
preserve
collapse (sum) n_inscope = one n_sec_unobs = sec_unobs, by(state_name urban_rural)
save `cells'
restore
expand 2, gen(_d)
replace state_name = "Overall" if _d
collapse (sum) n_inscope = one n_sec_unobs = sec_unobs, by(state_name)
gen double share_unobs_security = n_sec_unobs / n_inscope
save `states'

* ---- observed PSUs, each tied to its slot -------------------------------------------
use "$stage/NG_05_covariates.dta", clear
keep if !missing(combined_weight)
gen str12 psu_id_str = psu_id
merge m:1 psu_id_str using `standin', keep(master match) nogen
merge m:1 original_psu_id using `slots', keep(master match) nogen
* A few reserve PSUs were fielded outside the field tracker and name no original
* draw PSU; they stand in for no slot (factor 1 in 1b) and keep their own cell.
quietly count if missing(slot_state)
di as text "Households in PSUs that stand in for no original-draw PSU: " r(N) " (kept, factor 1 in 1b)"
replace slot_inscope = 0 if missing(slot_state)
replace slot_state = state_name if missing(slot_state)
replace slot_ur = urban_rural if missing(slot_ur)
gen byte stands_in_scope = slot_inscope == 1

* (1a) composition factor: N_slots / N_observed PSUs, by the PSU's own cell
tempfile obs fill
preserve
bysort psu_id: keep if _n == 1
gen byte one = 1
collapse (sum) n_obs_psu = one, by(state_name urban_rural)
save `obs'
restore
merge m:1 state_name urban_rural using `cells', keep(master match) nogen
merge m:1 state_name urban_rural using `obs', keep(master match) nogen
assert !missing(n_inscope, n_obs_psu)
gen double factor_comp = n_inscope / n_obs_psu

* (1b) slot nonresponse factor: N_slots / N_filled_slots, by the slot's cell
preserve
keep if stands_in_scope
bysort original_psu_id: keep if _n == 1
gen byte one = 1
collapse (sum) n_filled = one, by(slot_state slot_ur)
rename (slot_state slot_ur) (state_name urban_rural)
save `fill'
restore
rename (n_inscope n_obs_psu) (_n_inscope_own _n_obs_own)
gen str60 _own_state = state_name
gen str10 _own_ur = urban_rural
replace state_name = slot_state if stands_in_scope
replace urban_rural = slot_ur if stands_in_scope
merge m:1 state_name urban_rural using `fill', keep(master match) nogen
merge m:1 state_name urban_rural using `cells', keep(master match) nogen
gen double factor_slot = cond(stands_in_scope, n_inscope / n_filled, 1)
replace state_name = _own_state
replace urban_rural = _own_ur
drop _own_state _own_ur
assert !missing(factor_slot, factor_comp)

gen double w_comp = combined_weight * factor_comp
gen double w_slot = combined_weight * factor_slot

preserve
bysort state_name urban_rural: keep if _n == 1
keep state_name urban_rural _n_inscope_own _n_obs_own factor_comp
rename (_n_inscope_own _n_obs_own) (n_inscope n_observed_psu)
format factor_comp %9.3f
sort state_name urban_rural
di _n as text "(1a) Composition factors (original in-scope PSUs / observed PSUs):"
list, noobs
export delimited using "$results/SB_composition_factors.csv", replace
restore
preserve
keep if stands_in_scope
bysort original_psu_id: keep if _n == 1
bysort slot_state slot_ur: gen n_slots_filled = _N
bysort slot_state slot_ur: keep if _n == 1
keep slot_state slot_ur n_slots_filled factor_slot
rename (slot_state slot_ur) (state_name urban_rural)
format factor_slot %9.3f
sort state_name urban_rural
di _n as text "(1b) Slot nonresponse factors (original in-scope PSUs / slots with an observed PSU):"
list, noobs
export delimited using "$results/SB_slot_nr_factors.csv", replace
restore

* ---- estimates under each weight --------------------------------------------------
tempfile res
tempname H
postfile `H' str12 variant str20 state_name str40 indicator double (pct se) long (n n_psu) using `res', replace
levelsof state_name, local(states_list) clean
local indicators smc_day1_received smc_full_course_unconditional

foreach wv in combined_weight w_comp w_slot {
    local variant = cond("`wv'" == "combined_weight", "base", cond("`wv'" == "w_comp", "composition", "slot_nr"))
    svyset psu_id [pweight = `wv'], strata(state_name) singleunit(centered)
    foreach var of local indicators {
        foreach s in Overall `states_list' {
            if "`s'" == "Overall" local cond "1"
            else local cond `"state_name == "`s'""'
            quietly count if (`cond') & !missing(`var') & !missing(`wv')
            local n = r(N)
            quietly levelsof psu_id if (`cond') & !missing(`var') & !missing(`wv'), local(_pl)
            local npsu : word count `_pl'
            quietly svy, subpop(if `cond'): proportion `var', citype(logit)
            matrix mt = r(table)
            local c = colnumb(mt, "1.`var'")
            post `H' ("`variant'") ("`s'") ("`var'") (mt[1, `c'] * 100) (mt[2, `c'] * 100) (`n') (`npsu')
        }
    }
}
postclose `H'

preserve
use `res', clear
reshape wide pct se n n_psu, i(state_name indicator) j(variant) string
gen double diff_composition_pp = pctcomposition - pctbase
gen double diff_slot_nr_pp = pctslot_nr - pctbase
format pctbase pctcomposition pctslot_nr diff_composition_pp diff_slot_nr_pp sebase %9.1f
di _n as text "Coverage (percent): base, (1a) composition, (1b) slot nonresponse:"
list state_name indicator pctbase pctcomposition pctslot_nr diff_composition_pp diff_slot_nr_pp sebase, ///
    sepby(indicator) noobs abbreviate(14)
export delimited using "$results/SB_coverage_adjusted.csv", replace
tempfile wide
keep state_name indicator pctbase
save `wide'
restore

* ---- (2) tipping grid -------------------------------------------------------------------
preserve
use `wide', clear
merge m:1 state_name using `states', keep(match) nogen
expand 7
bysort state_name indicator: gen int delta_pp = 5 * (_n - 1)
gen double pct_adj = pctbase - share_unobs_security * delta_pp
gen double share_pct = 100 * share_unobs_security
format pctbase pct_adj share_pct %9.1f
keep state_name indicator n_inscope n_sec_unobs share_pct pctbase delta_pp pct_adj
sort indicator state_name delta_pp
di _n as text "Tipping grid (estimate if unworked security PSUs had coverage DELTA pp lower), Overall rows:"
list state_name indicator share_pct pctbase delta_pp pct_adj if state_name == "Overall", ///
    sepby(indicator) noobs abbreviate(16)
export delimited using "$results/SB_tipping_grid.csv", replace
restore

preserve
use `wide', clear
merge m:1 state_name using `states', keep(match) nogen
gen double share_pct = 100 * share_unobs_security
foreach k in 1 2 5 {
    gen double delta_for_`k'pp = cond(share_unobs_security > 0, `k' / share_unobs_security, .)
}
format pctbase share_pct delta_for_* %9.1f
keep state_name indicator n_inscope n_sec_unobs share_pct pctbase delta_for_1pp delta_for_2pp delta_for_5pp
sort indicator state_name
di _n as text "Gap (pp) the unworked security PSUs would need, relative to the estimate, to move it by 1, 2 or 5 pp:"
list, sepby(indicator) noobs abbreviate(16)
export delimited using "$results/SB_tipping_delta_needed.csv", replace
restore

* ---- (3) security PSUs that were partly worked -------------------------------------------
merge m:1 psu_id_str using "$stage/NG_SB_universe.dta", keep(master match) keepusing(is_security security_partial sb_class) nogen
replace is_security = 0 if missing(is_security)

preserve
keep if is_security == 1
gen byte one = 1
collapse (sum) n_households = one (mean) day1_pct = smc_day1_received, by(psu_id state_name urban_rural)
replace day1_pct = 100 * day1_pct
format day1_pct %9.1f
di _n as text "PSUs excluded for security that contributed interviews:"
list, noobs
export delimited using "$results/SB_partial_psus.csv", replace
restore

svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)
tempfile cmp
tempname C
postfile `C' str24 group double (pct se) long (n n_psu) using `cmp', replace
foreach g in 1 0 {
    local label = cond(`g' == 1, "security-excluded PSUs", "all other PSUs")
    quietly count if is_security == `g' & !missing(smc_day1_received) & !missing(combined_weight)
    local n = r(N)
    if `n' == 0 continue
    quietly levelsof psu_id if is_security == `g' & !missing(smc_day1_received), local(_pl)
    local npsu : word count `_pl'
    quietly svy, subpop(if is_security == `g'): proportion smc_day1_received, citype(logit)
    matrix mt = r(table)
    local c = colnumb(mt, "1.smc_day1_received")
    post `C' ("`label'") (mt[1, `c'] * 100) (mt[2, `c'] * 100) (`n') (`npsu')
}
postclose `C'
use `cmp', clear
format pct se %9.1f
di _n as text "Day 1 receipt: PSUs excluded for security that were partly worked vs all others (percent):"
list, noobs
export delimited using "$results/SB_partial_vs_rest.csv", replace
