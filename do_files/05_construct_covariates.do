* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 05. Explanatory covariates and household wealth index (Nigeria SMC).
*
* Input:  $stage\NG_04_constructed.dta
* Output: $stage\NG_05_covariates.dta
*         $results\NG_wealth_pca_loadings.csv (+ log diagnostics)
*
* Builds, on interviewed households:
*   1. Context (H.03 insecurity, H.04 seasonal inaccessibility)
*      -> insecurity, seasonal_inaccess (0/1, household report) and the
*      PSU-level share of respondents reporting each. Both vary within
*      PSUs (about 40-50% of PSUs have mixed answers), so they are
*      respondent reports, not clean PSU attributes.
*   2. Respondent characteristics: resp_female, resp_age (numeric),
*      resp_age3 (3 groups), resp_secondary (completed secondary+).
*   3. Section G indicators, kept SEPARATE from the core wealth index:
*      water_improved, toilet_improved, no_toilet, treat_water.
*   4. Household wealth index from assets (Section E) and observed housing
*      (Section F), by PCA on a correlation matrix (Filmer-Pritchett),
*      with a variant that adds Section G. Scores and quintiles.
*
* Choices that are the analyst's to revisit are marked CHOICE.
* ==============================================================

use "$stage\NG_04_constructed.dta", clear

* --------------------------------------------------------------
* Survey variables carry their original names in the final file (the
* interim file prefixed them survey_). Confirm the ones used here exist.
* --------------------------------------------------------------
local needed c02_sex c03_age c04_school c05_school_level c06_school_complete ///
    h03_insecurity h04_seasonal_access ///
    e01_electricity e02_radio e03_tv e04_fridge e05_computer e06_mobile ///
    e07_smartphone e08_bicycle e09_motorcycle e10_car e11_cart e13_land ///
    e14_livestock e15a_cows e15b_cattle e15c_pigs e15d_goats ///
    e15e_sheep e15f_poultry e16_bank e17_mobile_money ///
    f01_floor f02_roof f03_walls g01_water_source g02_toilet g03_treat_water
foreach v of local needed {
    confirm variable `v'
}

* --------------------------------------------------------------
* 1. Context: H.03 insecurity, H.04 seasonal inaccessibility (0/1).
* --------------------------------------------------------------
gen byte insecurity        = h03_insecurity        if inlist(h03_insecurity, 0, 1)
gen byte seasonal_inaccess = h04_seasonal_access   if inlist(h04_seasonal_access, 0, 1)
label var insecurity        "H.03 Area affected by insecurity/conflict limiting access (respondent report)"
label var seasonal_inaccess "H.04 Area inaccessible in some season (respondent report)"
bysort psu_id: egen psu_insecurity_share        = mean(insecurity)
bysort psu_id: egen psu_seasonal_inaccess_share = mean(seasonal_inaccess)
label var psu_insecurity_share        "Share of this PSU's respondents reporting insecurity"
label var psu_seasonal_inaccess_share "Share of this PSU's respondents reporting seasonal inaccessibility"

* --------------------------------------------------------------
* 2. Respondent characteristics.
* --------------------------------------------------------------
* Sex. The field is free text in several languages. Mapping: female =
* Female, Mace (Hausa), Kwase; male = Male, Namiji (Hausa). "Nomso" (4
* cases) cannot be classified and is left missing -- ask the team what
* it is.
gen byte resp_female = .
replace resp_female = 1 if inlist(lower(c02_sex), "female", "mace", "kwase")
replace resp_female = 0 if inlist(lower(c02_sex), "male", "namiji")
label define resp_female 0 "Male" 1 "Female"
label values resp_female resp_female
label var resp_female "Respondent is female"
count if missing(resp_female)
di as text "`r(N)' respondent(s) with unclassified sex (left missing):"
tab c02_sex if missing(resp_female), missing

* Age. C.03 is text like "35 years". A couple of cases say
* "38 months"/"53 months" but must be years: the numeric part is taken
* as years for every case, as requested.
gen double resp_age = real(regexs(1)) if regexm(c03_age, "^ *([0-9]+)")
gen byte resp_age_unit_months = regexm(lower(c03_age), "month")
label var resp_age "Respondent age in years (numeric part of C.03; 'months' entries taken as years)"
label var resp_age_unit_months "1 if C.03 was recorded in months (taken as years)"
count if resp_age_unit_months == 1
di as text "`r(N)' age entries recorded in months, treated as years."
count if missing(resp_age)
di as text "`r(N)' respondents with no parsable age."
count if resp_age < 15 & !missing(resp_age)
di as text "`r(N)' respondents aged under 15 (check)."

* CHOICE: three age groups from the sample's own distribution (terciles
* at ~26 and ~35; heaped at multiples of 5, so groups are not exactly
* equal): 13-25 / 26-35 / 36+.
local c1 25
local c2 35
gen byte resp_age3 = .
replace resp_age3 = 1 if resp_age <= `c1'
replace resp_age3 = 2 if resp_age > `c1' & resp_age <= `c2'
replace resp_age3 = 3 if resp_age > `c2' & !missing(resp_age)
label define resp_age3 1 "Up to `c1'" 2 "`=`c1'+1'-`c2'" 3 "`=`c2'+1'+"
label values resp_age3 resp_age3
label var resp_age3 "Respondent age group (tercile-like cut points)"
tab resp_age3, missing
di as text "Age groups: 1 = up to `c1'; 2 = `=`c1'+1'-`c2'; 3 = `=`c2'+1'+"

