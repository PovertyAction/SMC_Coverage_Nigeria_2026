* ==============================================================
* Project:   Givewell Nigeria SMC Coverage 2026
* Author:    Steven Glazerman
* Copyright: © 2026 Innovations for Poverty Action
* Date:      Started November 19, 2026
*
* D01. Does Day 1 SMC receipt (coverage) change with the ORDER in
*      which households in a PSU were interviewed?
*
* Why: replaced PSUs (and any PSU whose work was spread over several
* days) are kept in the sample on the assumption that the order in which
* households were completed is not correlated with coverage. If the
* easy-to-reach/at-home households were interviewed first and differ in
* coverage from those reached later, that assumption fails.
*
* Test: among PSUs whose completed interviews span MORE THAN ONE DAY,
* regress the coverage indicator on interview order within the PSU, with
* PSU fixed effects (so only within-PSU variation is used), SEs clustered
* by PSU. Order is measured two ways:
*   order_std  rank of the interview in the PSU (date, then start time),
*              scaled 0 (first) to 1 (last); coefficient = change in
*              coverage from first to last interview
*   day        day of fieldwork in the PSU: day 1, day 2, day 3+
*
* Outcome: smc_day1_received (= t01_received, T.01), 0/1 among completed
* interviews with a selected 3-59 month child; -999 set to missing.
*
* Unweighted (the question is about within-PSU association, not a
* population estimate). Inputs: File A only. Output: log + csv.
*
* Caveat: later interviews also have a longer recall period since the
* last cycle; that is part of what "order" captures here and is not
* separated out.
* ==============================================================

version 18
clear all
set more off
set linesize 200

* Standalone setup: find repo root and config unless run from the master.
if "$merged_file" == "" {
    local p "`c(pwd)'"
    forvalues i = 1/6 {
        capture confirm file "`p'/.here"
        if _rc == 0 continue, break
        local p "`p'/.."
    }
    quietly cd "`p'"
    global project_path "`c(pwd)'"
    do "$project_path/config.do"
    global merged_file "$data_root/Clean_data_noPII/household_merged_listing_survey_tracker_phase1_phase2.dta"
    global results "$work_root/Results"
    capture mkdir "$results"
}

use hhid psu_id state_name psu_is_replaced psu_tracker_status interview_completed ///
    interview_start_date interview_start_time submissiondate t01_received ///
    using "$merged_file", clear

keep if interview_completed == 1
count

* ---- outcome
gen byte y = t01_received if inlist(t01_received, 0, 1)
label var y "Day 1 SMC received (T.01)"
tab t01_received, missing

* ---- interview timestamp and order within PSU
* interview_start_time holds only a DATE in the final file (the time of day
* was stripped), so the interview day is the finest reliable measure of
* order. The date is taken from interview_start_date, or from
* interview_start_time where that is blank (1 interview).
gen double idate = date(interview_start_date, "YMD")
replace idate = date(interview_start_time, "YMD") if missing(idate)
format idate %td
count if missing(idate)
di as text "`r(N)' completed interviews with no interview date (dropped)."
drop if missing(idate)

* Upload time (submissiondate) is available to the second but reflects when
* the form reached the server, not when the interview happened; used ONLY as
* a rough within-day tie-breaker for the secondary order measure.
gen double upload = clock(submissiondate, "MDY hms")
count if missing(upload)
di as text "`r(N)' interviews with unparsable upload time."
replace upload = 0 if missing(upload)

keep if !missing(y)
count
sort psu_id idate upload hhid
by psu_id: gen int order = _n
by psu_id: gen int n_int = _N
by psu_id: gen double order_std = (order - 1) / (n_int - 1) if n_int > 1

by psu_id idate: gen byte newday = _n == 1
by psu_id: egen int n_days = total(newday)
by psu_id: egen double first_day = min(idate)
by psu_id: egen double last_day  = max(idate)
gen int day = idate - first_day + 1
* continuous position in the PSU's fieldwork window, 0 = first day, 1 = last day
gen double day_std = (idate - first_day) / (last_day - first_day) if last_day > first_day
gen byte daycat = min(day, 3)
label define daycat 1 "Day 1" 2 "Day 2" 3 "Day 3+"
label values daycat daycat

gen byte multiday = n_days > 1
egen byte pt = tag(psu_id)
di as text _n "PSUs by number of interview days:"
tab n_days if pt
di as text "Interviews and PSUs in multi-day PSUs:"
count if multiday
count if pt & multiday
tab state_name multiday if pt, row
gen byte replaced = psu_is_replaced == 1
tab replaced multiday if pt

* ---- 1. descriptive: coverage by fieldwork day, multi-day PSUs
di as text _n "=== Coverage by fieldwork day within multi-day PSUs (unweighted) ==="
tabstat y if multiday, by(daycat) statistics(n mean) format(%6.3f)
di as text "Single-day PSUs for reference:"
tabstat y if !multiday, statistics(n mean) format(%6.3f)

* PSU-demeaned means (what the FE model compares)
bysort psu_id: egen double psu_mean_y = mean(y)
gen double y_dm = y - psu_mean_y
di as text "Mean of (y - PSU mean) by fieldwork day (0 = no order effect):"
tabstat y_dm if multiday, by(daycat) statistics(n mean) format(%7.4f)

* ---- 2. within-PSU regressions
di as text _n "=== A. PRIMARY: position in fieldwork window by DAY (0=first day, 1=last day), PSU FE ==="
areg y day_std if multiday, absorb(psu_id) vce(cluster psu_id)
estimates store A_all
local b_all = _b[day_std]
local se_all = _se[day_std]

di as text _n "=== A2. SECONDARY: rank order by day then upload time (0=first, 1=last), PSU FE ==="
di as text "(upload time is only a rough proxy for interview order within a day)"
areg y order_std if multiday, absorb(psu_id) vce(cluster psu_id)
estimates store A2_order

di as text _n "=== B. Fieldwork day (ref = Day 1), PSU fixed effects ==="
areg y i.daycat if multiday, absorb(psu_id) vce(cluster psu_id)
estimates store B_day
testparm i.daycat

* C. Replaced PSUs: none of them is a multi-day PSU, so this test cannot be
* run on them directly (the order assumption for the replaced PSUs rests on
* the multi-day PSUs generally).
di as text _n "=== C. Multi-day PSUs that were replaced ==="
count if pt & multiday & replaced
di as text "(0 means the replaced PSUs cannot be tested directly)"

di as text _n "=== D. Day effect (day_std) by state ==="
encode state_name, gen(state_n)
areg y c.day_std#i.state_n if multiday, absorb(psu_id) vce(cluster psu_id)
estimates store D_state
testparm c.day_std#i.state_n

di as text _n "=== E. Same as A, restricted to PSUs with >= 3 interviews and >= 2 days ==="
areg y day_std if multiday & n_int >= 3, absorb(psu_id) vce(cluster psu_id)

* ---- summary row to csv
preserve
clear
set obs 1
gen str60 model = "A: day_std (first day -> last day), PSU FE"
gen double coef = `b_all'
gen double se = `se_all'
export delimited using "$results/d01_order_vs_coverage_summary.csv", replace
restore

di as result _n "D01 done. Coefficient on day_std = change in P(Day 1 received) from the first to the last fieldwork day within a PSU."
