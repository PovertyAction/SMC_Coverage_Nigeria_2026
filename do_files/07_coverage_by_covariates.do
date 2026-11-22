* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 07. First look: SMC coverage by wealth quintile and other
*     covariates, and a regression of coverage on the covariates.
*
* Input:  $stage\NG_05_covariates.dta
* Output: $results\NG_coverage_by_covariate.csv
*         $results\NG_coverage_models.csv  (logit and LPM)
*         (.dta copies of both in $results_dta)
*
* Outcomes (selected child; same subpopulations as 06_):
*   smc_day1_received              all eligible children
*   smc_full_course_unconditional  all eligible children
*   smc_distributor_visit          everyone
*
* Covariates: wealth quintile, insecurity (H.03), seasonal
* inaccessibility (H.04), respondent sex, age group, secondary
* schooling.
*
* Part A: weighted % (logit CI) by level of each covariate.
* Part B: survey-weighted logit (svy: logit), reported as average
* marginal effects in percentage points (margins, dydx) and as odds
* ratios; the same specification as a linear probability model (svy:
* regress) is reported alongside for comparison. All in
* NG_coverage_models, with a "model" column. Controls: state and
* urban/rural.
* Spec 1 uses wealth quintile dummies (Q1 = poorest = reference);
* spec 2 uses the standardized wealth index (per 1 SD).
* Observations with any missing covariate drop out of each model (see
* n in the output): schooling is missing for "other" answers and sex
* for 4 unclassified entries.
*
* Same design as 06_: psu_id cluster, state strata, combined_weight.
* Preliminary: Phase 2 fieldwork is not finished.
* ==============================================================

use "$stage\NG_05_covariates.dta", clear
svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)

label define yesno 0 "No" 1 "Yes", replace
label values insecurity seasonal_inaccess yesno
label define wq5 1 "Q1 poorest" 2 "Q2" 3 "Q3" 4 "Q4" 5 "Q5 richest", replace
label values wealth_q5 wq5
label values resp_age3 resp_age3

quietly summarize wealth_idx if !missing(combined_weight)
gen double wealth_z = (wealth_idx - r(mean)) / r(sd)
label var wealth_z "Wealth index, standardized (per 1 SD)"

* Factor variables need numeric versions of the string controls.
encode state_name,  gen(state_f)
encode urban_rural, gen(urban_f)

local outcomes smc_day1_received smc_full_course_unconditional smc_distributor_visit
local covars wealth_q5 insecurity seasonal_inaccess resp_female resp_age3 resp_secondary

