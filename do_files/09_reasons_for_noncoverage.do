* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 09. Data for a table on reasons for non-coverage of SMC.
*
* Input:  $stage\NG_05_covariates.dta
* Output: $results\NG_reasons_for_noncoverage.csv  (.dta in $results_dta)
*
* One row per category x domain (Overall and each state). Every child in
* the weighted sample falls in exactly one category, built from T.01,
* T.01a, T.03 and T.03a:
*
*   Household received SMC medicines (T.01 = yes), by T.01a ingestion:
*       fully ingested / partially ingested / did not ingest
*   Household did not receive SMC medicines (T.01 = no), by the T.03
*       reason it was not treated; refusal (T.03 = 3) is further broken
*       down by the T.03a reason it was refused
*   Don't know whether received (T.01 = don't know/refused), by T.03
*
* T.03 is asked only of households that did not receive medicines, so
* there are no T.03 reasons for children whose household received them.
* "Did not ingest" (T.01a = 3) does not occur in the data as of this run,
* so it has no row.
*
* Columns:
*   n                    unweighted children in the category
*   pct_all              weighted % of all children in the domain, 95% CI
*   pct_of_not_received  weighted % of children whose household did not
*                        receive medicines (rows in that group only), 95% CI
*   pct_of_refusals      weighted % of refusals (refusal-reason rows only)
*
* Same design as 06_: psu_id cluster, state strata, combined_weight.
* The T.03 "other (specify)" text is empty in the delivered data, so
* "Other" cannot be broken down further.
* ==============================================================

use "$stage\NG_05_covariates.dta", clear
keep if !missing(combined_weight)

svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)

decode t03_reason_not_treated, gen(_r03)
decode t03a_reason_refused,    gen(_r03a)
decode t01a_ingested,          gen(_r01a)

* ---- category variables -----------------------------------------
gen byte grp = 3
replace grp = 1 if smc_day1_received == 1
replace grp = 2 if smc_day1_received == 0
gen str45 row_group = "Don't know whether received (T.01)"
replace row_group = "Household received SMC medicines" if grp == 1
replace row_group = "Household did not receive SMC medicines" if grp == 2

gen int rc = 999
replace rc = t01a_ingested        if grp == 1 & !missing(t01a_ingested)
replace rc = t03_reason_not_treated if grp != 1 & !missing(t03_reason_not_treated)
gen str100 row_reason = "Not recorded"
replace row_reason = _r01a if grp == 1 & _r01a != ""
replace row_reason = _r03  if grp != 1 & _r03 != ""

gen int sc = -1
replace sc = cond(missing(t03a_reason_refused), 999, t03a_reason_refused) if t03_reason_not_treated == 3
gen str60 row_sub = ""
replace row_sub = cond(_r03a != "", _r03a, "Refusal reason not recorded") if t03_reason_not_treated == 3

egen cat = group(grp rc sc)

* ---- list of categories -----------------------------------------
preserve
    collapse (first) row_group row_reason row_sub grp, by(cat)
    local ncat = _N
    forvalues i = 1/`ncat' {
        local c`i'    = cat[`i']
        local g`i'    = row_group[`i']
        local r`i'    = row_reason[`i']
        local s`i'    = row_sub[`i']
        local gn`i'   = grp[`i']
    }
restore

levelsof state_name, local(states) clean

* ---- helper: weighted % of a 0/1 variable in a subpopulation ------
capture program drop _pct
program define _pct, rclass
    args dvar subcond
    quietly count if (`subcond') & !missing(`dvar') & !missing(combined_weight)
    return scalar n = r(N)
    return scalar pct = .
    return scalar lo = .
    return scalar hi = .
    if r(N) == 0 exit
    capture quietly svy, subpop(if `subcond'): proportion `dvar', citype(logit)
    if !_rc {
        matrix mt = r(table)
        local pos = colnumb(mt, "1.`dvar'")
        if !missing(`pos') {
            return scalar pct = 100 * mt[1, `pos']
            return scalar lo  = 100 * mt[5, `pos']
            return scalar hi  = 100 * mt[6, `pos']
            exit
        }
        return scalar pct = 0
        exit
    }
    quietly summarize `dvar' [aweight = combined_weight] if (`subcond') & !missing(combined_weight)
    return scalar pct = 100 * r(mean)
end

tempfile out
tempname h
postfile `h' str20 state_name str45 group str100 reason str60 subreason double n ///
    pct_all ci_low_all ci_high_all pct_of_not_received ci_low_nr ci_high_nr pct_of_refusals ///
    using `out', replace

* Domains: Overall, then each state (state names have no spaces).
local doms "Overall"
foreach s of local states {
    local doms `doms' `s'
}

forvalues i = 1/`ncat' {
    capture drop _d
    gen byte _d = (cat == `c`i'')
    foreach d of local doms {
        if "`d'" == "Overall" local dc "1"
        else local dc `"state_name == "`d'""'

        quietly count if (`dc') & _d == 1 & !missing(combined_weight)
        local n = r(N)

        _pct _d `"`dc'"'
        local p_all = r(pct)
        local lo_all = r(lo)
        local hi_all = r(hi)

        local p_nr = .
        local lo_nr = .
        local hi_nr = .
        if `gn`i'' == 2 {
            _pct _d `"(`dc') & smc_day1_received == 0"'
            local p_nr = r(pct)
            local lo_nr = r(lo)
            local hi_nr = r(hi)
        }

        local p_ref = .
        if "`s`i''" != "" {
            _pct _d `"(`dc') & t03_reason_not_treated == 3"'
            local p_ref = r(pct)
        }

        post `h' ("`d'") ("`g`i''") ("`r`i''") ("`s`i''") (`n') (`p_all') (`lo_all') (`hi_all') ///
            (`p_nr') (`lo_nr') (`hi_nr') (`p_ref')
    }
}
postclose `h'

use `out', clear
format pct_all ci_low_all ci_high_all pct_of_not_received ci_low_nr ci_high_nr pct_of_refusals %6.1f
label var n "Unweighted children in the category"
label var pct_all "Weighted % of all children in the domain"
label var pct_of_not_received "Weighted % of children whose household did not receive medicines"
label var pct_of_refusals "Weighted % of refusals (refusal-reason rows)"
list state_name group reason subreason n pct_all if state_name == "Overall", noobs sepby(group) abbreviate(40)
compress
save "$results_dta\NG_reasons_for_noncoverage.dta", replace
export delimited using "$results\NG_reasons_for_noncoverage.csv", replace
