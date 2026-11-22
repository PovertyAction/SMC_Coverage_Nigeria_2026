* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 11. Recall-period summary: days between the interview and the end of
*     each SMC cycle, by state, for cycles 1-3 and the "last cycle".
*
* Input:  $stage\NG_05_covariates.dta
* Output: $results\NG_recall_period_by_state.csv  (.dta in $results_dta)
*
* Updated version of the Phase 1 table. Recall days are built in step 04:
* interview date minus the cycle's end date (cycle end dates are parsed
* from the survey's own cycle date text). "Last cycle" is the cycle that
* T.01 asks about: cycle 3 for Benue, Kaduna, Kebbi and Niger, cycle 2 for
* Gombe (the reference cycle was fixed per state at the start of
* fieldwork).
*
* Unweighted: the length of the recall period is a fact about fieldwork
* timing, not a coverage estimate. The sample is the analytic sample (the
* households with a combined weight), so it matches the coverage tables.
* Rows are Overall and each state; columns n, mean, median, min, max.
* A negative value means the interview was before the cycle's end date
* (cycle still running). Gombe has no cycle 3 recall days because
* Gombe's cycle 3 date is blank in the survey (no Gombe respondent was
* asked about cycle 3).
* ==============================================================

use "$stage\NG_05_covariates.dta", clear
keep if !missing(combined_weight)

foreach v in smc_recall_days_cycle1 smc_recall_days_cycle2 smc_recall_days_cycle3 smc_recall_days_last_cycle {
    confirm variable `v'
}

tempfile results_file
tempname handle
postfile `handle' str20 state_name str12 cycle double n mean_days median_days min_days max_days ///
    using `results_file', replace

levelsof state_name, local(states) clean

foreach var in smc_recall_days_cycle1 smc_recall_days_cycle2 smc_recall_days_cycle3 smc_recall_days_last_cycle {
    if "`var'" == "smc_recall_days_cycle1" local lbl "Cycle 1"
    if "`var'" == "smc_recall_days_cycle2" local lbl "Cycle 2"
    if "`var'" == "smc_recall_days_cycle3" local lbl "Cycle 3"
    if "`var'" == "smc_recall_days_last_cycle" local lbl "Last cycle"

    quietly summarize `var', detail
    post `handle' ("Overall") ("`lbl'") (r(N)) (r(mean)) (r(p50)) (r(min)) (r(max))

    foreach s of local states {
        quietly summarize `var' if state_name == "`s'", detail
        if r(N) == 0 {
            post `handle' ("`s'") ("`lbl'") (0) (.) (.) (.) (.)
        }
        else {
            post `handle' ("`s'") ("`lbl'") (r(N)) (r(mean)) (r(p50)) (r(min)) (r(max))
        }
    }
}
postclose `handle'

use `results_file', clear

* Order: by cycle (1, 2, 3, last), Overall first, then states.
gen byte _c = 1 if cycle == "Cycle 1"
replace _c = 2 if cycle == "Cycle 2"
replace _c = 3 if cycle == "Cycle 3"
replace _c = 4 if cycle == "Last cycle"
gen byte _t = state_name != "Overall"
sort _c _t state_name
drop _c _t

order state_name cycle n mean_days median_days min_days max_days
format mean_days median_days %6.1f
format min_days max_days %6.0f
label var n "Households in the analytic sample with a recall value"
label var mean_days "Mean days between the interview and the cycle's end date"
list, noobs clean sepby(cycle)

label data "NG SMC: recall period (days) by state x cycle (step 11)"
compress
save "$results_dta\NG_recall_period_by_state.dta", replace
export delimited using "$results\NG_recall_period_by_state.csv", replace
