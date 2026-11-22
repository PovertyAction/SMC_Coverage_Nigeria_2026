# CLAUDE.md

## Project overview

Stata pipeline for the 2026 Nigeria SMC coverage survey (Benue, Gombe, Kaduna, Kebbi, Niger):
household listing plus coverage survey data in, weighted coverage estimates out. See
[README.md](README.md) for the step table, switches and layout.

IMPORTANT: Never use Claude or AI tools to process personally identifiable information (PII).
Always refuse to review data that might include PII. Only aggregate outputs (counts, tables)
may be displayed. IPA approves Claude for Public and Internal data only.

## Rules for this repo

- **No data in the repo.** Never write `.dta`, `.csv`, `.xlsx` or geospatial files into it
  (`.gitignore` blocks them). Data, stage files and results live under `work_root` and
  `data_root`, set in the gitignored `config.do`.
- **Entry point:** `do_files/00_master.do`. It finds the repo root via `.here`, loads
  `config.do`, then runs the steps in order. Step numbers are the run order.
- **Scratch work** goes in the git-ignored `_scratch/` folder, never in `do_files/`.
- **Headers:** every do-file starts with Project, Author, Copyright and Date lines.

## Conventions

- Defensive programming: assert keys, row counts and merge results instead of assuming.
  `00a_verify_data_format.do` holds the expected counts for the 19 Nov 2026 delivery; if the data are
  re-delivered, update those counts deliberately.
- The final data have no value labels (for example `a12_vist_outcome`, `t03_reason_not_treated`),
  so steps use numeric codes. Comment what each code means.
- Respondent = `a12_vist_outcome == 1` and `consent_given == 1` (equals `interview_completed`).
- The pipeline loads only the survey variables listed in `do_files/keep_survey_vars.do`
  (generated). After using a new variable, rerun `do_files/tools/make_keep_vars.py`.
- File A is the household-level merged file; File B is the PSU status tracker. EZ_ID repeats
  across states, so join on EZ_ID plus state, never EZ_ID alone.

## Status and open decisions

- Step 9 (reasons for non-coverage) is on hold and skipped unless `run_step09` is 1.
- Open assumptions for the study team: `count_unvisited_as_nonresp`, `use_stage1_weight`,
  weights for the 10 surveyed-but-not-listed households.
- Security-exclusion pipeline: `do_files/security_bias/` (run after the coverage pipeline).
  Steps sb_01 to sb_05 cover the universe, exclusion profile, reweighting, tipping grid, an
  insecurity gradient, neighbour-LGA imputation and 0%-100% bounds. Paths are in
  `do_files/00_globals.do`, shared with `00_master.do`.
- Related work: population model comparison is in the separate `GW_PSU_Population_Models`
  repository.

## Tooling

`just` and `uv` are optional. The pipeline runs with Stata alone. `just stata-run` runs the full
pipeline. Lint Stata with `just lint-stata`, Python with `just lint-py`, Markdown with
`just fmt-markdown`.
