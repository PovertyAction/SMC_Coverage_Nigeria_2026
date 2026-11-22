* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* sb_02. Who was excluded for security reasons?
*
* Input:  $stage/NG_SB_universe.dta
* Output: $results/SB_exclusion_rates.csv    original-draw PSUs in the universe, by
*                                            state x urban/rural: how many were
*                                            completed, excluded, replaced for other
*                                            reasons
*         $results/SB_psu_profile.csv        frame characteristics by class
*         $results/SB_exclusion_model.csv    linear probability model of security
*                                            exclusion on frame covariates
*         $stage/NG_SB_universe.dta          updated with LGA exclusion rates
*
* Original-draw PSUs are the probability sample, so exclusion rates among them are
* the design-relevant ones. The profile and the model use every attempted PSU in
* the universe (original and reserve) to have more cases; Gombe has no security
* exclusions and is left out of the model.
* ==============================================================

use "$stage/NG_SB_universe.dta", clear

* ---- LGA exclusion rate (original-draw PSUs in the universe) ------------
gen str120 lga_key = state_name + "|" + lga_name
bysort lga_key: egen lga_n_orig = total(is_original & in_universe)
bysort lga_key: egen lga_n_sec_orig = total(is_original & is_security)
gen double lga_sec_rate = lga_n_sec_orig / lga_n_orig if lga_n_orig > 0
label var lga_n_orig "Original-draw PSUs in the universe in this LGA"
label var lga_sec_rate "Share of those excluded for security"
save "$stage/NG_SB_universe.dta", replace

* ---- 1. exclusion rates by state x urban/rural ----------------------------
preserve
keep if is_original & in_universe
gen byte f_comp = sb_class == "completed"
gen byte f_sec = is_security
gen byte f_oth = sb_class == "other_replaced"
gen byte f_nod = sb_class == "no_data"
gen byte one = 1
expand 2, gen(_d1)
replace urban_rural = "all" if _d1
expand 2, gen(_d2)
replace state_name = "Overall" if _d2
collapse (sum) n_inscope = one n_completed = f_comp n_security = f_sec ///
    n_other_replaced = f_oth n_no_data = f_nod n_observed = observed, by(state_name urban_rural)
gen double pct_security = 100 * n_security / n_inscope
gen double pct_observed = 100 * n_observed / n_inscope
format pct_security pct_observed %9.1f
di _n as text "Original-draw PSUs in the universe, by state and urban/rural:"
list, sepby(state_name) noobs abbreviate(16)
export delimited using "$results/SB_exclusion_rates.csv", replace
restore

* ---- 2. frame profile by class ---------------------------------------------
preserve
keep if in_universe
collapse (count) n_psu = psu_id (mean) mean_est_pop = est_pop mean_area_km2 = area_km2 ///
    mean_density = density share_rural = rural (median) median_est_pop = est_pop, ///
    by(is_original sb_class)
format mean_est_pop mean_area_km2 mean_density median_est_pop %9.1f
format share_rural %9.2f
di _n as text "Frame characteristics by class (universe PSUs):"
list, sepby(is_original) noobs abbreviate(16)
export delimited using "$results/SB_psu_profile.csv", replace
restore

* ---- 3. exclusion model ------------------------------------------------------
keep if in_universe & !missing(rural, ln_estpop) & state_name != "Gombe"
encode state_name, gen(state_id)
encode lga_key, gen(lga_id)
di _n as text "Linear probability model: security exclusion on state, rural and ln(est_pop)"
regress is_security i.state_id i.rural c.ln_estpop, vce(cluster lga_id)

tempname H
tempfile coefs
postfile `H' str40 term double (b se) long n using `coefs', replace
matrix B = e(b)
matrix V = e(V)
local names : colnames B
local nobs = e(N)
foreach nm of local names {
    local i = colnumb(B, "`nm'")
    if V[`i', `i'] > 0 post `H' ("`nm'") (B[1, `i']) (sqrt(V[`i', `i'])) (`nobs')
}
postclose `H'
use `coefs', clear
export delimited using "$results/SB_exclusion_model.csv", replace
list, noobs
