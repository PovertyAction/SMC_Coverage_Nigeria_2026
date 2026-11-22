# Getting started

How to set up and run the Nigeria SMC coverage pipeline. The [README](../README.md) has the step
table and the repository layout.

## Prerequisites

- Git
- Stata 18 (the master do-file declares `version 18`)
- Python 3 with pandas, numpy, matplotlib and geopandas, only for step 12 (the LGA map) and for
  regenerating the variable keep-list
- The delivered data (outside the repo): `Clean_data_noPII/` and `Sample/`
- Optional: `just`, `uv`, `markdownlint-cli2`, and the Stata packages listed in
  `.config/stata/stata_requirements.txt` (`just stata-setup` installs them)

> [!WARNING]
> Never commit data, and never use AI assistants on data that may contain personally
> identifiable information. De-identify before connecting any assistant.

## Setup

1. Clone the repository.
2. Copy `config.do.template` to `config.do`. It is gitignored and holds your local paths:

   ```stata
   global work_root "C:/path/to/Nigeria SMC Coverage"   // outputs go here
   global data_root "$work_root/Data"                    // holds Clean_data_noPII/ and Sample/
   ```

   Use forward slashes, even on Windows.
3. Optional: copy `.env-example` to `.env` and set `STATA_CMD` if you want to use `just`.

## First run

Run the master from inside the repo:

```bash
just stata-run
```

or, in Stata, `cd` into the repo and `do do_files/00_master.do`. The master:

1. finds the repo root through the `.here` file and loads `config.do`;
2. runs `00a_verify_data_format.do`, which stops with an error if the delivered files differ
   from what the pipeline expects;
3. runs steps 1 to 11 in order (step 9 is skipped by default) and logs each step's time to
   `Log/step_timings.csv`.

Afterwards check `Log/00_master.log` for errors (lines starting `r(`) and look in
`Results/` for the CSV tables. Run step 12 separately: `py do_files/12_map_coverage_by_lga.py`.

## Running part of the pipeline

Set `start_step` and `stop_step` before the master runs. A small launcher do-file works:

```stata
cd "<repo>"
global start_step 6
global stop_step  8
do "do_files/00_master.do"
```

Steps 6 to 11 read the stage file from step 5, so run steps 0 to 5 first.

## Adding variables or steps

- To use a survey variable that is not yet loaded, add it to the code, then regenerate the list:
  `py do_files/tools/make_keep_vars.py "<path to File A .dta>"`.
- New analyses that are not part of the main pipeline go in `do_files/diagnostics/`, with a
  header (Project, Author, Copyright, Date) and a note on inputs and outputs.
- A new pipeline step needs a number, an entry in the master's step loop, and a mention in the
  README step table.

## Troubleshooting

**"Could not find .here"**: run from inside the repo (or `cd` into it first in Stata).

**"config.do not found"**: copy `config.do.template` to `config.do` and set `work_root` and
`data_root`.

**An assertion fails in step 0**: the data differ from the 19 Nov 2026 delivery. Check whether the
files were re-delivered. If they were, update the expected counts in `00a_verify_data_format.do`
deliberately rather than loosening the check.

**Step 1 reports PSUs with no preload match**: a PSU in the data is missing from the preload
workbooks. The master lists the preload files it reads (including the Niger-only reserve file).

**Stata or `just` not found**: check `STATA_CMD` in `.env`, and quote paths with spaces.

## Getting help

IPA AI Usage Guidelines: IPA Box, `IPA_IT_Resources/Policies/AI - Claude`.
Questions: support@poverty-action.org.
