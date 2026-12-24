#!/usr/bin/env bash
#Run the full pipeline from the project folder, then build the website.
set -euo pipefail
Rscript 01_get_data.R
Rscript 02_clean.R
Rscript 03_match_schools.R
Rscript 04_export_site_data.R
Rscript -e 'testthat::test_dir("tests")'
quarto render site
