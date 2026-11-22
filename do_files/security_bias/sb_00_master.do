* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 21, 2026
*
* MASTER DO FILE -- security-exclusion bias.
*
* Some PSUs could not be worked for security reasons (the PSU or the route to it
* was unsafe). Most were coded and replaced by a reserve PSU without listing or
* interviewing; a few were listed or partly interviewed before the team was
* interrupted. The coverage estimates therefore describe the accessible
* population. This pipeline describes who was excluded and asks how much
* excluding them could move the coverage estimates, under several explicit
* assumptions (the outcome is unobserved for almost all excluded PSUs, so no
* assumption-free estimate exists).
*
* Universe: every PSU the field team attempted (File B), minus PSUs found to be
* out of scope (replaced because they had no structures or eligible households,
* farmland, river, or were a military base, commercial area or institution, or
* listed with no eligible households). Out-of-scope PSUs are dropped and ignored.
* Security exclusion = replacement reason 1 (PSU not safe) or 2 (access route not
* safe), plus reason 3 or 4 PSUs whose field note describes insecurity or access.
*
*   sb_01  sb_01_build_universe.do      File B -> NG_SB_universe (one row per PSU,
*                                       class, security flag, frame covariates)
*   sb_02  sb_02_exclusion_profile.do   who was excluded: rates and PSU profile
*                                       by state/urban-rural, exclusion model
*   sb_03  sb_03_adjust_coverage.do     coverage under: (1) reweighting to the
*                                       original-draw composition, (2) a tipping-
*                                       point grid, (3) the partly worked PSUs
*   sb_04  sb_04_gradient_neighbours.do coverage in the excluded PSUs predicted
*                                       from an insecurity gradient and from
*                                       neighbouring LGAs
*   sb_05  sb_05_bounds_summary.do      worst-case bounds (0% to 100% coverage in
*                                       the excluded PSUs) and a summary table of
*                                       every approach
*
* Needs the coverage pipeline's stage file NG_05_covariates (run 00_master.do
* first). Paths come from 00_globals.do and config.do. Usage (Windows wrapper):
*   stata "<repo>\do_files\security_bias\sb_00_master.do"
* ==============================================================

version 18
clear all
set more off
set linesize 200

* --------------------------------------------------------------
* Find the repo root: walk up from the working directory to .here
* --------------------------------------------------------------
local p "`c(pwd)'"
local found 0
forvalues i = 1/6 {
    capture confirm file "`p'/.here"
    if _rc == 0 {
        local found 1
        continue, break
    }
    local p "`p'/.."
}
if `found' == 0 {
    di as error "Could not find .here: run from inside the repo."
    exit 601
}
quietly cd "`p'"
global project_path "`c(pwd)'"
di as text "Project root: $project_path"

do "$project_path/do_files/00_globals.do"
global sb_code "$project_path/do_files/security_bias"

capture confirm file "$stage/NG_05_covariates.dta"
if _rc {
    di as error "NG_05_covariates.dta not found in $stage: run the coverage pipeline (00_master.do) first."
    exit 601
}

capture log close sb
log using "$logs/sb_00_master.log", replace text name(sb)

foreach s in sb_01_build_universe sb_02_exclusion_profile sb_03_adjust_coverage ///
    sb_04_gradient_neighbours sb_05_bounds_summary {
    di _n as text "{hline 70}" _n "STEP: `s'" _n "{hline 70}"
    do "$sb_code/`s'.do"
}

di _n as result "SECURITY-EXCLUSION PIPELINE COMPLETE. Results in $results (files SB_*.csv)"
log close sb
