################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < 02_clean.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file cleans the CDE files and joins them into one row per school
#(data/schools_clean.rds), plus one row per school and student group for the
#latest year (data/groups_clean.rds).

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(readr)
library(readxl)
library(stringr)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open chronic-absence-explorer.Rproj first, so that all
#paths start from the project folder)
getwd()

#create file directories
data_file_dir <- file.path(".", "data")
raw_dir <- file.path(".", "data", "raw")
function_dir <- file.path(".", "R")

## ---------------------------
## helper functions
## ---------------------------

source(file.path(function_dir, "functions.R"))

#path to one source file, by its short name in SOURCES
raw_file <- function(name) file.path(raw_dir, SOURCES$file[SOURCES$name == name])

## -----------------------------------------------------------------------------
## Part 1 - Chronic Absence, Three Years
## -----------------------------------------------------------------------------

read_absence <- function(name) {
  read_cde(raw_file(name)) %>%
    transmute(aggregate_level, county_code, district_code, school_code,
              charter = str_trim(charter_school), dass = str_trim(dass),
              group = reporting_category,
              n = to_number(chronic_absenteeism_eligible_cumulative_enrollment),
              rate = to_number(chronic_absenteeism_rate))
}

absence <- lapply(c("absent_y1", "absent_y2", "absent_y3"), read_absence)

#rate_y1 is the oldest year and rate_y3 the latest
absence_total <- lapply(seq_along(absence), function(i) {
  absence[[i]] %>%
    school_rows() %>%
    filter(group == "TA") %>%
    select(cds, rate, n) %>%
    rename_with(~ paste0(.x, "_y", i), c(rate, n))
})
absence_total <- absence_total[[3]] %>%
  left_join(absence_total[[1]], by = "cds") %>%
  left_join(absence_total[[2]], by = "cds")

#check that there is one row per school
stopifnot(!anyDuplicated(absence_total$cds))

## -----------------------------------------------------------------------------
## Part 2 - Student Groups, Latest Year
## -----------------------------------------------------------------------------

group_labels <- c(
  GRTKKN = "TK and kindergarten", GR13 = "Grades 1-3", GR46 = "Grades 4-6",
  GR78 = "Grades 7-8", GR912 = "Grades 9-12",
  SS = "Low-income", SE = "English learners", SD = "Students with disabilities",
  SH = "Homeless", SF = "Foster youth",
  RB = "Black", RI = "American Indian", RA = "Asian", RF = "Filipino",
  RH = "Hispanic", RP = "Pacific Islander", RT = "Two or more races", RW = "White"
)

groups <- absence[[3]] %>%
  school_rows() %>%
  filter(group %in% names(group_labels), !is.na(rate)) %>%
  select(cds, group, n, rate)

group_state <- absence[[3]] %>%
  filter(aggregate_level == "T", charter == "All", dass == "All",
         group %in% names(group_labels)) %>%
  transmute(group, label = unname(group_labels[group]), state_rate = rate) %>%
  arrange(match(group, names(group_labels)))
stopifnot(nrow(group_state) == length(group_labels))

## -----------------------------------------------------------------------------
## Part 3 - Matching Factors
## -----------------------------------------------------------------------------

#In the enrollment file a group with no students has no row, so a missing row
#means zero.
enrollment <- read_cde(raw_file("enrollment")) %>%
  school_rows() %>%
  filter(reporting_category %in% c("TA", "SG_EL", "SG_DS", "SG_HM",
                                   "RE_A", "RE_B", "RE_H", "RE_W")) %>%
  transmute(cds, reporting_category, count = to_number(total_enr)) %>%
  pivot_wider(names_from = reporting_category, values_from = count, values_fill = 0) %>%
  transmute(cds, enrollment = TA,
            pct_el = 100 * SG_EL / TA, pct_disability = 100 * SG_DS / TA,
            pct_homeless = 100 * SG_HM / TA, pct_asian = 100 * RE_A / TA,
            pct_black = 100 * RE_B / TA, pct_hispanic = 100 * RE_H / TA,
            pct_white = 100 * RE_W / TA)

poverty <- read_excel(raw_file("poverty"), sheet = 2, skip = 1, col_types = "text")
names(poverty) <- clean_names(names(poverty))
poverty <- poverty %>%
  transmute(cds = make_cds(county_code, district_code, school_code),
            school_type, program = educational_option_type,
            pct_poverty = 100 * as.numeric(percent_eligible_frpm_k_12))

