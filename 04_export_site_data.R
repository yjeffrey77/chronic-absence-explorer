################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < 04_export_site_data.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file saves the data for the browser version of the explorer
#(site/index.qmd). Run it after 03_match_schools.R.

#Note: Anyone who opens the website can download these files. They hold only
#school-level results that the state already publishes, plus the matching results.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(readr)
library(jsonlite)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open chronic-absence-explorer.Rproj first, so that all
#paths start from the project folder)
getwd()

#create file directories
app_data_dir <- file.path(".", "shiny", "data")
site_data_dir <- file.path(".", "site", "data")
dir.create(site_data_dir, recursive = TRUE, showWarnings = FALSE)

## ---------------------------
## load & inspect data
## ---------------------------

schools <- readRDS(file.path(app_data_dir, "schools.rds"))
groups <- readRDS(file.path(app_data_dir, "groups.rds"))
group_state <- readRDS(file.path(app_data_dir, "group_state.rds"))
outlines <- readRDS(file.path(app_data_dir, "county_outlines.rds"))
years <- readRDS(file.path(app_data_dir, "years.rds"))

## -----------------------------------------------------------------------------
## Part 1 - Schools
## -----------------------------------------------------------------------------

#only the columns the website uses
site_schools <- schools %>%
  mutate(charter = as.integer(charter)) %>%
  select(cds, school, district, city, county, region, level, charter, lat, lon,
         enrollment, pct_poverty, pct_el, pct_disability, pct_homeless,
         pct_asian, pct_black, pct_hispanic, pct_white,
         rate_y1, rate_y2, rate_y3, n_y3, gap_y3, highest_gap,
         days_absent, pct_unexcused, pct_stable, suspension_rate, teacher_years, spending)

#every school must appear once, with the values the matching needs
stopifnot(!anyDuplicated(site_schools$cds),
          !anyNA(select(site_schools, cds:pct_white, rate_y3, n_y3)))

write_csv(site_schools, file.path(site_data_dir, "schools.csv"), na = "")

## -----------------------------------------------------------------------------
## Part 2 - Student Groups
## -----------------------------------------------------------------------------

#One row per school and one column per group. Rates the state hides stay blank.
site_groups <- groups %>%
  filter(group %in% group_state$group) %>%
  select(cds, group, rate) %>%
  pivot_wider(names_from = group, values_from = rate) %>%
  select(cds, all_of(group_state$group))

write_csv(site_groups, file.path(site_data_dir, "groups.csv"), na = "")

## -----------------------------------------------------------------------------
## Part 3 - Settings and County Lines
## -----------------------------------------------------------------------------

#the outlines are one long line with a gap between counties, so split at the gaps
piece <- cumsum(is.na(outlines$x))
keep <- !is.na(outlines$x)
county_lines <- lapply(split(which(keep), piece[keep]), function(i) cbind(outlines$y[i], outlines$x[i]))

write_json(list(years = years, groups = group_state, county_lines = unname(county_lines)),
           file.path(site_data_dir, "settings.json"), digits = NA)

print(file.size(list.files(site_data_dir, full.names = TRUE)) / 1e6)

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
