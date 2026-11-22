* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* sb_04. What coverage might the unworked security-excluded PSUs have had?
*        Two ways to predict it from places we did observe.
*
* Input:  $stage/NG_05_covariates.dta, $stage/NG_SB_universe.dta, and
*         $results/SB_coverage_adjusted.csv (base estimates, from sb_03)
* Output: $results/SB_gradient_models.csv              the gradient regressions
*         $results/SB_gradient_neighbour_estimates.csv predicted coverage in the
*                                                      excluded PSUs and the
*                                                      resulting adjusted estimates
*
* Excluded PSUs = the original-draw PSUs excluded for security that were never
* worked (63 PSUs, see sb_03). For each, a coverage value is predicted, and the
* adjusted estimate is
*     (1 - s) * base + s * (mean predicted coverage in the excluded PSUs),
* with s the excluded PSUs' share of original in-scope PSUs, in each state and
* overall (the same share as the tipping grid).
*
* (G) Insecurity gradient. Among the PSUs we did observe, regress coverage on a
*     measure of insecurity (survey-weighted linear probability model, state and
*     urban/rural controls) and predict coverage in the excluded PSUs from the
*     fitted line. Two measures:
*       G1 reported insecurity: the share of a PSU's respondents who say the area
*          is affected by insecurity or conflict (H.03). Predicted at two
*          assumed levels for the excluded PSUs: the 90th percentile of observed
*          PSUs, and 100% of respondents. The excluded PSUs are the most insecure
*          places, so they sit at or beyond the top of the observed range; the
*          100% case is an extrapolation.
*       G2 LGA exclusion rate: the share of the LGA's original in-scope PSUs
*          excluded for security (an objective measure available for every PSU).
*          Predicted at each excluded PSU's own LGA rate.
*     Assumption: the relation seen among observed PSUs holds in the excluded ones.
* (N) Neighbour LGA. Each excluded PSU is given the weighted coverage of the
*     observed PSUs in its own LGA, if at least $sb_min_lga_resp respondents were
*     interviewed there, else the state x urban/rural cell mean.
*     Assumption: an excluded PSU resembles its observed neighbours.
* Predictions are clipped to 0-100%.
* ==============================================================

global sb_min_lga_resp 10
local indicators smc_day1_received smc_full_course_unconditional

* ---- lookups ---------------------------------------------------------------------------
tempfile exc states base
global sb_tf_states "`states'"
global sb_tf_base "`base'"

use "$stage/NG_SB_universe.dta", clear
preserve
keep if is_original & is_security & !observed
keep psu_id state_name urban_rural lga_key lga_sec_rate
gen byte rural = urban_rural == "rural"
gen byte state_id = .
local i 0
foreach s in Benue Gombe Kaduna Kebbi Niger {
    local ++i
    replace state_id = `i' if state_name == "`s'"
}
assert !missing(state_id, rural, lga_sec_rate)
count
di as text "Excluded (unworked security) original-draw PSUs: " r(N)
save `exc'
restore

keep if is_original & in_universe
gen byte sec_unobs = is_security & !observed
gen byte one = 1
expand 2, gen(_d)
replace state_name = "Overall" if _d
collapse (sum) n_inscope = one n_sec_unobs = sec_unobs, by(state_name)
gen double share = n_sec_unobs / n_inscope
save `states'

