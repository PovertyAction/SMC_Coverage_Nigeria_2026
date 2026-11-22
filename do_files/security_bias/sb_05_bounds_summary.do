* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* sb_05. Worst-case bounds, and one table that puts every approach side by side.
*
* Input:  $stage/NG_SB_universe.dta and the result files of sb_03 and sb_04
* Output: $results/SB_bounds.csv    bounds on coverage if the excluded PSUs had any
*                                   coverage from 0% to 100%
*         $results/SB_summary.csv   every approach, by state and indicator, with the
*                                   difference from the base estimate
*
* Bounds. The coverage estimate describes the PSUs we could work. If a share s of
* the original in-scope PSUs could not be worked, true coverage is
*     (1 - s) * base + s * c_excluded,
* for an unknown coverage c_excluded in the excluded PSUs. Setting c_excluded to
* 0% gives the lower bound and 100% the upper bound. No assumption about the
* excluded PSUs is needed, which makes the bounds wide: zero coverage is not
* plausible (the security PSUs that were partly worked had 75% Day 1 receipt;
* see sb_03), so the lower bound is a worst case, not a forecast.
*
* Two excluded sets:
*   security_unworked  original-draw PSUs excluded for security and never worked
*                      (the set used in sb_03 and sb_04)
*   all_unworked       every in-scope original-draw PSU with no interviews: security,
*                      other replaced, and no data
* The original draw is a probability sample with selection proportional to
* population, so each PSU stands for about the same population and s is a count
* share.
* ==============================================================

tempfile states base s1 s2 s3 s4 basepct

* ---- shares ----------------------------------------------------------------------------
use "$stage/NG_SB_universe.dta", clear
keep if is_original & in_universe
gen byte unw_security = is_security & !observed
gen byte unw_all = !observed
gen byte one = 1
expand 2, gen(_d)
replace state_name = "Overall" if _d
collapse (sum) n_inscope = one n_unw_security = unw_security n_unw_all = unw_all, by(state_name)
save `states'

import delimited "$results/SB_coverage_adjusted.csv", clear
keep state_name indicator pctbase
save `base'

* ---- bounds ----------------------------------------------------------------------------------
use `base', clear
merge m:1 state_name using `states', keep(match) nogen
expand 2, gen(_set)
gen str20 excluded_set = cond(_set == 0, "security_unworked", "all_unworked")
gen long n_excluded = cond(_set == 0, n_unw_security, n_unw_all)
gen double share = n_excluded / n_inscope
gen double share_pct = 100 * share
gen double lower_bound = (1 - share) * pctbase
gen double upper_bound = lower_bound + 100 * share
gen double width = upper_bound - lower_bound
keep excluded_set state_name indicator n_inscope n_excluded share_pct pctbase lower_bound upper_bound width
order excluded_set state_name indicator n_inscope n_excluded share_pct pctbase lower_bound upper_bound width
sort indicator excluded_set state_name
format share_pct pctbase lower_bound upper_bound width %9.1f
di _n as text "Bounds on coverage if the excluded PSUs had 0% to 100% coverage (percent):"
list excluded_set state_name indicator n_excluded share_pct pctbase lower_bound upper_bound, ///
    sepby(indicator excluded_set) noobs abbreviate(18)
export delimited using "$results/SB_bounds.csv", replace

* the security-set bounds go into the summary
keep if excluded_set == "security_unworked"
keep state_name indicator lower_bound upper_bound
rename (lower_bound upper_bound) (pct1 pct2)
reshape long pct, i(state_name indicator) j(k)
gen str40 approach = cond(k == 1, "bound_zero_coverage_in_excluded", "bound_full_coverage_in_excluded")
drop k
save `s4'

* ---- summary: stack every approach ---------------------------------------------------------
import delimited "$results/SB_coverage_adjusted.csv", clear
keep state_name indicator pctbase pctcomposition pctslot_nr
rename (pctbase pctcomposition pctslot_nr) (pct1 pct2 pct3)
reshape long pct, i(state_name indicator) j(k)
gen str40 approach = cond(k == 1, "base", cond(k == 2, "reweight_composition", "reweight_slot_nonresponse"))
drop k
save `s1'
keep if approach == "base"
rename pct pct_base
keep state_name indicator pct_base
save `basepct'

import delimited "$results/SB_tipping_grid.csv", clear
keep if inlist(delta_pp, 10, 20)
gen str40 approach = "tipping_" + string(delta_pp) + "pp_lower_in_excluded"
rename pct_adj pct
keep state_name indicator approach pct
save `s2'

import delimited "$results/SB_gradient_neighbour_estimates.csv", clear
rename pct_adjusted pct
keep state_name indicator approach pct
save `s3'

use `s1', clear
append using `s2'
append using `s3'
append using `s4'
merge m:1 state_name indicator using `basepct', keep(match) nogen
gen double diff_pp = pct - pct_base
order indicator state_name approach pct pct_base diff_pp
sort indicator state_name approach
format pct pct_base diff_pp %9.1f
export delimited using "$results/SB_summary.csv", replace

di _n as text "Every approach, Overall (percent):"
list approach indicator pct diff_pp if state_name == "Overall", sepby(indicator) noobs abbreviate(40)
