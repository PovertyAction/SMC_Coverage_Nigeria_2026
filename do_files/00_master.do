* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* MASTER DO FILE -- Nigeria SMC Coverage Survey, FINAL analysis
* (Phase 1 + Phase 2, complete fieldwork, 19 Nov 2026 data delivery)
*
* Re-run of the Phase 1 / Interim pipeline on the final data. Starts
* from the team's merged file (File A),
*   household_merged_listing_survey_tracker_phase1_phase2.dta
* which has listing (prefix listing_), PSU tracker (prefix psu_), draw/
* sampling fields and the survey variables (ORIGINAL names, NO prefix --
* the interim file prefixed them survey_) on one row per household.
*
* Run this file to run everything, in order. Every step is called from
* here and the number is the run order. Each step reads the previous
* step's stage file from $stage and writes its own, so a step can also
* be run alone (run the globals section, then "do" the step) as long as
* its input stage file exists from an earlier full run.
*
*   00a 00a_verify_data_format.do  checks the delivered files against
*                                  what the pipeline expects (keys,
*                                  counts, required variables); stops on
*                                  failure
*   01  01_prep_merged_data.do     merged file + PSU frame -> NG_01_prepped
*   02  02_calc_design_weights.do  NG_01 -> NG_02_weights
*   03  03_calc_nonresponse_weights.do  NG_02 -> NG_03_weighted
*   04  04_construct_indicators.do NG_03 -> NG_04_constructed
*   05  05_construct_covariates.do NG_04 -> NG_05_covariates
*   06-11 coverage outputs         NG_05 -> outputs (independent steps;
*                                  step 09, reasons for non-coverage, is ON HOLD)
*   12  12_map_coverage_by_lga.py  PYTHON, run after this master
*
* Local paths: copy config.do.template to config.do (gitignored) and set
*   global data_root  "<project Data folder>"   (contains Clean_data_noPII
*                                                 and Sample)
* NO DATA LIVES IN THIS REPO (see .gitignore).
*
* Usage (Windows, from the project's Stata wrapper):
*   stata "<repo>\do_files\00_master.do"
* ==============================================================

version 18
clear all
set more off
set linesize 200

* --------------------------------------------------------------
* Find the repo root: walk up from the working directory until the
* .here marker is found.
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

* Local configuration (gitignored): defines $work_root and $data_root.
capture confirm file "$project_path/config.do"
if _rc {
    di as error "config.do not found. Copy config.do.template to config.do and set work_root."
    exit 601
}
do "$project_path/config.do"
if "$data_root" == "" | "$work_root" == "" {
    di as error "config.do must define global work_root and global data_root."
    exit 198
}

* --------------------------------------------------------------
* Data inputs (outside the repo).
* --------------------------------------------------------------
global clean_data "$data_root/Clean_data_noPII"
global sample_dir "$data_root/Sample"
global code       "$project_path/do_files"

* Main input: File A (household-level merged file).
global merged_file "$clean_data/household_merged_listing_survey_tracker_phase1_phase2.dta"
global psu_tracker "$clean_data/psu_status_tracker_phase1_phase2.dta"
global psu_popest  "$clean_data/psu_population_estimates.dta"

* PSU frame files (sampling side). psu_id -> EZ_ID, state, urban_rural,
* pop; EZ_ID + state -> area_km2, stage-1 probabilities.
global preload_p12      "$sample_dir/IPA NG EZ SurveyCTO Preloads/EZs_IPA_NGA_Study3_2026_PHASE_1_and_2_PHASE_2_FIX.xlsx"
global preload_reserve  "$sample_dir/IPA NG EZ SurveyCTO Preloads/EZs_IPA_NGA_Study3_2026_RESERVE.xlsx"
global preload_extended "$sample_dir/IPA NG EZ SurveyCTO Preloads/EZs_IPA_NGA_Study3_2026_RESERVE_EXTENDED.xlsx"
* Niger-only reserve preload: holds 9 fielded Niger replacement PSUs that are
* in none of the three preloads above (found 2026-11-20).
global preload_niger    "$sample_dir/IPA NG EZ SurveyCTO Preloads/EZs_IPA_NGA_Study3_2026_RESERVE_NIGER_ONLY.xlsx"
global sample_p1        "$sample_dir/PSU_sample_phase1_NGA_SMC_coverage.dta"
global sample_p2        "$sample_dir/PSU_sample_phase2_NGA_SMC_coverage.dta"
global sample_reserve   "$sample_dir/PSU_sample_reserve_NGA_SMC_coverage.dta"
global sample_extended  "$sample_dir/PSU_sample_reserve_extended_Converted.xlsx"

* --------------------------------------------------------------
* Outputs. Nothing is written inside the repo: intermediate datasets and
* results live in the project root folder ($work_root, set in config.do),
* as in the earlier rounds:
*   Pipeline_outputs   intermediate (stage) datasets from steps 01-05
*   Results            estimates and tables used to build report tables
*   Results/Stata_versions, Results/Figures, Log
* --------------------------------------------------------------
global stage       "$work_root/Pipeline_outputs"
global results     "$work_root/Results"
global results_dta "$work_root/Results/Stata_versions"
global figures     "$work_root/Results/Figures"
global logs        "$work_root/Log"
foreach d in "$stage" "$results" "$results_dta" "$figures" "$logs" {
    capture mkdir "`d'"
}

* --------------------------------------------------------------
* Switches (defaults match Phase 1 / the interim working assumptions;
* each is an open question for the PI/team).
* --------------------------------------------------------------
* Stage-2 design rule: up to this many households drawn per PSU.
global hh_per_psu 11

* 0 = treat the PSU draw as self-weighting (Phase 1 treatment);
* 1 = multiply in the stage-1 weight (1/incl_prob from the sample files).
global use_stage1_weight 0

* --------------------------------------------------------------
* Which steps to run. Defaults run everything (step 0 = the 00a data
* check). To run part of the pipeline set these BEFORE calling this
* file, e.g. from a small launcher do-file:
*     cd "<repo>"
*     global start_step 6
*     global stop_step  8
*     do "do_files/00_master.do"
* A step needs the stage file of the step before it from an earlier run
* (steps 6-11 all read NG_05). Step 9 (reasons for non-coverage, T.03
* analysis) is ON HOLD per the PI (2026-11-20): it also needs recoding for
* numeric T.03 codes because the final data have no value labels. Set
* global run_step09 1 to include it once that is fixed.
* --------------------------------------------------------------
if "$start_step" == "" global start_step 0
if "$stop_step"  == "" global stop_step  99
if "$run_step09" == "" global run_step09 0

if $start_step >= 2 {
    local k = min($start_step - 1, 5)
    local f : dir "$stage" files "NG_0`k'_*.dta"
    if `"`f'"' == "" {
        di as error "Step $start_step needs stage file NG_0`k'_*.dta in $stage; run the earlier steps first."
        exit 601
    }
}

if "$logname" == "" {
    global logname "00_master"
    if $start_step > 0 | $stop_step < 99 global logname "00_master_steps${start_step}_to_${stop_step}"
}
capture log close _all
log using "$logs/${logname}.log", replace text

* --------------------------------------------------------------
* Run the steps, timing each. Timings are appended to
* $logs/step_timings.csv (run time stamp, step, script, seconds).
* --------------------------------------------------------------
local steps `" "0 00a_verify_data_format" "1 01_prep_merged_data" "2 02_calc_design_weights" "3 03_calc_nonresponse_weights" "4 04_construct_indicators" "5 05_construct_covariates" "6 06_coverage_indicators" "7 07_coverage_by_covariates" "8 08_robustness_indicators" "9 09_reasons_for_noncoverage" "10 10_coverage_by_lga" "11 11_recall_period_summary" "'
local runstamp = subinstr("`c(current_date)' `c(current_time)'", ",", "", .)

capture confirm file "$logs/step_timings.csv"
local newfile = _rc
tempname fh
file open `fh' using "$logs/step_timings.csv", write append text
if `newfile' file write `fh' "run_started,step,script,seconds" _n

foreach s of local steps {
    gettoken n label : s
    local label = trim("`label'")
    if `n' < $start_step | `n' > $stop_step continue
    if `n' == 9 & $run_step09 != 1 {
        di as text _n "Step 9 (`label') is ON HOLD; skipped."
        continue
    }
    timer clear 1
    timer on 1
    do "$code/`label'.do"
    timer off 1
    quietly timer list 1
    local secs = string(r(t1), "%9.1f")
    di as result _n "TIMING: step `n' (`label'): `secs' seconds"
    file write `fh' `"`runstamp',`n',`label',`secs'"' _n
}
file close `fh'

log close
