################################################################################
##
## [ PROJ ] < Chronic Absence Explorer >
## [ FILE ] < app.R >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file is the Shiny app. Pick a California public school to see its
#chronic absence rate, the 20 schools most like it, and which of those have
#consistently lower absence.

#Note: The data files in shiny/data are made by 01_get_data.R, 02_clean.R, and
#03_match_schools.R. Open chronic-absence-explorer.Rproj, then run
#shiny::runApp("shiny").

################################################################################

## ---------------------------
## libraries
## ---------------------------

library(shiny)
library(bslib)
library(dplyr)
library(ggplot2)
library(leaflet)
library(DT)

## ---------------------------
## directory paths
## ---------------------------

#runApp() and the Run App button start in the shiny folder. Running this script
#line by line starts in the project folder. This finds the shiny folder either way.
app_dir <- if (file.exists("match_functions.R")) file.path(".") else file.path(".", "shiny")
data_dir <- file.path(app_dir, "data")

## ---------------------------
## helper functions
## ---------------------------

source(file.path(app_dir, "match_functions.R"), local = TRUE)

#lets the page load the street map files
addResourcePath("street_map", file.path(app_dir, "street_map"))

pct <- function(x) ifelse(is.na(x), "\u2013", paste0(format(round(x, 1), nsmall = 1, trim = TRUE), "%"))
points_text <- function(x) paste(format(round(abs(x), 1), nsmall = 1), "points")

#"6.2 points lower", "0.4 points higher", or "the same"
gap_text <- function(gap) {
  if (is.na(gap)) return("not available")
  if (abs(gap) < 0.05) return("the same")
  paste(points_text(gap), if (gap < 0) "lower" else "higher")
}

#Words for how alike the matches are, from the typical difference in standard
#deviations
closeness <- function(distance) {
  cut(distance, c(-Inf, 0.25, 0.5, Inf), labels = c("Very close", "Close", "Loose"), right = FALSE)
}

tile <- function(label, value, note) {
  div(class = "tile", div(class = "tile-label", label), div(class = "tile-value", value),
      div(class = "tile-note", note))
}

## ---------------------------
## load & inspect data
## ---------------------------

schools <- readRDS(file.path(data_dir, "schools.rds"))
groups <- readRDS(file.path(data_dir, "groups.rds"))
group_state <- readRDS(file.path(data_dir, "group_state.rds"))
outlines <- readRDS(file.path(data_dir, "county_outlines.rds"))
years <- readRDS(file.path(data_dir, "years.rds"))

scaled <- scale_factors(schools)
latest <- years[3]

## -----------------------------------------------------------------------------
## Part 1 - Settings
## -----------------------------------------------------------------------------

#school shown when the app opens (Glen View Elementary, close to its matches)
FIRST_SCHOOL <- "43694846047310"

cutoffs <- c("3 points" = 3, "5 points" = 5, "7 points" = 7, "10 points" = 10)
standard_cutoff <- 5

areas <- c("Whole state" = "state", "Same region" = "region",
           "Within 50 miles" = "miles", "Same county" = "county")

factor_choices <- c("Enrollment" = "enrollment", "Poverty" = "poverty",
                    "English learners" = "english_learners",
                    "Students with disabilities" = "disability",
                    "Homelessness" = "homelessness", "Race and ethnicity" = "race")

school_choices <- setNames(schools$cds, paste0(schools$school, " (", schools$city, ", ", schools$district, ")"))

#colors
blue <- "#257de0"
green <- "#0aac23"
gray <- "#b8b8b8"
ink <- "#191919"
muted <- "#666666"

#map colors: blue is lower than similar schools, orange is higher
gap_breaks <- c(-Inf, -10, -5, 5, 10, Inf)
gap_labels <- c("10 or more points lower", "5 to 10 lower", "Within 5 points",
                "5 to 10 higher", "10 or more higher")
gap_colors <- c("#1757ac", "#6aabf1", "#8f8f8f", "#f5a37a", "#c2410c")
gap_group <- findInterval(schools$gap_y3, gap_breaks[2:5]) + 1

