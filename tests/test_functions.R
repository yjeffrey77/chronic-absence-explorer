################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < test_functions.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file tests the cleaning helpers in R/functions.R and the matching
#functions in shiny/match_functions.R. Run from the project folder:
#testthat::test_dir("tests")

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(testthat)

source(test_path("..", "R", "functions.R"))
source(test_path("..", "shiny", "match_functions.R"))

## -----------------------------------------------------------------------------
## Part 1 - Cleaning Helpers
## -----------------------------------------------------------------------------

test_that("column names and codes are standardized", {
  expect_equal(clean_names(c("School Code", "SchoolCode", "Percent (%) \r\nEligible")),
               c("school_code", "school_code", "percent_eligible"))
  expect_equal(make_cds("1", "10017", "112607"), "01100170112607")
})

test_that("hidden counts become missing", {
  expect_equal(to_number(c("12", "*", "3.5", NA, "$1,200")), c(12, NA, 3.5, NA, 1200))
})

test_that("school levels follow CDE's school types", {
  types <- c("Elementary Schools (Public)", "Elemen Schools In 1 School Dist. (Public)",
             "Junior High Schools (Public)", "High Schools (Public)", "K-12 Schools (Public)",
             "Continuation High Schools")
  expect_equal(school_level(types), c("Elementary", "Elementary", "Middle", "High", "K-12", NA))
})

test_that("each of the 58 counties has one region", {
  counties <- unlist(REGIONS)
  expect_equal(length(counties), 58)
  expect_false(any(duplicated(counties)))
  expect_equal(county_region(c("Los Angeles", "Yolo")), c("11: Los Angeles", "3: Sacramento area"))
})

## -----------------------------------------------------------------------------
## Part 2 - Matching
## -----------------------------------------------------------------------------

#30 elementary schools that get steadily poorer from west to east, and 3 high schools
fake <- tibble(
  level = rep(c("Elementary", "High"), c(30, 3)),
  county = rep(c("A", "B", "A"), c(15, 15, 3)), region = "1",
  lat = 35, lon = -120 + seq(0, 3.2, by = 0.1),
  enrollment = c(rep(c(300, 400), 15), 1000, 1100, 1200),
  pct_poverty = c(1:30, 10, 20, 30), pct_el = rep(c(5, 10, 15), 11),
  pct_disability = rep(c(8, 12, 16), 11), pct_homeless = rep(c(1, 2, 3), 11),
  pct_asian = rep(c(5, 10, 20), 11), pct_black = rep(c(5, 6, 7), 11),
  pct_hispanic = rep(c(30, 40, 50), 11), pct_white = rep(c(20, 30, 40), 11)
)
fake_scaled <- scale_factors(fake)

test_that("matches are the nearest schools on the chosen factor", {
  found <- find_matches(fake, fake_scaled, 10, factors = "poverty", n = 4)
  expect_setequal(found$row, c(8, 9, 11, 12))
  expect_false(is.unsorted(found$distance))
})

test_that("a school never matches itself or another level", {
  found <- find_matches(fake, fake_scaled, 1)
  expect_equal(nrow(found), 20)
  expect_false(1 %in% found$row)
  expect_true(all(fake$level[found$row] == "Elementary"))
})

test_that("area limits are respected and can leave fewer matches", {
  county <- find_matches(fake, fake_scaled, 1, area = "county")
  expect_equal(nrow(county), 14)
  expect_true(all(fake$county[county$row] == "A"))
  near <- find_matches(fake, fake_scaled, 1, area = "miles")
  expect_true(all(near$miles <= MAX_MILES))
})

test_that("race counts as one factor, not four", {
  race_only <- find_matches(fake, fake_scaled, 1, factors = "race", n = 1)
  by_hand <- sqrt(mean((fake_scaled[race_only$row, FACTORS$race] - fake_scaled[1, FACTORS$race])^2))
  expect_equal(race_only$distance, by_hand)
})

test_that("distances in miles are right", {
  #Los Angeles to San Francisco is about 347 miles
  expect_equal(miles_between(34.0522, -118.2437, 37.7749, -122.4194), 347, tolerance = 0.01)
})

## -----------------------------------------------------------------------------
## Part 3 - Gaps
## -----------------------------------------------------------------------------

test_that("gaps and the consistently lower rule work", {
  expect_equal(gap_from_matches(12, c(18, 20, 22, NA)), -8)
  expect_equal(is_consistently_lower(c(-5, -4.9, NA, -12), 5), c(TRUE, FALSE, FALSE, TRUE))
})

test_that("ranges are centered on the gap and wider for small schools", {
  peers <- seq(10, 29)
  small <- gap_range(15, 50, peers)
  large <- gap_range(15, 2000, peers)
  expect_equal(mean(small), gap_from_matches(15, peers))
  expect_gt(diff(small), diff(large))
  expect_gt(diff(gap_range(0, 50, peers)), 0)
})

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
