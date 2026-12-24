# Chronic Absence Explorer

**Which schools like ours have consistently lower chronic absence, and what is different about them?** An interactive website that compares 8,342 California public schools with the schools most like them, using public state data. The data work is in R, and the page is built with Quarto and Observable JavaScript, so it runs entirely in the browser.

![The school page, showing one school, its similar schools, and the ones with consistently lower absence](screenshot.png)

## What it does

- **My school:** pick a school to see its chronic absence rate, how it compares with its 20 most similar schools, and which of those are worth learning from. Users can change where to look (state, region, 50 miles, county), what to match on, and how big a gap counts (3, 5, 7 or 10 points).
- **State map:** every school, colored by how its absence compares with similar schools. Click a dot to open that school.
- **Method:** how it works and what it can't tell you, in plain language.

## What the data show

- 988 schools, about 1 in 8, were at least 5 percentage points below their similar schools in all three years (2023-24 to 2025-26). At 3 points it is 1,600 schools, at 7 it is 585, and at 10 it is 250.
- 81% of schools have at least one of those schools (at 5 points) among their 20 matches.
- Size and student needs explain only about 26% to 36% of the differences in absence, depending on school level.
- The gaps are fairly steady. A school's gap in 2023-24 correlates 0.66 to 0.81 with its gap in 2025-26, depending on school level.

## Methods at a glance

| | |
|---|---|
| **Data** | 11 public files from the [California Department of Education](https://www.cde.ca.gov/ds/ad/downloadabledata.asp), joined on the 14-digit school code |
| **Schools** | Traditional programs with 100 or more students; fully or mainly virtual schools are left out |
| **Matching** | 20 nearest neighbors within school level, on standardized enrollment, poverty, English learners, disability and homelessness, weighted equally |
| **Race and ethnicity** | Off by default, so racial gaps are not treated as expected; users can turn it on |
| **Gap** | A school's rate minus the median of its matches, with an approximate 95% range |
| **Consistently lower** | Below the median of its own matches by the chosen number of points in all three years, always using the standard comparison |
| **Testing** | `testthat` tests for the cleaning rules, matching and gaps. The browser version was also checked against R for every school (10,742 comparisons), and every answer matched |

## Project structure

```
01_get_data.R            downloads the state files to data/raw (about 300 MB)
02_clean.R               cleans and joins them into one row per school
03_match_schools.R       matches every school and saves the results
04_export_site_data.R    saves the school-level files the website reads
R/
  functions.R            settings, file list, cleaning helpers
site/                    the website
  index.qmd              the page, written in Observable JavaScript
  match_functions.js     matching functions, the same rules as in R
  page_parts.js          school search, sortable table, street maps
  styles.css             colors and spacing
  data/                  school-level data (about 3 MB)
  libs/                  Plot, Leaflet, MapLibre and other libraries, with their licenses
docs/                    the finished website, made by Quarto from site/
shiny/                   the first version, in R Shiny
  app.R                  the Shiny app
  match_functions.R      matching functions, shared by 03_match_schools.R and the app
  data/                  matched schools, read by the app and by 04_export_site_data.R (about 1 MB)
  street_map/            MapLibre files that draw the street map, with their licenses
tests/
  test_functions.R       unit tests
  compare_site.R         saves R's answers for the browser version to match
  compare_site.mjs       checks the browser version against them
run_all.sh               runs everything in order
```

## Run it

The data and the finished website are included. To open the website on your computer, install [Quarto](https://quarto.org/docs/get-started/) and run this in a terminal from the project folder:

```
quarto preview site
```

Opening `docs/index.html` by double-clicking won't work, because browsers block pages opened that way from loading data files.

To rebuild everything from the state's files, run the four numbered scripts in order and then `quarto render site`, or use `./run_all.sh`. This needs R 4.1 or later with `dplyr`, `tidyr`, `readr`, `readxl`, `stringr`, `maps`, `jsonlite` and `testthat`. The Shiny version also needs `shiny`, `bslib`, `ggplot2`, `leaflet` and `DT`; start it with `shiny::runApp("shiny")`.

## Limits

- A lower rate than similar schools doesn't prove the school caused it.
- Matching only uses what the state publishes. It misses things like transportation, health and housing costs.
- The 95% range treats students' absences as independent. Absences tend to cluster, so the real uncertainty is probably somewhat wider.

## Related work

[CA_AbsenteeismAnalysis](https://github.com/EvanPictonK12/CA_AbsenteeismAnalysis) models which California schools have unusual absence rates. [SchoolFactors](https://schoolfactors.org/) compares test scores among similar schools.

Maps: [OpenFreeMap](https://openfreemap.org/), © OpenMapTiles, data from [OpenStreetMap](https://www.openstreetmap.org/copyright), drawn with [MapLibre](https://maplibre.org/).

---

Jeffrey Yo, Ph.D. · [LinkedIn](https://www.linkedin.com/in/jeffrey-yo77) · [GitHub](https://github.com/yjeffrey77)
