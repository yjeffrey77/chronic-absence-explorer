#!/usr/bin/env bash
#Run the full pipeline from the project folder, then start the app.
set -euo pipefail
Rscript 01_get_data.R
Rscript 02_clean.R
Rscript 03_match_schools.R
Rscript -e 'testthat::test_dir("tests")'
Rscript -e 'shiny::runApp("app", launch.browser = TRUE)'
