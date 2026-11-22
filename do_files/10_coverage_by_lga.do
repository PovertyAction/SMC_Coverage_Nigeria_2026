* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 10. Weighted SMC coverage by LGA: point estimates for the LGA map
*     (step 11, in Python, builds the map from this step's CSV).
*
* Input:  $stage\NG_05_covariates.dta
* Output: $results\NG_coverage_by_lga.csv  (.dta in $results_dta)
*
* One row per state x LGA x indicator, with the weighted percentage, the
* unweighted n, and n_psu (PSUs behind the estimate). Point estimate
* only, no CI: a map fill needs the estimate, and by-LGA cells are often a
* single PSU, where a clustered SE is degenerate anyway. n_psu lets a
* single-PSU LGA be flagged on the map.
*
* Same design as 06_: psu_id cluster, state strata, combined_weight.
* Indicators (all eligible children in the denominator, as in 06_):
*   smc_day1_received (the topline "receipt" indicator),
*   smc_full_course_unconditional, smc_card_verified_received,
*   smc_distributor_visit.
* smc_card_verified_received is a structural 0 in every Gombe LGA (the
* reference cycle for Gombe is cycle 2; see 04_), not a data problem.
*
* LGA names repeat across Nigerian states, so the unit is state x LGA,
* never the LGA name alone.
* ==============================================================

use "$stage\NG_05_covariates.dta", clear

count if missing(lga_name)
di as text "`r(N)' of `=_N' interviewed households have a missing lga_name and cannot appear on an LGA map."
count if missing(combined_weight)
di as text "`r(N)' of `=_N' interviewed households have no combined_weight and are excluded from every row."

svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)

tempfile results_file
tempname handle
postfile `handle' str20 state_name str40 lga_name str40 indicator ///
    double pct n n_psu using `results_file', replace

capture program drop _svy_lga_row
program define _svy_lga_row
    args handle st lga indname domaincond var

    local samplecond "(`domaincond') & !missing(`var') & !missing(combined_weight)"
    quietly count if `samplecond'
    if r(N) == 0 {
        post `handle' ("`st'") ("`lga'") ("`indname'") (.) (0) (0)
        exit
    }
    local n = r(N)
    quietly levelsof psu_id if `samplecond', local(_psulist)
    local n_psu : word count `_psulist'

    quietly svy, subpop(if `domaincond'): proportion `var', citype(logit)
    matrix mtab = r(table)
    local pos = colnumb(mtab, "1.`var'")
    if missing(`pos') {
        * every child in the LGA is a 0
        post `handle' ("`st'") ("`lga'") ("`indname'") (0) (`n') (`n_psu')
        exit
    }
    local pct = mtab[1, `pos'] * 100
    post `handle' ("`st'") ("`lga'") ("`indname'") (`pct') (`n') (`n_psu')
end

* One row per (state, LGA) pair in the data. Pairs are read from a small
* contracted dataset row by row, NOT via levelsof/foreach, because a
* foreach over a list of names splits two-word LGAs ("Birnin Kebbi",
* "Kaduna South") on the space.
preserve
contract state_name lga_name if !missing(state_name) & !missing(lga_name)
sort state_name lga_name
local n_pairs = _N
forvalues i = 1/`n_pairs' {
    local pair_st`i'  = state_name[`i']
    local pair_lga`i' = lga_name[`i']
}
restore

foreach var in smc_day1_received smc_full_course_unconditional ///
    smc_card_verified_received smc_distributor_visit {
    forvalues i = 1/`n_pairs' {
        local st  "`pair_st`i''"
        local lga "`pair_lga`i''"
        _svy_lga_row `handle' "`st'" "`lga'" "`var'" `"state_name == "`st'" & lga_name == "`lga'""' `var'
    }
}

postclose `handle'

use `results_file', clear
sort indicator state_name lga_name
order state_name lga_name indicator n n_psu pct
label var pct "Weighted percent"
label var n "Unweighted children in the LGA estimate"
label var n_psu "PSUs behind the estimate"
list if indicator == "smc_day1_received", noobs clean abbreviate(20)

count if n_psu == 1 & n > 0
di as text "`r(N)' state-LGA-indicator rows rest on exactly one PSU (no meaningful within-LGA clustering)."

compress
save "$results_dta\NG_coverage_by_lga.dta", replace
export delimited using "$results\NG_coverage_by_lga.csv", replace
