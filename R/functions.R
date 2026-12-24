################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < functions.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file holds the settings, file list, and cleaning helpers shared by
#the numbered scripts. Each script loads it with
#source(file.path(function_dir, "functions.R")).

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)
library(tidyr)
library(readr)
library(readxl)
library(stringr)

## -----------------------------------------------------------------------------
## Part 1 - Settings
## -----------------------------------------------------------------------------

#school years shown in the app, oldest first
YEARS <- c("2023-24", "2024-25", "2025-26")

#schools with fewer students than this are left out
MIN_ENROLLMENT <- 100

#schools with fewer students counted for absence than this are left out
MIN_ELIGIBLE <- 30

## -----------------------------------------------------------------------------
## Part 2 - Source Files
## -----------------------------------------------------------------------------

#When CDE posts a new year, change the file names here and YEARS above.
www3 <- "https://www3.cde.ca.gov/demo-downloads/"
SOURCES <- tribble(
  ~name,        ~file,                          ~url,
  "absent_y1",  "chronicabsenteeism24.txt",     paste0(www3, "attendance/chronicabsenteeism24.txt"),
  "absent_y2",  "chronicabsenteeism25-v2.txt",  paste0(www3, "attendance/chronicabsenteeism25-v2.txt"),
  "absent_y3",  "chronicabsenteeism26-v2.txt",  paste0(www3, "attendance/chronicabsenteeism26-v2.txt"),
  "reasons",    "absenteeismreason26.txt",      paste0(www3, "attendance/absenteeismreason26.txt"),
  "enrollment", "cdenroll2526.txt",             paste0(www3, "census/cdenroll2526.txt"),
  "stability",  "sr2526.txt",                   paste0(www3, "stability/sr2526.txt"),
  "suspension", "suspension26.txt",             paste0(www3, "discipline/suspension26.txt"),
  "staff",      "stex2526.txt",                 paste0(www3, "staff/stex2526.txt"),
  "poverty",    "frpm2526.xlsx",                "https://www.cde.ca.gov/ds/ad/documents/frpm2526.xlsx",
  "spending",   "essappe2425data.xlsx",         "https://www.cde.ca.gov/fg/ac/es/documents/essappe2425data.xlsx",
  "directory",  "pubschls.txt",                 "https://sd.cde.ca.gov/schooldirectory/report?rid=dl1&tp=txt"
)

## -----------------------------------------------------------------------------
## Part 3 - Reading Helpers
## -----------------------------------------------------------------------------

#Turn column names into lower case with underscores, so the same code works on
#"School Code" and "SchoolCode".
clean_names <- function(x) {
  x %>%
    str_replace_all("([a-z])([A-Z])", "\\1_\\2") %>%
    str_to_lower() %>%
    str_replace_all("[^a-z0-9]+", "_") %>%
    str_replace_all("^_|_$", "")
}

#Read one tab-delimited CDE file with every column as text. CDE saves these
#files in Latin-1, except the school directory.
read_cde <- function(path, encoding = "latin1") {
  d <- read_tsv(path, col_types = cols(.default = col_character()), quote = "",
                locale = locale(encoding = encoding), progress = FALSE)
  names(d) <- clean_names(names(d))
  d
}

#The 14-digit county-district-school code that joins every file.
make_cds <- function(county, district, school) {
  paste0(str_pad(county, 2, pad = "0"), str_pad(district, 5, pad = "0"),
         str_pad(school, 7, pad = "0"))
}

#Keep the rows for single schools and add the school code.
school_rows <- function(d) {
  d %>%
    filter(aggregate_level == "S") %>%
    mutate(cds = make_cds(county_code, district_code, school_code))
}

#Text to number. CDE hides small counts with "*", which becomes missing.
to_number <- function(x) suppressWarnings(as.numeric(str_remove_all(x, "[$,%]")))

## -----------------------------------------------------------------------------
## Part 4 - Recoding Helpers
## -----------------------------------------------------------------------------

#Four school levels, from CDE's school type.
school_level <- function(type) {
  case_when(
    str_detect(type, "^Elem") ~ "Elementary",
    str_detect(type, "^(Intermediate|Junior)") ~ "Middle",
    str_detect(type, "^High") ~ "High",
    str_detect(type, "^K-12") ~ "K-12"
  )
}

#The state's 11 county regions, listed at
#https://www.cde.ca.gov/Ls/ex/sosexplearncontacts.asp
REGIONS <- list(
  "1: North Coast" = c("Del Norte", "Humboldt", "Lake", "Mendocino", "Sonoma"),
  "2: Northeast" = c("Butte", "Glenn", "Lassen", "Modoc", "Plumas", "Shasta",
                     "Siskiyou", "Tehama", "Trinity"),
  "3: Sacramento area" = c("Alpine", "Colusa", "El Dorado", "Nevada", "Placer",
                           "Sacramento", "Sierra", "Sutter", "Yolo", "Yuba"),
  "4: Bay Area" = c("Alameda", "Contra Costa", "Marin", "Napa", "San Francisco",
                    "San Mateo", "Solano"),
  "5: South Bay and Monterey" = c("Monterey", "San Benito", "Santa Clara", "Santa Cruz"),
  "6: Delta and Sierra" = c("Amador", "Calaveras", "San Joaquin", "Stanislaus", "Tuolumne"),
  "7: Central Valley" = c("Fresno", "Kings", "Madera", "Mariposa", "Merced", "Tulare"),
  "8: Kern and Central Coast" = c("Kern", "San Luis Obispo", "Santa Barbara", "Ventura"),
  "9: Orange, San Diego, Imperial" = c("Imperial", "Orange", "San Diego"),
  "10: Inland" = c("Inyo", "Mono", "Riverside", "San Bernardino"),
  "11: Los Angeles" = "Los Angeles"
)

county_region <- function(county) {
  lookup <- setNames(rep(names(REGIONS), lengths(REGIONS)), unlist(REGIONS))
  unname(lookup[county])
}

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
