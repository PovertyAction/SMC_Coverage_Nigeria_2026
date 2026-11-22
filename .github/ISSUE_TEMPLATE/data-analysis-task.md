---
name: Data Analysis Task
about: Track research analysis tasks following project management standards
title: "[ANALYSIS] "
labels: ["analysis", "data"]
assignees: []
---

## Objective

Brief description of the analysis task

## Data Requirements

- [ ] **Raw data files identified**
    - [ ] Data source documented
    - [ ] Data dictionary available
    - [ ] Data access confirmed
- [ ] **Data quality verified**
    - [ ] Unique identifiers confirmed
    - [ ] Missing data patterns assessed
    - [ ] Outliers and data issues flagged

## Analysis Steps

- [ ] **Data cleaning completed**
    - [ ] Key and count checks pass (`do_files/00a_verify_data_format.do`)
    - [ ] Data quality report generated
    - [ ] Cleaning script documented
- [ ] **Analysis script written**
    - [ ] Reads the pipeline stage files and switches set in `do_files/00_master.do`
    - [ ] Follows IPA coding standards
    - [ ] Includes defensive programming checks
- [ ] **Results generated**
    - [ ] Tables exported to the Results folder (outside the repo, see README)
    - [ ] Figures saved to Results/Figures (outside the repo)
    - [ ] All outputs reproducible

## Expected Outputs

- [ ] **Tables generated**:
    - [ ] [Specify table names]
- [ ] **Figures created**:
    - [ ] [Specify figure names]
- [ ] **Results documented**
    - [ ] Analysis interpretation written
    - [ ] Results validated by PI

## Quality Checks

- [ ] **Code quality verified**
    - [ ] `just lint-stata` passes without errors
    - [ ] Code follows style guidelines
    - [ ] Functions abstracted where appropriate
- [ ] **Pipeline testing completed**
    - [ ] `just stata-run` (the full pipeline) runs successfully
    - [ ] All outputs generated correctly
    - [ ] Results are reproducible
- [ ] **Peer review completed**
    - [ ] Code reviewed by team member
    - [ ] Results validated by PI
    - [ ] Documentation complete

## Deliverables

- [ ] Analysis script(s): `do_files/[script_name].do`
- [ ] Output tables: `Results/[table_files]` (outside the repo)
- [ ] Output figures: `Results/Figures/[figure_files]` (outside the repo)
- [ ] Documentation: [Brief summary or report section]

## Notes
<!-- Additional context, methodological notes, or special considerations -->

## Dependencies
<!-- List any tasks that must be completed before this one -->

---
**Compliance Checklist:**

- [ ] Task managed through GitHub Issues (not email)
- [ ] All code under version control
- [ ] Full pipeline tested before closing
- [ ] Results are completely reproducible
