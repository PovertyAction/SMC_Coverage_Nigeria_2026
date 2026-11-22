* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 00_globals. Paths shared by every pipeline in this repo (the coverage
* pipeline, 00_master.do, and the security-exclusion pipeline,
* security_bias/sb_00_master.do): local configuration, data inputs and
* output folders.
*
* Not run on its own. A master do-file first finds the repo root (the .here
* marker), sets $project_path, then runs this file.
* ==============================================================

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
*   Pipeline_outputs   intermediate (stage) datasets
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
