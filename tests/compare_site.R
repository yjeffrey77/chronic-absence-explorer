################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < compare_site.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file saves the R answers that the browser version has to match. Run
#it from the project folder, then run: node tests/compare_site.mjs

#Note: It covers the standard comparison for every school, plus six custom
#comparisons for 400 schools picked at random. The text on the page (such as
#"6.2 points lower") comes from the same helper functions as the Shiny app.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(jsonlite)
library(parallel)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open chronic-absence-explorer.Rproj first, so that all
#paths start from the project folder)
getwd()

#create file directories
app_dir <- file.path(".", "shiny")
out_dir <- file.path(".", "data", "compare")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

## ---------------------------
## helper functions
## ---------------------------

source(file.path(app_dir, "match_functions.R"))

#take the text helpers straight from the Shiny app, so there is only one copy
helpers <- c("pct", "points_text", "gap_text", "closeness")
for (line in as.list(parse(file.path(app_dir, "app.R")))) {
  if (is.call(line) && identical(line[[1]], as.name("<-")) && as.character(line[[2]])[1] %in% helpers) eval(line)
}

#one middle value as the app shows it, or a dash
middle <- function(x, unit) {
  x <- median(x, na.rm = TRUE)
  if (is.na(x)) return("\u2013")
  switch(unit, pct = pct(x), num = format(round(x, 1), nsmall = 1),
         usd = paste0("$", format(round(x, -2), big.mark = ",")))
}

## ---------------------------
## load & inspect data
## ---------------------------

schools <- readRDS(file.path(app_dir, "data", "schools.rds"))
scaled <- scale_factors(schools)

## -----------------------------------------------------------------------------
## Part 1 - Comparisons to Check
## -----------------------------------------------------------------------------

set.seed(1223)
some <- sort(sample(nrow(schools), 400))
no_poverty <- setdiff(STANDARD_FACTORS, "poverty")

checks <- c(
  lapply(seq_len(nrow(schools)), function(i) list(i = i, area = "state", factors = STANDARD_FACTORS)),
  lapply(some, function(i) list(i = i, area = "region", factors = STANDARD_FACTORS)),
  lapply(some, function(i) list(i = i, area = "miles", factors = STANDARD_FACTORS)),
  lapply(some, function(i) list(i = i, area = "county", factors = STANDARD_FACTORS)),
  lapply(some, function(i) list(i = i, area = "state", factors = names(FACTORS))),
  lapply(some, function(i) list(i = i, area = "state", factors = "race")),
  lapply(some, function(i) list(i = i, area = "county", factors = no_poverty))
)

## -----------------------------------------------------------------------------
## Part 2 - Save R's Answers
## -----------------------------------------------------------------------------

answer <- function(check) {
  s <- schools[check$i, ]
  found <- find_matches(schools, scaled, check$i, check$factors, check$area)
  m <- schools[found$row, ]
  out <- list(cds = s$cds, area = check$area, factors = I(check$factors),
              matches = I(m$cds), distance = I(found$distance), miles = I(found$miles))
  if (nrow(m) < 5) return(out)
  #consistently lower matches that are also lower now, at each cutoff
  learn <- lapply(c(3, 5, 7, 10), function(points) {
    m %>% filter(is_consistently_lower(highest_gap, points), rate_y3 < s$rate_y3) %>% arrange(rate_y3)
  })
  sets <- list(s, learn[[2]], m)
  c(out, list(
    learn = lapply(learn, function(d) I(d$cds)),
    gap = gap_from_matches(s$rate_y3, m$rate_y3),
    range = gap_range(s$rate_y3, s$n_y3, m$rate_y3),
    gap_words = gap_text(gap_from_matches(s$rate_y3, m$rate_y3)),
    alike = as.character(closeness(mean(found$distance))),
    poverty = c(round(min(m$pct_poverty)), round(max(m$pct_poverty))),
    trend = c(middle(m$rate_y1, "pct"), middle(m$rate_y2, "pct"), middle(m$rate_y3, "pct")),
    differences = lapply(sets, function(d) c(
      middle(d$days_absent, "num"), middle(d$pct_unexcused, "pct"), middle(d$pct_stable, "pct"),
      middle(d$suspension_rate, "pct"), middle(d$teacher_years, "num"), middle(d$spending, "usd")))
  ))
}

#Windows can only use one core here, so it takes a few minutes there
cores <- if (.Platform$OS.type == "windows") 1 else 4
answers <- mclapply(checks, answer, mc.cores = cores)
write_json(answers, file.path(out_dir, "r_answers.json"), digits = NA, auto_unbox = TRUE)

#schools on the state map at each setting, and the group of each gap
map_counts <- list(all = sum(!is.na(schools$gap_y3)),
                   lower = sapply(c(3, 5, 7, 10), function(p) sum(!is.na(schools$gap_y3) & is_consistently_lower(schools$highest_gap, p))),
                   gap_words = vapply(schools$gap_y3, gap_text, character(1)),
                   colors = as.vector(table(factor(findInterval(schools$gap_y3, c(-10, -5, 5, 10)) + 1, 1:5))))
write_json(map_counts, file.path(out_dir, "r_map.json"), auto_unbox = TRUE)
print(length(answers))

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
