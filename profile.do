/*==============================================================================
PROJECT PROFILE - Automatic Initialization
================================================================================

Project:     Givewell Nigeria SMC Coverage 2026
Author:      Steven Glazerman
Copyright:   © 2026 Innovations for Poverty Action
Date:        Started November 19, 2026

Stata runs this file automatically when it starts in this directory. It finds
the project root, loads the local (gitignored) config.do, and sets default paths.
The coverage pipeline (do_files/00_master.do) does not depend on it: the master
finds the root and loads config.do itself.

==============================================================================*/

// Find project root using setroot (looks for .here or .git marker)
capture setroot
if _rc == 0 {
    global project_path "$root"

    // Check for user-specific config file (gitignored)
    capture confirm file "${project_path}/config.do"
    if _rc == 0 {
        do "${project_path}/config.do"
    }

    // Code path always relative to project root
    global scripts "${project_path}/do_files"
}
