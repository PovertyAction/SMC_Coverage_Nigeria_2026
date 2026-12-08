# Nigeria SMC coverage survey 2026: analysis code

Stata pipeline that turns the household listing and coverage survey data from the 2026
seasonal malaria chemoprevention (SMC) coverage survey in Benue, Gombe, Kaduna, Kebbi and
Niger states into weighted coverage estimates, with checks at each step.

> [!WARNING]
> NEVER COMMIT DATA FILES TO GITHUB. This repository holds code only: data, intermediate
> files and results live outside it (see [Where files live](#where-files-live)).
>
> NEVER USE AI ASSISTANTS WITH PERSONALLY IDENTIFIABLE DATA. Follow the IPA AI Usage
> Guidelines (IPA Box: `IPA_IT_Resources/Policies/AI - Claude`). Questions:
> support@poverty-action.org.

## What the pipeline does

The survey used a two-stage design: PSUs (enumeration zones) selected from a frame, then up
to 11 households drawn per PSU from a fresh listing. (Late in the field period we dropped this and went to a census of households in remaining PSUs).

A respondent is a household with a completed interview (`a12_vist_outcome == 1` and consent given). Estimates are weighted by
the design weight (inverse of the within-PSU selection probability) times a nonresponse
adjustment within state by urban/rural cells, with PSUs as clusters and states as strata.

| Step | Do-file | What it does |
|---|---|---|
| 0 | `00a_verify_data_format.do` | Checks the delivered files against what the pipeline expects (keys, required variables, headline counts). Stops if anything differs. |
| 1 | `01_prep_merged_data.do` | Loads the household-level merged file (File A), attaches PSU frame attributes from the preload workbooks and sample files, defines respondents. |
| 2 | `02_calc_design_weights.do` | Within-PSU selection probability, `min(1, 11/N_j)`, and design weight. |
| 3 | `03_calc_nonresponse_weights.do` | Household disposition, nonresponse adjustment, combined weight, response-rate table. |
| 4 | `04_construct_indicators.do` | SMC coverage indicators (Day 1, cycles, full course, card, supervision). |
| 5 | `05_construct_covariates.do` | Covariates and household wealth index. |
| 6 | `06_coverage_indicators.do` | Weighted coverage estimates with cluster-corrected 95% CIs. |
| 7 | `07_coverage_by_covariates.do` | Coverage by wealth quintile and other covariates; regression models. |
| 8 | `08_robustness_indicators.do` | Robustness checks on the main indicators. |
| 9 | `09_reasons_for_noncoverage.do` | Reasons for non-coverage. **On hold** (skipped by default). |
| 10 | `10_coverage_by_lga.do` | Coverage by LGA for the map. |
| 11 | `11_recall_period_summary.do` | Days between interview and the end of each SMC cycle. |
| 12 | `12_map_coverage_by_lga.py` | Python: LGA coverage map. Run after the Stata master. |

`do_files/diagnostics/` holds one-off checks that are not part of the pipeline (for example
`d01_interview_order_vs_coverage.do`, which tests whether coverage changes with interview order
within PSUs that took more than one day).

## Running it

1. Copy `config.do.template` to `config.do` (gitignored) and set the two paths:
   `work_root` (project folder for all data and outputs) and `data_root` (the folder holding
   `Clean_data_noPII/` and `Sample/`).
2. Run the full pipeline from inside the repo, in any of these ways:

   ```bash
   just stata-run                        # full run (needs the .env Stata settings)
   ```

   or in Stata: `cd` into the repo, then `do do_files/00_master.do`. The master finds the repo
   root through the `.here` file and loads `config.do`.
3. A full run takes about two to three minutes (steps 6 and 10 are the slowest). Timings are
   appended to `Log/step_timings.csv`.

### Running only some steps

Set the switches before calling the master, for example from a small launcher do-file:

```stata
cd "<repo>"
global start_step 6      // first step to run (default 0)
global stop_step  8      // last step to run (default 99)
do "do_files/00_master.do"
```

A partial run needs the stage file from the step before it, left by an earlier full run
(steps 6 to 11 all read `NG_05_covariates`). Partial runs write their own log,
`00_master_steps<start>_to_<stop>.log`. Set `global run_step09 1` to include step 9.

### Other switches (set in `00_master.do`)

| Switch | Default | Meaning |
|---|---|---|
| `hh_per_psu` | 11 | Households drawn per PSU. |
| `use_stage1_weight` | 0 | 1 multiplies in the PSU stage-1 weight (1/inclusion probability). Default matches Phase 1. |
| `count_unvisited_as_nonresp` (step 3) | 1 | Treat selected households never visited as nonrespondents. |

These are open assumptions for the study team; see the comments at the top of steps 2 and 3.

## Where files live

Nothing is stored in this repo. All paths come from `config.do`.

| Folder (under `work_root`) | Contents |
|---|---|
| `Data/` (`data_root`) | Delivered data: `Clean_data_noPII/`, `Sample/`. |
| `Pipeline_outputs/` | Intermediate stage files `NG_01` to `NG_05`. |
| `Results/` | Estimates and tables used to build report tables (CSV), `Stata_versions/`, `Figures/`. |
| `Log/` | `00_master.log` and `step_timings.csv`. |

### Adding survey variables

The pipeline loads only the survey variables it uses, listed in `do_files/keep_survey_vars.do`
(generated). When you use a new variable in a do-file, regenerate the list:

```bash
py do_files/tools/make_keep_vars.py "<path to File A .dta>"
```

## Repository layout

```text
├── README.md
├── .here                       Project root marker
├── config.do.template          Copy to config.do (gitignored) and edit paths
├── do_files/
│   ├── 00_globals.do           Paths shared by all pipelines (config, data, outputs)
│   ├── 00_master.do            Runs the coverage pipeline, in order
│   ├── 00a_verify_data_format.do
│   ├── 01_ ... 11_*.do         Pipeline steps
│   ├── 12_map_coverage_by_lga.py
│   ├── keep_survey_vars.do     Generated list of survey variables to load
│   ├── tools/make_keep_vars.py Regenerates the list
│   ├── security_bias/          Security-exclusion pipeline (sb_00_master.do, sb_01 to sb_05)
│   └── diagnostics/            One-off checks (not part of the pipeline)
├── docs/                       Project documentation
├── Justfile                    Convenience commands
└── setup.do                    One-time package setup
```

## Security-exclusion pipeline

Some PSUs could not be worked for security reasons and were replaced by reserve PSUs, so the
coverage estimates describe the accessible population. `do_files/security_bias/` asks how much
that could matter. Run the coverage pipeline first (it needs `NG_05_covariates`), then:

```bash
stata "<repo>\do_files\security_bias\sb_00_master.do"
```

| Step | Do-file | What it does |
|---|---|---|
| sb_01 | `sb_01_build_universe.do` | Classifies every PSU in File B (security, out of scope, other replaced, completed, no data). Security = replacement reason 1 or 2, plus reason 3 or 4 PSUs whose field note describes insecurity. Out-of-scope PSUs (no structures or eligible households, institutions) are dropped. |
| sb_02 | `sb_02_exclusion_profile.do` | Exclusion rates by state and urban/rural among the original draw, frame profile of excluded PSUs, and a linear probability model of exclusion. |
| sb_03 | `sb_03_adjust_coverage.do` | Coverage under reweighting to the original-draw composition, under slot nonresponse adjustment, over a grid of assumed coverage gaps (tipping point), and in the security PSUs that were partly worked. |
| sb_04 | `sb_04_gradient_neighbours.do` | Predicts coverage in the unworked security PSUs from an insecurity gradient (reported insecurity, LGA exclusion rate) and from neighbouring LGAs, and recomputes the estimates. |
| sb_05 | `sb_05_bounds_summary.do` | Worst-case bounds (0% to 100% coverage in the excluded PSUs) and `SB_summary.csv`, which lines up every approach. |

Results are `SB_*.csv` in `Results/`. The outcome is unobserved in almost every excluded PSU, so
every approach rests on an explicit assumption; none is assumption-free. Paths for this pipeline
come from `do_files/00_globals.do`, shared with `00_master.do`.

## Related work

- Population model comparison (WorldPop, WOPR, IHME, atlas.ai against the listing) lives in a
  separate repository, `GW_PSU_Population_Models`.

## Development tools

Optional: `just` (task runner), `uv` and `markdownlint-cli2` for formatting. See the
[Getting Started guide](docs/getting-started.md).

## License

See [LICENSE](LICENSE).