* Schooling: 1 if completed secondary or higher (C.06 = secondary or
* higher); 0 if never attended school (C.04 = No), or highest level
* completed is none/primary; missing if C.06 is "other" (-666).
gen byte resp_secondary = .
replace resp_secondary = 1 if inlist(c06_school_complete, 2, 3)
replace resp_secondary = 0 if inlist(c06_school_complete, 0, 1)
replace resp_secondary = 0 if c04_school == 0
replace resp_secondary = . if c06_school_complete == -666
label define resp_secondary 0 "No school / primary" 1 "Secondary or higher"
label values resp_secondary resp_secondary
label var resp_secondary "Respondent completed secondary or higher (C.06); 'other' set missing"
tab resp_secondary, missing
tab c06_school_complete resp_secondary, missing

* --------------------------------------------------------------
* 3. Section G indicators (kept separate from the core index).
* "Other" (-666) is missing. CHOICE: spring is treated as NOT improved
* because the form does not say whether it is protected.
* --------------------------------------------------------------
gen byte water_improved = inlist(g01_water_source, 1, 2, 5) if inlist(g01_water_source, 1, 2, 3, 4, 5)
label var water_improved "Main drinking water: piped, well/borehole or rainwater (G.01); spring counted as unimproved"
gen byte toilet_improved = inlist(g02_toilet, 1, 2) if inlist(g02_toilet, 1, 2, 3, 4)
label var toilet_improved "Flush toilet or improved latrine (G.02)"
gen byte no_toilet = (g02_toilet == 4) if inlist(g02_toilet, 1, 2, 3, 4)
label var no_toilet "No toilet facility (G.02)"
gen byte treat_water = g03_treat_water if inlist(g03_treat_water, 0, 1)
label var treat_water "Household treats drinking water (G.03)"

* --------------------------------------------------------------
* 4. Wealth index components.
* --------------------------------------------------------------
* Electricity (E.01): grid/mini-grid vs off-grid (solar home system,
* generator, batteries/lantern); no electricity is the reference.
gen byte elec_grid    = inlist(e01_electricity, 1, 2) if inlist(e01_electricity, 1, 2, 3, 4, 5, 6)
gen byte elec_offgrid = inlist(e01_electricity, 3, 4, 5) if inlist(e01_electricity, 1, 2, 3, 4, 5, 6)

* Durable assets (0/1).
foreach pair in e02_radio e03_tv e04_fridge e05_computer e06_mobile e07_smartphone ///
    e08_bicycle e09_motorcycle e10_car e11_cart {
    local nm = substr("`pair'", 5, .)
    gen byte own_`nm' = `pair' if inlist(`pair', 0, 1)
}
gen byte own_land = e13_land if inlist(e13_land, 0, 1)
gen byte bank_account = e16_bank if inlist(e16_bank, 0, 1)
gen byte mobile_money = e17_mobile_money if inlist(e17_mobile_money, 0, 1)

