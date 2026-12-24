################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < 01_get_data.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file downloads the public California Department of Education (CDE)
#files that the app uses and saves them to data/raw. Files that are already
#there are skipped, so it is safe to run again.

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(dplyr)

## ---------------------------
## directory paths
## ---------------------------

#see current directory (open chronic-absence-explorer.Rproj first, so that all
#paths start from the project folder)
getwd()

#create file directories
raw_dir <- file.path(".", "data", "raw")
function_dir <- file.path(".", "R")

## ---------------------------
## helper functions
## ---------------------------

source(file.path(function_dir, "functions.R"))

## -----------------------------------------------------------------------------
## Part 1 - Download Files
## -----------------------------------------------------------------------------

#the larger files are about 50 MB, so allow more than R's default 60 seconds
options(timeout = 600)

dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)

for (i in seq_len(nrow(SOURCES))) {
  destination <- file.path(raw_dir, SOURCES$file[i])
  if (file.exists(destination)) next
  message("Downloading ", SOURCES$file[i])
  #download to a temporary name, so a broken download is never kept
  partial <- paste0(destination, ".part")
  status <- download.file(SOURCES$url[i], partial, mode = "wb", quiet = TRUE,
                          headers = c("User-Agent" = "Mozilla/5.0"))
  if (status != 0) stop("Could not download ", SOURCES$url[i])
  file.rename(partial, destination)
}

## -----------------------------------------------------------------------------
## Part 2 - Check Files
## -----------------------------------------------------------------------------

#every file should be there and be bigger than an error page
sizes <- file.size(file.path(raw_dir, SOURCES$file))
stopifnot(!is.na(sizes), sizes > 500000)

SOURCES %>%
  mutate(megabytes = round(sizes / 1e6, 1)) %>%
  select(file, megabytes) %>%
  as.data.frame() %>%
  print()

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
