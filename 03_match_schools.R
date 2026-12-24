################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < 03_match_schools.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file runs the standard comparison. It matches every school to its 20
#most similar schools statewide, measures the gap in chronic absence for each
#year, and saves the files that the app reads to shiny/data.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(maps)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open chronic-absence-explorer.Rproj first, so that all
#paths start from the project folder)
getwd()

#create file directories
data_file_dir <- file.path(".", "data")
app_dir <- file.path(".", "shiny")
app_data_dir <- file.path(".", "shiny", "data")
function_dir <- file.path(".", "R")

## ---------------------------
## helper functions
## ---------------------------

source(file.path(function_dir, "functions.R"))
source(file.path(app_dir, "match_functions.R"))

## ---------------------------
## load & inspect data
## ---------------------------

schools <- readRDS(file.path(data_file_dir, "schools_clean.rds"))
groups <- readRDS(file.path(data_file_dir, "groups_clean.rds"))
group_state <- readRDS(file.path(data_file_dir, "group_state.rds"))

## -----------------------------------------------------------------------------
## Part 1 - Match Every School
## -----------------------------------------------------------------------------

scaled <- scale_factors(schools)
rates <- as.matrix(schools[, c("rate_y1", "rate_y2", "rate_y3")])

matched <- lapply(seq_len(nrow(schools)), function(i) find_matches(schools, scaled, i))

#one row of gaps per school, one column per year
gaps <- t(vapply(seq_along(matched), function(i) {
  vapply(1:3, function(y) gap_from_matches(rates[i, y], rates[matched[[i]]$row, y]), numeric(1))
}, numeric(3)))

schools <- schools %>%
  mutate(gap_y1 = gaps[, 1], gap_y2 = gaps[, 2], gap_y3 = gaps[, 3],
         #missing unless the school has all three years
         highest_gap = pmax(gap_y1, gap_y2, gap_y3))

## -----------------------------------------------------------------------------
## Part 2 - Check the Matches
## -----------------------------------------------------------------------------

#how many schools qualify at each cutoff
for (points in c(3, 5, 7, 10)) {
  message(points, " points: ", sum(is_consistently_lower(schools$highest_gap, points)), " schools")
}

#share of schools with at least one consistently lower match (5 points)
lower <- is_consistently_lower(schools$highest_gap, 5)
has_lower_match <- vapply(matched, function(m) any(lower[m$row]), logical(1))
message("Have a consistently lower match: ", round(100 * mean(has_lower_match)), "%")
message("With all three years: ", sum(!is.na(schools$highest_gap)))

#typical closeness, and how steady the gaps are from the first to the last year
distances <- vapply(matched, function(m) mean(m$distance), numeric(1))
print(round(quantile(distances, c(.05, .25, .5, .75, .95)), 2))
schools %>%
  group_by(level) %>%
  summarise(schools = n(), steadiness = cor(gap_y1, gap_y3, use = "complete.obs")) %>%
  as.data.frame() %>%
  print()

## -----------------------------------------------------------------------------
## Part 3 - County Outlines for the Map
## -----------------------------------------------------------------------------

outlines <- map("county", "california", plot = FALSE, fill = TRUE)
outlines <- list(x = round(outlines$x, 3), y = round(outlines$y, 3))

## -----------------------------------------------------------------------------
## Part 4 - Save App Files
## -----------------------------------------------------------------------------

schools <- schools %>% mutate(across(starts_with("pct_") | starts_with("gap_"), ~ round(.x, 2)))

dir.create(app_data_dir, recursive = TRUE, showWarnings = FALSE)
saveRDS(schools, file.path(app_data_dir, "schools.rds"))
saveRDS(groups, file.path(app_data_dir, "groups.rds"))
saveRDS(group_state, file.path(app_data_dir, "group_state.rds"))
saveRDS(outlines, file.path(app_data_dir, "county_outlines.rds"))
saveRDS(YEARS, file.path(app_data_dir, "years.rds"))

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