* Livestock: tropical livestock units. Counts were only asked if E.14 =
* yes; -999/-888 (don't know/refused) become missing. CHOICE:
* coefficients cows 0.7, cattle 0.5, pigs 0.2, goats and sheep 0.1,
* poultry 0.01.
* Raw counts have runaway values (cows up to 182, goats/sheep 100,
* poultry 200; cattle and pigs each have a 99 that looks like a filler
* code), so each count is winsorized at its own 99th percentile BEFORE
* the TLU sum, and TLU enters the wealth index only as two dummies
* (below), not as a continuous component.
foreach v of varlist e15* {
    replace `v' = . if `v' < 0
    quietly _pctile `v', p(99)
    local p99 = r(r1)
    quietly count if `v' > `p99' & !missing(`v')
    di as text "`v': `r(N)' value(s) above the 99th percentile (`p99') winsorized."
    replace `v' = `p99' if `v' > `p99' & !missing(`v')
}
gen double tlu = 0
foreach pair in "e15a_cows 0.7" "e15b_cattle 0.5" "e15c_pigs 0.2" "e15d_goats 0.1" ///
    "e15e_sheep 0.1" "e15f_poultry 0.01" {
    tokenize `pair'
    replace tlu = tlu + `2' * `1' if !missing(`1')
    replace tlu = . if missing(`1') & e14_livestock == 1
}
replace tlu = 0 if e14_livestock == 0
count if missing(tlu) & !missing(e14_livestock)
di as text "`r(N)' household(s) with livestock but a missing count (don't know/refused): tlu missing."
label var tlu "Tropical livestock units (component counts winsorized at their 99th percentile)"

* CHOICE: livestock enters the index as categories, not as the skewed
* continuous TLU: none (reference) / some (0 < TLU < 1) / large (TLU >= 1,
* about 1.4 cows).
gen byte tlu_some  = (tlu > 0 & tlu < 1) if !missing(tlu)
gen byte tlu_large = (tlu >= 1)          if !missing(tlu)
label var tlu_some  "Livestock: some (0 < TLU < 1)"
label var tlu_large "Livestock: large (TLU >= 1)"
tab tlu_some tlu_large, missing

* Housing materials observed (F.01-F.03). CHOICE: "finished" follows the
* usual DHS grouping; "other" (-666) is missing.
*   floor:  parquet, vinyl, ceramic tiles, cement, carpet (5-9)
*   roof:   metal/tin, calamine/cement fiber, ceramic tiles, cement,
*           shingles (8, 10-13)
*   walls:  cement, stone with lime/cement, bricks, cement blocks,
*           covered adobe, wood planks (10-15)
gen byte floor_finished = inrange(f01_floor, 5, 9) if f01_floor != -666 & !missing(f01_floor)
gen byte roof_finished  = inlist(f02_roof, 8, 10, 11, 12, 13) if f02_roof != -666 & !missing(f02_roof)
gen byte walls_finished = inrange(f03_walls, 10, 15) if f03_walls != -666 & !missing(f03_walls)
label var floor_finished "Finished floor (F.01)"
label var roof_finished  "Finished roof (F.02)"
label var walls_finished "Finished walls (F.03)"

local core elec_grid elec_offgrid own_radio own_tv own_fridge own_computer ///
    own_mobile own_smartphone own_bicycle own_motorcycle own_car own_cart ///
    own_land tlu_some tlu_large bank_account mobile_money floor_finished roof_finished walls_finished
local secG water_improved toilet_improved treat_water

* Missing components (don't know / "other"): replaced by the sample
* mean for index scoring only, so households are not dropped. The
* original variables keep their missing values.
gen int n_comp_imputed = 0
foreach v of local core {
    quietly count if missing(`v')
    if r(N) > 0 {
        quietly summarize `v'
        gen double `v'_p = cond(missing(`v'), r(mean), `v')
        replace n_comp_imputed = n_comp_imputed + 1 if missing(`v')
    }
    else {
        gen double `v'_p = `v'
    }
}
foreach v of local secG {
    quietly count if missing(`v')
    if r(N) > 0 {
        quietly summarize `v'
        gen double `v'_p = cond(missing(`v'), r(mean), `v')
    }
    else {
        gen double `v'_p = `v'
    }
}
label var n_comp_imputed "Core wealth components imputed with the mean (missing/other)"

* Drop constant components (PCA cannot use them).
local core_p
foreach v of local core {
    quietly summarize `v'_p
    if r(sd) > 0 local core_p `core_p' `v'_p
    else di as text "Dropping constant component `v'"
}
local g_p
foreach v of local secG {
    quietly summarize `v'_p
    if r(sd) > 0 local g_p `g_p' `v'_p
}

* ---- Core index (assets + housing) --------------------------------
di as text _n "=== Wealth index, core (Section E + F)"
pca `core_p', components(1)
estat kmo
matrix Lc = e(L)
predict double wealth_idx, score
* Sign: higher = wealthier. Orient so the index correlates positively
* with the simple count of durable assets.
egen byte _asset_count = rowtotal(own_tv own_fridge own_computer own_smartphone own_motorcycle own_car own_radio own_bicycle)
quietly correlate wealth_idx _asset_count
if r(rho) < 0 {
    replace wealth_idx = -wealth_idx
    matrix Lc = -1 * Lc
    di as text "Index sign flipped so higher = wealthier."
}
quietly correlate wealth_idx _asset_count
di as text "Correlation of wealth_idx with simple asset count: " %5.2f r(rho)
drop _asset_count
label var wealth_idx "Household wealth index, PCA of assets + housing (Section E+F); higher = wealthier"

* ---- Variant adding Section G --------------------------------------
di as text _n "=== Wealth index, core + Section G"
pca `core_p' `g_p', components(1)
matrix Lg = e(L)
predict double wealth_idx_g, score
quietly correlate wealth_idx_g wealth_idx
if r(rho) < 0 {
    replace wealth_idx_g = -wealth_idx_g
    matrix Lg = -1 * Lg
}
quietly correlate wealth_idx_g wealth_idx
di as text "Correlation of the with-G index and the core index: " %5.2f r(rho)
label var wealth_idx_g "Household wealth index including Section G water/sanitation; higher = wealthier"

* Quintiles: weighted (by the survey weight, so households without a
* weight are missing) and unweighted.
foreach x in wealth_idx wealth_idx_g {
    local q = cond("`x'" == "wealth_idx", "wealth_q5", "wealth_q5_g")
    xtile `q' = `x' [pweight = combined_weight], nq(5)
    xtile `q'_unw = `x', nq(5)
    label var `q' "Wealth quintile (1 = poorest), weighted by combined_weight"
    label var `q'_unw "Wealth quintile (1 = poorest), unweighted"
}
tab wealth_q5, missing
tab wealth_q5_unw, missing

* Loadings to CSV for the record.
preserve
    clear
    local rn : rownames Lc
    svmat double Lc, names(L)
    rename L1 loading_core
    keep loading_core
    gen str32 component = ""
    local i 1
    foreach n of local rn {
        replace component = "`n'" in `i'
        local ++i
    }
    replace component = regexr(component, "_p$", "")
    tempfile lc
    save `lc'
restore
preserve
    clear
    local rn : rownames Lg
    svmat double Lg, names(L)
    rename L1 loading_with_g
    keep loading_with_g
    gen str32 component = ""
    local i 1
    foreach n of local rn {
        replace component = "`n'" in `i'
        local ++i
    }
    replace component = regexr(component, "_p$", "")
    merge 1:1 component using `lc', nogenerate
    order component loading_core loading_with_g
    list, noobs clean
    export delimited using "$results\NG_wealth_pca_loadings.csv", replace
restore

foreach v of local core {
    capture drop `v'_p
}
foreach v of local secG {
    capture drop `v'_p
}
label data "NG: interviewed households + covariates and wealth index (step 05)"
compress
save "$stage\NG_05_covariates.dta", replace
