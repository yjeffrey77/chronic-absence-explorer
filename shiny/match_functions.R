################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < match_functions.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file holds the matching functions. 03_match_schools.R uses them for
#the standard comparison and app.R uses them for custom comparisons, so both
#always follow the same rules.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)

## -----------------------------------------------------------------------------
## Part 1 - Settings
## -----------------------------------------------------------------------------

#how many similar schools to compare with
N_MATCHES <- 20

#radius for the "within 50 miles" option
MAX_MILES <- 50

#The columns behind each matching factor. Race uses four columns that together
#count as one factor.
FACTORS <- list(
  enrollment = "log_enrollment",
  poverty = "pct_poverty",
  english_learners = "pct_el",
  disability = "pct_disability",
  homelessness = "pct_homeless",
  race = c("pct_asian", "pct_black", "pct_hispanic", "pct_white")
)

#the standard comparison leaves race out, so racial gaps are not treated as expected
STANDARD_FACTORS <- setdiff(names(FACTORS), "race")

## -----------------------------------------------------------------------------
## Part 2 - Distance Between Schools
## -----------------------------------------------------------------------------

#Put every matching column on the same scale: standard deviations from the
#average school at the same level.
scale_factors <- function(schools) {
  columns <- unlist(FACTORS, use.names = FALSE)
  scaled <- schools %>%
    mutate(log_enrollment = log(enrollment)) %>%
    group_by(level) %>%
    mutate(across(all_of(columns), ~ (.x - mean(.x)) / sd(.x))) %>%
    ungroup()
  as.matrix(scaled[, columns])
}

#Straight-line miles between one point and many points.
miles_between <- function(lat1, lon1, lat2, lon2) {
  rad <- pi / 180
  a <- sin((lat2 - lat1) * rad / 2)^2 +
    cos(lat1 * rad) * cos(lat2 * rad) * sin((lon2 - lon1) * rad / 2)^2
  2 * 3958.8 * asin(pmin(1, sqrt(a)))
}

## -----------------------------------------------------------------------------
## Part 3 - Find Similar Schools
## -----------------------------------------------------------------------------

#Find the schools most like the school in row `i`, at the same level.
#
#`area` is "state", "region", "miles" or "county". Returns the row numbers of
#the matches, closest first, with `distance` (the typical difference across the
#chosen factors, in standard deviations) and `miles`. There can be fewer than
#`n` matches when the area is small.
find_matches <- function(schools, scaled, i, factors = STANDARD_FACTORS,
                         area = "state", n = N_MATCHES) {
  stopifnot(length(factors) > 0, all(factors %in% names(FACTORS)))

  miles <- miles_between(schools$lat[i], schools$lon[i], schools$lat, schools$lon)
  allowed <- schools$level == schools$level[i] & switch(area,
    state = TRUE,
    region = schools$region == schools$region[i],
    miles = miles <= MAX_MILES,
    county = schools$county == schools$county[i],
    stop("Unknown area: ", area)
  )
  allowed[i] <- FALSE #a school is never its own match
  rows <- which(allowed)

  #average the squared differences inside each factor, then across factors
  squared <- vapply(factors, function(f) {
    columns <- FACTORS[[f]]
    differences <- sweep(scaled[rows, columns, drop = FALSE], 2, scaled[i, columns])
    rowMeans(differences^2)
  }, numeric(length(rows)))
  distance <- sqrt(rowMeans(matrix(squared, nrow = length(rows))))

  closest <- head(order(distance), n)
  tibble(row = rows[closest], distance = distance[closest], miles = miles[rows[closest]])
}

## -----------------------------------------------------------------------------
## Part 4 - Gap From Similar Schools
## -----------------------------------------------------------------------------

#Percentage points above (+) or below (-) the median of the similar schools.
gap_from_matches <- function(rate, match_rates) rate - median(match_rates, na.rm = TRUE)

#Approximate 95% range around a gap. It covers chance swings in the school's own
#rate, which are larger in small schools, and in the median of its matches.
gap_range <- function(rate, n, match_rates) {
  match_rates <- match_rates[!is.na(match_rates)]
  p <- (rate / 100 * n + 2) / (n + 4) #keeps the range above zero for rates of 0%
  error_school <- 100 * sqrt(p * (1 - p) / n)
  error_median <- 1.2533 * sd(match_rates) / sqrt(length(match_rates))
  gap_from_matches(rate, match_rates) + c(-1.96, 1.96) * sqrt(error_school^2 + error_median^2)
}

#A school is "consistently lower" when it is at least `points` below its similar
#schools in every year. `highest_gap` is its least favorable gap across years.
is_consistently_lower <- function(highest_gap, points) {
  !is.na(highest_gap) & highest_gap <= -points
}

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