* --------------------------------------------------------------
* Part A: weighted coverage by covariate level.
* --------------------------------------------------------------
capture program drop _cov_row
program define _cov_row
    args handle outcome subpop covar level levlabel

    local cond "(`subpop') & !missing(`outcome') & !missing(combined_weight)"
    if "`covar'" != "All" local cond "`cond' & `covar' == `level'"
    quietly count if `cond'
    local n = r(N)
    if `n' == 0 {
        post `handle' ("`outcome'") ("`covar'") ("`levlabel'") (.) (.) (.) (0) (0)
        exit
    }
    quietly levelsof psu_id if `cond', local(_p)
    local npsu : word count `_p'

    local subcond "(`subpop')"
    if "`covar'" != "All" local subcond "`subcond' & `covar' == `level'"
    capture quietly svy, subpop(if `subcond'): proportion `outcome', citype(logit)
    if _rc {
        quietly summarize `outcome' [aweight = combined_weight] if `cond'
        post `handle' ("`outcome'") ("`covar'") ("`levlabel'") (100*r(mean)) (.) (.) (`n') (`npsu')
        exit
    }
    matrix _t = r(table)
    local pos = colnumb(_t, "1.`outcome'")
    post `handle' ("`outcome'") ("`covar'") ("`levlabel'") (100*_t[1,`pos']) ///
        (100*_t[5,`pos']) (100*_t[6,`pos']) (`n') (`npsu')
end

tempfile resA
tempname hA
postfile `hA' str32 outcome str24 covariate str30 level double pct ci_low ci_high n n_psu using `resA', replace

foreach y of local outcomes {
    local sp "1"
    _cov_row `hA' `y' "`sp'" All . "All"
    foreach c of local covars {
        quietly levelsof `c', local(levs)
        foreach l of local levs {
            local ll : label (`c') `l'
            _cov_row `hA' `y' "`sp'" `c' `l' "`ll'"
        }
    }
}
postclose `hA'

preserve
    use `resA', clear
    format pct ci_low ci_high %5.1f
    list outcome covariate level pct ci_low ci_high n, noobs sepby(outcome covariate) abbreviate(30)
    compress
    save "$results_dta\NG_coverage_by_covariate.dta", replace
    export delimited using "$results\NG_coverage_by_covariate.csv", replace
restore

* --------------------------------------------------------------
* Part B: logit models (average marginal effects in percentage points).
* --------------------------------------------------------------
tempfile resB resC
tempname hB hC
postfile `hB' str8 model str32 outcome str12 spec str34 term double b se ci_low ci_high p n using `resB', replace
postfile `hC' str8 model str32 outcome str12 spec str34 term double odds_ratio ci_low ci_high p n using `resC', replace

foreach y of local outcomes {
    local sp "1"

    foreach spec in quintile continuous {
        if "`spec'" == "quintile" local wealth "i.wealth_q5"
        else local wealth "wealth_z"

        * Survey-weighted logit; odds ratios first, then average marginal
        * effects (percentage points) from the same model.
        quietly svy, subpop(if `sp'): logit `y' `wealth' i.insecurity i.seasonal_inaccess ///
            i.resp_female ib2.resp_age3 i.resp_secondary i.state_f i.urban_f, or
        local nn = e(N_sub)
        di as text "`y' / `spec': logit N = `nn', converged = " e(converged)
        matrix T = r(table)
        local cn : colnames T
        local k = 0
        foreach c of local cn {
            local ++k
            if regexm("`c'", "[0-9]+b\.") | regexm("`c'", "o\.") | "`c'" == "_cons" continue
            post `hC' ("logit") ("`y'") ("`spec'") ("`c'") (T[1,`k']) (T[5,`k']) (T[6,`k']) (T[4,`k']) (`nn')
        }

        quietly margins, dydx(*)
        matrix T = r(table)
        local cn : colnames T
        local k = 0
        foreach c of local cn {
            local ++k
            * skip base levels and omitted terms
            if regexm("`c'", "[0-9]+b\.") | regexm("`c'", "o\.") continue
            post `hB' ("logit") ("`y'") ("`spec'") ("`c'") (100*T[1,`k']) (100*T[2,`k']) ///
                (100*T[5,`k']) (100*T[6,`k']) (T[4,`k']) (`nn')
        }

        * Linear probability model, same specification: coefficients are
        * percentage-point differences. Shown for comparison; it can
        * predict outside 0-100% near the tails.
        quietly svy, subpop(if `sp'): regress `y' `wealth' i.insecurity i.seasonal_inaccess ///
            i.resp_female ib2.resp_age3 i.resp_secondary i.state_f i.urban_f
        local nn = e(N_sub)
        matrix T = r(table)
        local cn : colnames T
        local k = 0
        foreach c of local cn {
            local ++k
            if regexm("`c'", "[0-9]+b\.") | regexm("`c'", "o\.") | "`c'" == "_cons" continue
            post `hB' ("lpm") ("`y'") ("`spec'") ("`c'") (100*T[1,`k']) (100*T[2,`k']) ///
                (100*T[5,`k']) (100*T[6,`k']) (T[4,`k']) (`nn')
        }
    }
}
postclose `hB'
postclose `hC'

* One file, two models (column "model"): logit (average marginal effects,
* plus odds ratios) and lpm (coefficients). effect_pp is the average
* marginal effect for logit rows and the coefficient for lpm rows, both
* in percentage points; the odds-ratio columns are empty for lpm rows.
use `resC', clear
rename (ci_low ci_high p) (or_ci_low or_ci_high or_p)
drop n
tempfile resC2
save `resC2'

use `resB', clear
gen int _order = _n
rename (b se ci_low ci_high p) (effect_pp se ci_low ci_high p)
merge 1:1 model outcome spec term using `resC2', nogenerate
sort _order
drop _order
order model outcome spec term effect_pp se ci_low ci_high p odds_ratio or_ci_low or_ci_high or_p n
format effect_pp se ci_low ci_high %6.1f
format odds_ratio or_ci_low or_ci_high %6.2f
format p or_p %5.3f
label var effect_pp "Percentage-point difference vs reference (logit: average marginal effect; lpm: coefficient)"
label var odds_ratio "Odds ratio vs reference (logit rows only)"
di as text _n "Survey logit (average marginal effects) and LPM (coefficients), percentage points"
list model outcome term effect_pp ci_low ci_high p odds_ratio if spec == "quintile" & !regexm(term, "state_f|urban_f|_cons"), ///
    noobs sepby(outcome) abbreviate(30)
compress
save "$results_dta\NG_coverage_models.dta", replace
export delimited using "$results\NG_coverage_models.csv", replace
