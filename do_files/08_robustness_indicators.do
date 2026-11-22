* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 08. Robustness checks on the main SMC coverage indicators.
*
* Input:  $stage\NG_05_covariates.dta
* Output: $results\NG_robustness_indicators.csv  (.dta in $results_dta)
*
* Two checks, each shown next to the main indicator it modifies. Rows
* are Overall and by state only (no further breakdowns), with 95% CIs on
* the logit scale. Same design as 06_: psu_id cluster, state strata,
* combined_weight.
*
* Check 1: "excl_already_sick". The main indicators count every eligible
*   child in the denominator. Here children who did not receive SMC
*   because they were already sick (T.03 = 8, "Child was already sick";
*   any illness, not necessarily fever) are removed from the denominator,
*   as the questionnaire's AC.01 fever-deferral adjustment intended.
*   Indicators: day 1 received / ingested, all cycles, full course and
*   supervised (unconditional), card verified.
*
* Check 2: "any_evidence". Day 1 receipt is recoded 1 for a child whose
*   household said NO at T.01 but whose answers elsewhere imply receipt:
*   the reference cycle's receipt answer (Section X), the caregiver showed
*   the blister pack (V.01), the child has an SMC card (W.01), or had an
*   adverse reaction (Y.01). See smc_received_anyevidence in 04_.
*
* Gombe is a structural zero for the two cycle-3-dependent indicators
* (all cycles, card verified), so the Overall row excludes Gombe for
* them, as in 06_.
* ==============================================================

use "$stage\NG_05_covariates.dta", clear

assert !missing(urban_rural)
svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)

tempfile results_file
tempname handle
postfile `handle' str80 check str20 state_name str40 indicator str20 version str40 variable ///
    double pct se ci_low ci_high n n_psu using `results_file', replace

levelsof state_name, local(states) clean

capture program drop _rob_row
program define _rob_row
    args handle check statelabel indname version var domaincond subpopcond

    local samplecond "(`domaincond') & (`subpopcond') & !missing(`var') & !missing(combined_weight)"
    quietly count if `samplecond'
    if r(N) == 0 {
        post `handle' ("`check'") ("`statelabel'") ("`indname'") ("`version'") ("`var'") (.) (.) (.) (.) (0) (0)
        exit
    }
    local n = r(N)
    quietly levelsof psu_id if `samplecond', local(_psulist)
    local n_psu : word count `_psulist'

    quietly svy, subpop(if (`domaincond') & (`subpopcond')): proportion `var', citype(logit)
    matrix mtab = r(table)
    local pos = colnumb(mtab, "1.`var'")
    if missing(`pos') {
        * every child in the cell is a 0 (e.g. a structural zero)
        post `handle' ("`check'") ("`statelabel'") ("`indname'") ("`version'") ("`var'") (0) (.) (.) (.) (`n') (`n_psu')
        exit
    }
    local pct = mtab[1, `pos'] * 100
    local se  = mtab[2, `pos'] * 100
    local lo  = mtab[5, `pos'] * 100
    local hi  = mtab[6, `pos'] * 100
    post `handle' ("`check'") ("`statelabel'") ("`indname'") ("`version'") ("`var'") (`pct') (`se') (`lo') (`hi') (`n') (`n_psu')
end

* --------------------------------------------------------------
* Check 1: exclude children who were already sick from the denominator.
* --------------------------------------------------------------
local chk1 "Excluding children not treated because already sick (T.03 = 8)"
foreach var in smc_day1_received smc_day1_ingested smc_all_cycles_received ///
    smc_full_course_unconditional smc_supervised_unconditional smc_card_verified_received {

    local overall_domain "1"
    if inlist("`var'", "smc_all_cycles_received", "smc_card_verified_received") {
        local overall_domain `"state_name != "Gombe""'
    }

    _rob_row `handle' "`chk1'" "Overall" "`var'" "main" `var' `"`overall_domain'"' "1"
    _rob_row `handle' "`chk1'" "Overall" "`var'" "excl_already_sick" `var' `"`overall_domain'"' "!smc_already_sick"
    foreach s of local states {
        _rob_row `handle' "`chk1'" "`s'" "`var'" "main" `var' `"state_name == "`s'""' "1"
        _rob_row `handle' "`chk1'" "`s'" "`var'" "excl_already_sick" `var' `"state_name == "`s'""' "!smc_already_sick"
    }
}

* --------------------------------------------------------------
* Check 2: any evidence of receipt.
* --------------------------------------------------------------
local chk2 "Any evidence of receipt, even if T.01 = no"
_rob_row `handle' "`chk2'" "Overall" "smc_day1_received" "main" smc_day1_received "1" "1"
_rob_row `handle' "`chk2'" "Overall" "smc_day1_received" "any_evidence" smc_received_anyevidence "1" "1"
foreach s of local states {
    _rob_row `handle' "`chk2'" "`s'" "smc_day1_received" "main" smc_day1_received `"state_name == "`s'""' "1"
    _rob_row `handle' "`chk2'" "`s'" "smc_day1_received" "any_evidence" smc_received_anyevidence `"state_name == "`s'""' "1"
}

postclose `handle'

use `results_file', clear
label var pct "Weighted percent"
label var n "Unweighted N in the denominator"
label var n_psu "PSUs behind the estimate"
format pct se ci_low ci_high %6.1f
list check state_name indicator version pct ci_low ci_high n, noobs sepby(check indicator) abbreviate(28)
compress
save "$results_dta\NG_robustness_indicators.dta", replace
export delimited using "$results\NG_robustness_indicators.csv", replace