#look shared by every chart
base_theme <- theme_minimal(base_size = 15) +
  theme(
    panel.grid.minor = element_blank(), panel.grid.major = element_line(color = "#e7e7e7", size = 0.3),
    axis.title = element_text(color = muted, size = 12), axis.text = element_text(color = muted),
    legend.position = "top", legend.justification = "left", legend.title = element_blank(),
    plot.margin = margin(5, 20, 5, 5)
  )

## -----------------------------------------------------------------------------
## Part 2 - User Interface
## -----------------------------------------------------------------------------

page_style <- "
  body { color: #191919; }
  .tile { border: 1px solid #e7e7e7; border-radius: 8px; padding: 12px 16px; margin-bottom: 16px; min-height: 154px; }
  .tile-label { color: #666666; font-size: 14px; }
  .tile-value { font-size: 26px; font-weight: 600; line-height: 1.3; }
  .tile-note { color: #666666; font-size: 13px; }
  .section { margin: 28px 0 8px; }
  .section h4 { margin-bottom: 2px; }
  .quiet { color: #666666; font-size: 14px; }
  .custom-note { background: #fff6e0; border-radius: 8px; padding: 10px 14px; margin-bottom: 16px; }
  .leaflet-container { background: #f2f3f0; }
  table.dataTable { font-size: 14px; }
  table.dataTable th { white-space: nowrap; }
  .readable { max-width: 760px; }
  .tip { position: absolute; pointer-events: none; background: #ffffff; border: 1px solid #c2c2c2;
         border-radius: 6px; padding: 6px 10px; font-size: 13px; z-index: 10; max-width: 260px; }"

school_page <- sidebarLayout(
  sidebarPanel(
    width = 3,
    selectizeInput("school", "Find a school", choices = NULL,
                   options = list(placeholder = "Type a school, city or district", maxOptions = 50)),
    radioButtons("cutoff", "Highlight schools that are lower by at least", cutoffs, standard_cutoff),
    p(class = "quiet", "In all three years, compared with their own similar schools."),
    tags$hr(),
    radioButtons("area", "Look for similar schools in", areas),
    checkboxGroupInput("factors", "Match schools on", factor_choices, STANDARD_FACTORS),
    actionButton("reset", "Back to standard comparison", class = "btn-sm btn-outline-secondary")
  ),
  mainPanel(
    width = 9,
    uiOutput("heading"),
    uiOutput("custom_note"),
    uiOutput("tiles"),
    div(class = "section", h4("Where it falls among similar schools"),
        div(class = "quiet", textOutput("strip_note"))),
    div(style = "position: relative;",
        plotOutput("strip", height = 150, hover = hoverOpts("strip_hover", delay = 60, delayType = "throttle")),
        uiOutput("strip_tip")),
    div(class = "section", h4("Schools to learn from"), div(class = "quiet", textOutput("learn_note"))),
    radioButtons("show", NULL, c("Consistently lower" = "lower", "All similar schools" = "all"), inline = TRUE),
    DTOutput("match_table"),
    fluidRow(
      column(6, div(class = "section", h4("Where they are")), leafletOutput("match_map", height = 380)),
      column(6, div(class = "section", h4("What looks different")),
             tableOutput("differences"),
             p(class = "quiet", "Medians for each set of schools. These are clues for a conversation, not causes."))
    ),
    fluidRow(
      column(6, div(class = "section", h4("Three-year trend")), plotOutput("trend", height = 300)),
      column(6, div(class = "section", h4("Student groups and grades")), plotOutput("group_plot", height = 460),
             p(class = "quiet", "The state hides results for very small groups, so some are missing."))
    )
  )
)

map_page <- div(
  fluidRow(
    column(3, selectInput("map_county", "County", c("All counties" = "", sort(unique(schools$county))))),
    column(3, uiOutput("map_district_ui")),
    column(3, selectInput("map_level", "School level", c("All levels" = "", "Elementary", "Middle", "High", "K-12"))),
    column(3, selectInput("map_lower", "Show", c("All schools" = 0,
      "Lower by 3+ points, all 3 years" = 3, "Lower by 5+ points, all 3 years" = 5,
      "Lower by 7+ points, all 3 years" = 7, "Lower by 10+ points, all 3 years" = 10)))
  ),
  uiOutput("map_note"),
  leafletOutput("state_map", height = 620)
)

method_page <- div(
  class = "readable",
  h3("How this works"),
  p("A student is ", strong("chronically absent"), " when they miss 10% or more of the days they were enrolled."),
  h4("Finding similar schools"),
  p("Each school is matched to the 20 closest schools at its level: elementary, middle, high or K-12. The standard
    comparison looks across the whole state and matches on enrollment, poverty, English learners, students with
    disabilities and homelessness. Each factor counts equally."),
  p("Race and ethnicity are off at first, so the comparison doesn't treat racial gaps as expected. You can turn them on."),
  h4("Consistently lower"),
  p("A school is highlighted when its rate was below the median of its own similar schools by at least the points you
    choose, in all three years. This always uses the standard comparison. Changing the settings changes which
    schools you see, not which ones are highlighted."),
  h4("The range around a gap"),
  p("Rates move up and down by chance, especially in small schools. The range is an approximate 95% range for the gap.
    If it includes zero, the school may be no different from its similar schools. Absences tend to cluster, for example
    when an illness spreads, so the real uncertainty is probably somewhat wider."),
  h4("What this can't tell you"),
  tags$ul(
    tags$li("A lower rate doesn't prove the school caused it."),
    tags$li("Matching only uses what the state publishes. It misses things like transportation, health and housing costs."),
    tags$li("Differences between schools are clues to ask about, not explanations.")
  ),
  h4("Data"),
  p("All data are public files from the ", a("California Department of Education",
    href = "https://www.cde.ca.gov/ds/ad/downloadabledata.asp"), ". Absence covers ", years[1], " to ", latest,
    ". Spending per student is from 2024-25. The app includes ", format(nrow(schools), big.mark = ","),
    " schools with a traditional program and at least 100 students. It leaves out fully or mainly virtual schools."),
  p("County regions follow the ", a("state's 11 county groupings",
    href = "https://www.cde.ca.gov/Ls/ex/sosexplearncontacts.asp"), "."),
  h4("Related work"),
  p(a("CA_AbsenteeismAnalysis", href = "https://github.com/EvanPictonK12/CA_AbsenteeismAnalysis"),
    " models which California schools have unusual absence rates. ",
    a("SchoolFactors", href = "https://schoolfactors.org/"), " compares test scores among similar schools."),
  p(class = "quiet", "Built by Jeffrey Yo, Ph.D. This is an independent project, not an official state tool.")
)

ui <- navbarPage(
  title = "Chronic Absence Explorer", id = "page",
  theme = bs_theme(version = 5, primary = blue),
  header = tags$head(
    tags$style(HTML(page_style)),
    tags$link(rel = "stylesheet", href = "street_map/maplibre-gl.css"),
    tags$script(src = "street_map/maplibre-gl.js"),
    tags$script(src = "street_map/leaflet-maplibre-gl.js")
  ),
  tabPanel("My school", value = "school", school_page),
  tabPanel("State map", value = "map", map_page),
  tabPanel("Method", value = "method", method_page)
)

## -----------------------------------------------------------------------------
## Part 3 - Server
## -----------------------------------------------------------------------------

#Light gray street map from OpenFreeMap. It is free and needs no key, but the
#credit line has to stay. It is drawn in the browser by MapLibre (the files in
#shiny/street_map), so it stays sharp at any zoom. Parks and woods are hidden. If the map
#can't load, the county lines still show. The county lines are hidden up close,
#because they are simplified and drift from the streets.
street_map_js <- "
function(el, x) {
  try {
    var streets = L.maplibreGL({ style: 'https://tiles.openfreemap.org/styles/positron' }).addTo(this);
    var gl = streets.getMaplibreMap();
    gl.on('style.load', function() {
      ['park', 'landcover_wood'].forEach(function(id) {
        if (gl.getLayer(id)) gl.setLayoutProperty(id, 'visibility', 'none');
      });
    });
  } catch (error) {
    console.warn('The street map could not load: ' + error.message);
  }
}"

base_map <- function() {
  leaflet(options = leafletOptions(preferCanvas = TRUE, maxZoom = 18)) %>%
    addPolygons(lng = outlines$x, lat = outlines$y, color = "#a3a3a3", weight = 1, opacity = 1,
                fill = FALSE, group = "counties", options = pathOptions(interactive = FALSE)) %>%
    groupOptions("counties", zoomLevels = 0:8) %>%
    htmlwidgets::onRender(street_map_js)
}

server <- function(input, output, session) {

  updateSelectizeInput(session, "school", choices = school_choices, selected = FIRST_SCHOOL, server = TRUE)

  observeEvent(input$reset, {
    updateRadioButtons(session, "area", selected = "state")
    updateCheckboxGroupInput(session, "factors", selected = STANDARD_FACTORS)
    updateRadioButtons(session, "cutoff", selected = standard_cutoff)
  })

  ## ---------------------------
  ## chosen school and its matches
  ## ---------------------------

  row <- reactive({
    i <- match(input$school, schools$cds)
    req(!is.na(i))
    i
  })
  school <- reactive(schools[row(), ])
  cutoff <- reactive(as.numeric(input$cutoff))

  is_custom <- reactive(input$area != "state" || !setequal(input$factors, STANDARD_FACTORS))

  matches <- reactive({
    validate(need(length(input$factors) > 0, "Choose at least one thing to match schools on."))
    found <- find_matches(schools, scaled, row(), input$factors, input$area)
    validate(need(nrow(found) >= 5, "Fewer than 5 similar schools here. Try a larger area."))
    schools[found$row, ] %>%
      mutate(distance = found$distance, miles = found$miles,
             lower = is_consistently_lower(highest_gap, cutoff()))
  })

  #consistently lower matches that are also lower than the chosen school now
  learn_from <- reactive({
    this_rate <- school()$rate_y3
    matches() %>% filter(lower, rate_y3 < this_rate) %>% arrange(rate_y3)
  })

  ## ---------------------------
  ## school page: heading and tiles
  ## ---------------------------

  output$heading <- renderUI({
    s <- school()
    tagList(h3(s$school), p(class = "quiet", paste0(
      s$district, " \u00b7 ", s$city, ", ", s$county, " County \u00b7 ", s$level, " \u00b7 ",
      format(s$enrollment, big.mark = ","), " students \u00b7 ", round(s$pct_poverty), "% low-income",
      if (isTRUE(s$charter)) " \u00b7 Charter")))
  })

  output$custom_note <- renderUI({
    m <- matches()
    few <- nrow(m) < N_MATCHES
    loose <- closeness(mean(m$distance)) == "Loose"
    if (!is_custom() && !few && !loose) return(NULL)
    div(class = "custom-note",
        if (is_custom()) "You're using a custom comparison. ",
        if (few) paste0("Only ", nrow(m), " schools at this level are in this area. "),
        if (loose) "These schools are not very alike, so read the gap with care.")
  })

  output$tiles <- renderUI({
    s <- school()
    m <- matches()
    gap <- gap_from_matches(s$rate_y3, m$rate_y3)
    range <- gap_range(s$rate_y3, s$n_y3, m$rate_y3)
    signed <- function(x) paste0(ifelse(x > 0, "+", ifelse(x < 0, "\u2212", "")), format(round(abs(x), 1), nsmall = 1))
    status <- if (is.na(s$highest_gap)) {
      tile("Consistently lower?", "Not enough data", "Needs all three years")
    } else if (is_consistently_lower(s$highest_gap, cutoff())) {
      tile("Consistently lower?", "Yes", paste("By", cutoff(), "or more points in all three years"))
    } else {
      tile("Consistently lower?", "No", paste("Not by", cutoff(), "points in all three years"))
    }
    fluidRow(
      column(3, tile("Chronically absent", pct(s$rate_y3),
                     paste0(latest, "; was ", pct(s$rate_y1), " in ", years[1]))),
      column(3, tile("Compared with similar schools", gap_text(gap),
                     paste0("Their median is ", pct(median(m$rate_y3)), ". Range: ",
                            signed(range[1]), " to ", signed(range[2])))),
      column(3, status),
      column(3, tile("How alike the matches are", as.character(closeness(mean(m$distance))),
                     paste0(nrow(m), " schools, ", round(min(m$pct_poverty)), "\u2013",
                            round(max(m$pct_poverty)), "% low-income")))
    )
  })

  ## ---------------------------
  ## school page: strip of similar schools
  ## ---------------------------

  strip_data <- reactive({
    m <- matches()
    bind_rows(
      m %>% transmute(school, city, rate = rate_y3, type = ifelse(lower, "Consistently lower", "Other similar school")),
      school() %>% transmute(school, city, rate = rate_y3, type = "This school")
    ) %>%
      mutate(type = factor(type, c("This school", "Consistently lower", "Other similar school")), y = 0) %>%
      arrange(desc(type))
  })

  output$strip_note <- renderText(paste0("Share of students chronically absent, ", latest,
                                         ". Each dot is a school. Point at one to see its name."))

  output$strip <- renderPlot({
    d <- strip_data()
    ggplot(d, aes(rate, y, fill = type, size = type)) +
      geom_hline(yintercept = 0, color = "#c2c2c2", size = 0.4) +
      geom_point(shape = 21, color = "white", stroke = 1) +
      scale_fill_manual(values = c("This school" = blue, "Consistently lower" = green, "Other similar school" = gray), drop = FALSE) +
      scale_size_manual(values = c("This school" = 8, "Consistently lower" = 6, "Other similar school" = 5), drop = FALSE) +
      scale_x_continuous(labels = function(x) paste0(x, "%"), limits = c(0, NA), expand = expansion(c(0.02, 0.05))) +
      scale_y_continuous(limits = c(-1, 1)) +
      labs(x = NULL, y = NULL) +
      guides(fill = guide_legend(override.aes = list(size = 5)), size = "none") +
      base_theme +
      theme(panel.grid.major.y = element_blank(), axis.text.y = element_blank())
  }, res = 96)

  output$strip_tip <- renderUI({
    hover <- input$strip_hover
    req(hover)
    near <- nearPoints(strip_data(), hover, xvar = "rate", yvar = "y", threshold = 25, maxpoints = 1)
    req(nrow(near) == 1)
    div(class = "tip", style = paste0("left:", min(hover$coords_css$x + 12, 600), "px; top:0px;"),
        strong(pct(near$rate)), br(), near$school, br(), span(class = "quiet", near$city))
  })

  ## ---------------------------
  ## school page: table of matches
  ## ---------------------------

  output$learn_note <- renderText({
    n <- nrow(learn_from())
    lead <- if (n == 0) {
      "None of these similar schools is highlighted at this cutoff and lower than this school now. Try a lower cutoff, or see all similar schools."
    } else {
      paste0(n, " similar ", if (n == 1) "school has" else "schools have",
             " lower absence than this school now, and ", if (n == 1) "was" else "were", " at least ", cutoff(),
             " points below ", if (n == 1) "its" else "their", " own similar schools in all three years.")
    }
    lead
  })

  output$match_table <- renderDT({
    d <- if (input$show == "lower") learn_from() else matches()
    table <- d %>% transmute(
      School = school, District = district, Miles = round(miles), Match = as.character(closeness(distance)),
      `Low-income` = pct_poverty / 100, Students = enrollment,
      y1 = rate_y1 / 100, y2 = rate_y2 / 100, y3 = rate_y3 / 100, Unexcused = pct_unexcused / 100,
      Highlighted = ifelse(lower, "Yes", ""))
    names(table)[7:9] <- years
    if (input$show == "lower") table$Highlighted <- NULL
    datatable(table, rownames = FALSE, selection = "none", class = "compact hover",
              options = list(dom = "t", pageLength = N_MATCHES, scrollX = TRUE,
                             language = list(emptyTable = "No schools to show at this cutoff"))) %>%
      formatPercentage("Low-income", 0) %>%
      formatPercentage(years, 1) %>%
      formatPercentage("Unexcused", 0) %>%
      formatRound("Students", 0)
  })

  ## ---------------------------
  ## school page: map, differences, trend, groups
  ## ---------------------------

  output$match_map <- renderLeaflet({
    m <- matches()
    s <- school()
    label <- paste0(m$school, ", ", m$city, ": ", pct(m$rate_y3))
    base_map() %>%
      addCircleMarkers(lng = m$lon, lat = m$lat, radius = ifelse(m$lower, 8, 6), weight = 1.5, color = "white",
                       fillColor = ifelse(m$lower, green, "#8a8a8a"), fillOpacity = 1, opacity = 1, label = label) %>%
      addCircleMarkers(lng = s$lon, lat = s$lat, radius = 10, weight = 2, color = "white", fillColor = blue,
                       fillOpacity = 1, opacity = 1, label = paste0(s$school, ": ", pct(s$rate_y3))) %>%
      addLegend("bottomleft", colors = c(blue, green, "#8a8a8a"), opacity = 1,
                labels = c("This school", "Consistently lower", "Other similar school")) %>%
      fitBounds(min(m$lon, s$lon), min(m$lat, s$lat), max(m$lon, s$lon), max(m$lat, s$lat),
                options = list(padding = c(30, 30)))
  })

  output$differences <- renderTable({
    s <- school()
    m <- matches()
    better <- learn_from()
    #median, with the right unit, or a dash when nothing is available
    middle <- function(d, column, unit) {
      x <- median(d[[column]], na.rm = TRUE)
      if (is.na(x)) return("\u2013")
      switch(unit, pct = pct(x), num = format(round(x, 1), nsmall = 1),
             usd = paste0("$", format(round(x, -2), big.mark = ",")))
    }
    rows <- tribble(
      ~label,                                  ~column,           ~unit,
      "Average days absent",                   "days_absent",     "num",
      "Absences that were unexcused",          "pct_unexcused",   "pct",
      "Students enrolled all year",            "pct_stable",      "pct",
      "Students suspended",                    "suspension_rate", "pct",
      "Average teacher experience (years)",    "teacher_years",   "num",
      "Spending per student (2024-25)",        "spending",        "usd"
    )
    column_for <- function(d) mapply(function(column, unit) middle(d, column, unit), rows$column, rows$unit)
    out <- data.frame(rows$label, column_for(s), column_for(better), column_for(m))
    names(out) <- c("", "This school", "Schools to learn from", "All similar schools")
    out
  }, align = "lrrr", spacing = "s", width = "100%")

  output$trend <- renderPlot({
    s <- school()
    m <- matches()
    d <- data.frame(
      year = factor(rep(years, 2), years),
      rate = c(s$rate_y1, s$rate_y2, s$rate_y3, median(m$rate_y1, na.rm = TRUE), median(m$rate_y2, na.rm = TRUE), median(m$rate_y3)),
      line = factor(rep(c("This school", "Median of similar schools"), each = 3), c("This school", "Median of similar schools"))
    ) %>% filter(!is.na(rate))
    ggplot(d, aes(year, rate, color = line, group = line)) +
      geom_line(size = 1) +
      geom_point(size = 3) +
      #label the higher line above and the lower line below, so they don't collide
      geom_text(data = d %>% group_by(year) %>% mutate(side = ifelse(rate == max(rate), -1.1, 2)),
                aes(label = pct(rate), vjust = side), color = ink, size = 4, show.legend = FALSE) +
      scale_color_manual(values = c("This school" = blue, "Median of similar schools" = "#8a8a8a")) +
      scale_y_continuous(labels = function(x) paste0(x, "%"), limits = c(0, NA), expand = expansion(c(0, 0.15))) +
      labs(x = NULL, y = NULL) +
      base_theme +
      theme(panel.grid.major.x = element_blank())
  }, res = 96)

  output$group_plot <- renderPlot({
    this_cds <- school()$cds
    d <- group_state %>% inner_join(filter(groups, cds == this_cds), by = "group")
    validate(need(nrow(d) > 0, "No student group results are published for this school."))
    d <- d %>% mutate(label = factor(label, rev(group_state$label)))
    ggplot(d, aes(y = label)) +
      geom_segment(aes(x = state_rate, xend = rate, yend = label), color = "#e0e0e0", size = 1) +
      geom_point(aes(state_rate, color = "Statewide"), size = 3) +
      geom_point(aes(rate, color = "This school"), size = 4) +
      scale_color_manual(values = c("This school" = blue, "Statewide" = gray), limits = c("This school", "Statewide")) +
      scale_x_continuous(labels = function(x) paste0(x, "%"), limits = c(0, NA)) +
      labs(x = paste("Chronically absent,", latest), y = NULL) +
      base_theme +
      theme(panel.grid.major.y = element_blank(), axis.text.y = element_text(color = ink))
  }, res = 96)

  ## ---------------------------
  ## state map
  ## ---------------------------

  output$map_district_ui <- renderUI({
    districts <- if (input$map_county == "") character(0) else sort(unique(schools$district[schools$county == input$map_county]))
    selectInput("map_district", "District", c(stats::setNames("", if (length(districts)) "All districts" else "Choose a county first"), districts))
  })

  map_rows <- reactive({
    keep <- !is.na(schools$gap_y3)
    if (input$map_county != "") keep <- keep & schools$county == input$map_county
    if (isTRUE(input$map_district != "")) keep <- keep & schools$district == input$map_district
    if (input$map_level != "") keep <- keep & schools$level == input$map_level
    if (input$map_lower != "0") keep <- keep & is_consistently_lower(schools$highest_gap, as.numeric(input$map_lower))
    which(keep)
  })

  output$map_note <- renderUI(p(class = "quiet", paste0(
    format(length(map_rows()), big.mark = ","), " schools. Color shows how each school's chronic absence in ", latest,
    " compares with its 20 most similar schools statewide. Click a dot to open that school.")))

  output$state_map <- renderLeaflet({
    base_map() %>%
      setView(-119.4, 37.2, zoom = 6) %>%
      addLegend("bottomleft", colors = gap_colors, labels = gap_labels, opacity = 1,
                title = "Compared with similar schools")
  })

  #redraw only the dots when a filter changes. The page must be open first,
  #because a map that has not been drawn cannot be updated.
  observe({
    req(input$page == "map", input$state_map_bounds)
    d <- schools[map_rows(), ]
    proxy <- leafletProxy("state_map") %>% clearGroup("schools")
    if (nrow(d) == 0) return()
    proxy %>% addCircleMarkers(
      lng = d$lon, lat = d$lat, layerId = d$cds, group = "schools",
      radius = if (nrow(d) > 1500) 4 else 6, weight = 1, color = "white", opacity = 1,
      fillColor = gap_colors[gap_group[map_rows()]], fillOpacity = 0.9,
      label = paste0(d$school, ", ", d$city, ": ", pct(d$rate_y3), " (",
                     vapply(d$gap_y3, gap_text, character(1)), ")"))
  })

  #zoom to the chosen county
  observeEvent(list(input$map_county, input$map_district), {
    req(input$page == "map")
    d <- schools[map_rows(), ]
    if (input$map_county == "") {
      leafletProxy("state_map") %>% setView(-119.4, 37.2, zoom = 6)
    } else if (nrow(d) > 0) {
      leafletProxy("state_map") %>% fitBounds(min(d$lon), min(d$lat), max(d$lon), max(d$lat))
    }
  }, ignoreInit = TRUE)

  observeEvent(input$state_map_marker_click, {
    updateSelectizeInput(session, "school", choices = school_choices,
                         selected = input$state_map_marker_click$id, server = TRUE)
    updateNavbarPage(session, "page", selected = "school")
  })
}

shinyApp(ui, server)

## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