import delimited "$results/SB_coverage_adjusted.csv", clear
keep state_name indicator pctbase
save `base'

* ---- program: turn predicted coverage in the excluded PSUs into adjusted estimates ----
capture program drop _sb_post
program define _sb_post
    args H approach indicator yvar
    preserve
    gen byte one = 1
    expand 2, gen(_d)
    replace state_name = "Overall" if _d
    collapse (mean) y = `yvar' (sum) n_exc = one, by(state_name)
    gen str40 indicator = "`indicator'"
    merge 1:1 state_name using "$sb_tf_states", keep(master match) nogen
    merge 1:1 state_name indicator using "$sb_tf_base", keep(master match) nogen
    gen double pct_adj = (1 - share) * pctbase + share * 100 * y
    forvalues i = 1/`=_N' {
        post `H' ("`approach'") (state_name[`i']) ("`indicator'") (100 * y[`i']) (pctbase[`i']) ///
            (pct_adj[`i']) (n_exc[`i'])
    }
    restore
end

* ---- observed PSUs with their attributes -----------------------------------------------
use "$stage/NG_05_covariates.dta", clear
keep if !missing(combined_weight)
gen str12 psu_id_str = psu_id
merge m:1 psu_id_str using "$stage/NG_SB_universe.dta", keep(master match) keepusing(lga_key lga_sec_rate) nogen
assert !missing(lga_sec_rate)
gen byte rural = urban_rural == "rural"
gen byte state_id = .
local i 0
foreach s in Benue Gombe Kaduna Kebbi Niger {
    local ++i
    replace state_id = `i' if state_name == "`s'"
}
assert !missing(state_id, psu_insecurity_share)

egen byte _tag = tag(psu_id)
quietly summarize psu_insecurity_share if _tag, detail
local ins_p90 = r(p90)
di _n as text "Reported insecurity share, observed PSUs: mean " %5.2f r(mean) ", 90th percentile " %5.2f r(p90) ", max " %5.2f r(max)
quietly summarize lga_sec_rate if _tag, detail
di as text "LGA exclusion rate, observed PSUs: mean " %5.2f r(mean) ", 90th percentile " %5.2f r(p90) ", max " %5.2f r(max)

svyset psu_id [pweight = combined_weight], strata(state_name) singleunit(centered)

tempfile out mods
tempname P M
postfile `P' str30 approach str20 state_name str40 indicator double (pct_excluded_est pct_base pct_adjusted) long n_exc using `out', replace
postfile `M' str24 spec str40 indicator str24 term double (effect_pp_per_10pp se_pp p) long (n n_psu) using `mods', replace

* ---- (G) gradient regressions and predictions -------------------------------------------
foreach var of local indicators {
    foreach spec in G1_reported_insecurity G2_lga_exclusion_rate {
        local x = cond("`spec'" == "G1_reported_insecurity", "psu_insecurity_share", "lga_sec_rate")
        quietly svy: regress `var' c.`x' i.state_id i.rural
        matrix T = r(table)
        local c = colnumb(T, "`x'")
        local nobs = e(N)
        quietly levelsof psu_id if e(sample), local(_pl)
        local npsu : word count `_pl'
        post `M' ("`spec'") ("`var'") ("`x'") (T[1, `c'] * 10) (T[2, `c'] * 10) (T[4, `c']) (`nobs') (`npsu')
        di _n as text "`spec' / `var': +10pp in `x' changes coverage by " %6.2f T[1, `c'] * 10 " pp (se " %5.2f T[2, `c'] * 10 ", p = " %5.3f T[4, `c'] ")"

        if "`spec'" == "G1_reported_insecurity" {
            local scenarios "p90 one"
        }
        else local scenarios "own"
        foreach scen of local scenarios {
            preserve
            use `exc', clear
            if "`spec'" == "G1_reported_insecurity" {
                gen double psu_insecurity_share = cond("`scen'" == "p90", `ins_p90', 1)
            }
            predict double yhat, xb
            replace yhat = max(0, min(1, yhat))
            local label "`spec'_`scen'"
            _sb_post `P' "`label'" "`var'" yhat
            restore
        }
    }
}

* ---- (N) neighbour LGA ----------------------------------------------------------------------
tempfile lga cell stt cnt
foreach var of local indicators {
    * unweighted respondent and PSU counts by LGA
    preserve
    keep if !missing(`var')
    gen byte one = 1
    egen byte _t = tag(psu_id)
    collapse (sum) n_resp_lga = one n_psu_lga = _t, by(lga_key)
    save `cnt', replace
    restore

    * survey-weighted means by LGA, by state x urban/rural and by state
    preserve
    keep if !missing(`var')
    collapse (mean) c_lga = `var' [pweight = combined_weight], by(lga_key)
    merge 1:1 lga_key using `cnt', nogen
    save `lga', replace
    restore
    preserve
    keep if !missing(`var')
    collapse (mean) c_cell = `var' [pweight = combined_weight], by(state_name urban_rural)
    save `cell', replace
    restore
    preserve
    keep if !missing(`var')
    collapse (mean) c_state = `var' [pweight = combined_weight], by(state_name)
    save `stt', replace
    restore

    preserve
    use `exc', clear
    merge m:1 lga_key using `lga', keep(master match) nogen
    merge m:1 state_name urban_rural using `cell', keep(master match) nogen
    merge m:1 state_name using `stt', keep(master match) nogen
    gen double y_imp = c_lga if n_resp_lga >= $sb_min_lga_resp & !missing(c_lga)
    gen str8 source = "lga"
    replace source = "cell" if missing(y_imp) & !missing(c_cell)
    replace y_imp = c_cell if missing(y_imp)
    replace source = "state" if missing(y_imp)
    replace y_imp = c_state if missing(y_imp)
    assert !missing(y_imp)
    di _n as text "Neighbour imputation for `var': source of the value for the excluded PSUs"
    tab source
    summarize y_imp
    _sb_post `P' "N_neighbour_lga" "`var'" y_imp
    restore
}

postclose `P'
postclose `M'

use `mods', clear
format effect_pp_per_10pp se_pp %9.2f
format p %9.3f
di _n as text "Gradient regressions (effect on coverage, pp, of +10pp in the insecurity measure):"
list, noobs abbreviate(16)
export delimited using "$results/SB_gradient_models.csv", replace

use `out', clear
format pct_excluded_est pct_base pct_adjusted %9.1f
gen double diff_pp = pct_adjusted - pct_base
format diff_pp %9.1f
sort indicator approach state_name
di _n as text "Predicted coverage in the excluded PSUs and adjusted estimates (percent), Overall:"
list approach indicator n_exc pct_excluded_est pct_base pct_adjusted diff_pp if state_name == "Overall", ///
    sepby(indicator) noobs abbreviate(24)
export delimited using "$results/SB_gradient_neighbour_estimates.csv", replace