## -----------------------------------------------------------------------------
## Part 4 - Context Measures
## -----------------------------------------------------------------------------

reasons <- read_cde(raw_file("reasons")) %>%
  school_rows() %>%
  filter(reporting_category == "TA") %>%
  transmute(cds, days_absent = to_number(average_days_absent),
            pct_excused = to_number(excused_absences_percent),
            pct_unexcused = to_number(unexcused_absences_percent),
            pct_suspension = to_number(out_of_school_suspension_absences_percent),
            pct_ind_study = to_number(incomplete_independent_study_absences_percent))

stability <- read_cde(raw_file("stability")) %>%
  school_rows() %>%
  filter(reporting_category == "TA") %>%
  transmute(cds, pct_stable = to_number(stability_rate_percent))

suspension <- read_cde(raw_file("suspension")) %>%
  school_rows() %>%
  filter(reporting_category == "TA") %>%
  transmute(cds, suspension_rate = to_number(suspension_rate_total))

staff <- read_cde(raw_file("staff")) %>%
  school_rows() %>%
  filter(staff_type == "TCH", staff_gender == "ALL") %>%
  transmute(cds, teacher_years = to_number(average_total_years_experience))

#the spending sheet has seven title rows, and "DNR" means did not report
spending <- read_excel(raw_file("spending"), sheet = "ESSA School Data", skip = 6,
                       col_types = "text")
names(spending) <- clean_names(names(spending))
spending_columns <- names(spending)[str_detect(names(spending), "expenditures_(federal|state_local)$")]
stopifnot(length(spending_columns) == 4)
spending <- spending %>%
  mutate(across(all_of(spending_columns), to_number)) %>%
  transmute(cds = str_pad(school_cds_code, 14, pad = "0"),
            spending = .data[[spending_columns[1]]] + .data[[spending_columns[2]]] +
              .data[[spending_columns[3]]] + .data[[spending_columns[4]]]) %>%
  #a few schools report impossible amounts (up to $99 million per student)
  mutate(spending = ifelse(between(spending, 3000, 100000), spending, NA)) %>%
  distinct(cds, .keep_all = TRUE)

## -----------------------------------------------------------------------------
## Part 5 - School Directory
## -----------------------------------------------------------------------------

directory <- read_cde(raw_file("directory"), encoding = "UTF-8") %>%
  transmute(cds = cdscode, school, district, city, county,
            charter = charter == "Y", virtual,
            lat = to_number(latitude), lon = to_number(longitude))

## -----------------------------------------------------------------------------
## Part 6 - Join and Choose Schools
## -----------------------------------------------------------------------------

joined <- absence_total %>%
  left_join(directory, by = "cds") %>%
  left_join(poverty, by = "cds") %>%
  left_join(enrollment, by = "cds") %>%
  left_join(reasons, by = "cds") %>%
  left_join(stability, by = "cds") %>%
  left_join(suspension, by = "cds") %>%
  left_join(staff, by = "cds") %>%
  left_join(spending, by = "cds") %>%
  mutate(level = school_level(school_type), region = county_region(county))
stopifnot(nrow(joined) == nrow(absence_total))

#keep schools with a traditional program that are not fully or mainly virtual
#(F and V), are large enough, and have every matching factor and a location
schools <- joined %>%
  filter(program == "Traditional", !is.na(level), !virtual %in% c("F", "V"),
         enrollment >= MIN_ENROLLMENT, n_y3 >= MIN_ELIGIBLE, !is.na(rate_y3),
         !is.na(pct_poverty), !is.na(lat), !is.na(lon)) %>%
  select(-program, -virtual, -school_type) %>%
  arrange(school, district)

groups <- groups %>% filter(cds %in% schools$cds)

#check sample size and missing values
message(nrow(schools), " of ", nrow(joined), " schools kept")
print(table(schools$level))
print(round(colMeans(is.na(schools)), 3))
stopifnot(!anyDuplicated(schools$cds), !is.na(schools$region))

## -----------------------------------------------------------------------------
## Part 7 - Save Clean Files
## -----------------------------------------------------------------------------

saveRDS(schools, file.path(data_file_dir, "schools_clean.rds"))
saveRDS(groups, file.path(data_file_dir, "groups_clean.rds"))
saveRDS(group_state, file.path(data_file_dir, "group_state.rds"))

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
