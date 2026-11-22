* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* 02. Stage-2 (within-PSU) selection probability and design weight.
*
* Input:  $stage\NG_01_prepped.dta
* Output: $stage\NG_02_weights.dta
*
* Rule (same as Phase 1): up to $hh_per_psu (11) households are drawn
* per PSU from the households in the PSU's draw pool. p2 =
* min(1, 11/N_j), design_weight = 1/p2.
*
* The merged file has the draw itself (in_draw, draw_selection_status
* = selected/backup) but only for drawn households. The pool N_j is
* therefore rebuilt as: households listed as eligible
* (listing_el03_eligible == "Eligible") OR drawn (in_draw == 1). In
* the Phase 2 file this reproduced the draw size min(11, N_j) in 420 of
* 438 PSUs (2026-10-12); the check below repeats it for both phases
* every run.
*
* Households outside the pool (ineligible, or survey-only with no
* listing record) get no design weight -- there is no basis for one.
*
* Stage 1: Phase 1 treated PSUs as self-weighting (PPS). The sample
* files also carry the stage-1 weight (base_weight = 1/incl_prob), and
* the PSU inclusion probabilities are NOT constant outside Phase 1.
* Set $use_stage1_weight = 1 in 00_master.do to multiply it in.
* Default is 0, matching Phase 1; ask the team which is intended.
* ==============================================================

use "$stage\NG_01_prepped.dta", clear

gen byte in_pool = (eligible_listing == 1) | (in_draw == 1)
label var in_pool "1 if in the stage-2 draw pool: listed eligible or drawn"
bysort psu_id: egen psu_n_pool = total(in_pool)
label var psu_n_pool "N_j: households in this PSU's stage-2 draw pool"

gen byte _sel = draw_selection_status == "selected"
gen byte _bk  = draw_selection_status == "backup"
bysort psu_id: egen psu_n_selected = total(_sel)
bysort psu_id: egen psu_n_backup   = total(_bk)
drop _sel _bk
label var psu_n_selected "Households selected (not backup) in this PSU"
label var psu_n_backup   "Backup households in this PSU"

* --------------------------------------------------------------
* Check: does the realized draw equal min(11, N_j)?
* --------------------------------------------------------------
egen byte _pt = tag(psu_id)
gen gap = psu_n_selected - min(${hh_per_psu}, psu_n_pool)
di as text "Selected households minus min(11, N_j), per PSU, by phase:"
tab gap psu_phase if _pt
count if _pt & gap != 0
di as text "`r(N)' PSU(s) have a draw size different from min(11, N_j); most are PSUs listed but not yet drawn (check psu_fieldwork_status):"
tab psu_fieldwork_status if _pt & gap != 0
drop gap

* --------------------------------------------------------------
* p2 and the design weight.
* --------------------------------------------------------------
gen double p2_selection = min(1, ${hh_per_psu} / psu_n_pool) if in_pool == 1 & psu_n_pool > 0
label var p2_selection "Stage-2 selection probability min(1, 11/N_j); missing outside the pool"

gen double design_weight_stage2 = 1 / p2_selection
label var design_weight_stage2 "1/p2_selection"

gen double design_weight = design_weight_stage2
if ${use_stage1_weight} {
    replace design_weight = design_weight_stage2 * base_weight
    count if in_pool == 1 & missing(base_weight)
    di as text "`r(N)' pool household(s) have no stage-1 base weight and so no design weight."
}
label var design_weight "Design weight: 1/p2 (x stage-1 base weight if use_stage1_weight==1)"

tabstat psu_n_pool if _pt, by(psu_phase) statistics(n min p25 p50 p75 max)
count if _pt & psu_n_pool > ${hh_per_psu}
di as text "`r(N)' PSU(s) have N_j > ${hh_per_psu} (p2 < 1)."
count if respondent == 1 & missing(design_weight)
di as text "`r(N)' respondent(s) have no design weight (outside the pool, e.g. survey-only households):"
tab merge_status if respondent == 1 & missing(design_weight), missing
drop _pt

label data "NG SMC: + stage-2 selection probability, design weight (step 02b)"
compress
save "$stage\NG_02_weights.dta", replace
