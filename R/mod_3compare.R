#' 3compare UI Function
#'
#' @description A shiny Module.
#'
#' @param id,input,output,session Internal parameters for {shiny}.
#'
#' @noRd
#'
#' @import shiny
mod_3compare_ui <- function(id, cfg) {
  # Extract config locals
  Dict <- cfg$Dict
  options <- cfg$options
  sidebar <- cfg$sidebar$compare

  ns <- NS(id)

  # Decide numbering for optional sections
  if (isTRUE(options$include_climateChange)) {
    LI_num <- "4"
  } else {
    LI_num <- "3"
  }

  # The live objective section (visible_objectiveOptions) comes last, numbered
  # after Constraints; skip the Constraints number when that section is off.
  obj_num <- as.character(
    as.integer(LI_num) + as.integer(isTRUE(options$include_lockedArea))
  )

  # Unpack all pre-computed sidebar vars from config into the local environment.
  # rlang::env_bind() splices the named list so each key becomes a local variable
  # (e.g. sidebar$Vars1 -> Vars1).
  Vars1 <- Vars2 <- slider_varsBioR1 <- slider_varsBioR2 <- slider_varsSilent1 <- slider_varsSilent2 <- check_lockIn1 <- check_lockIn2 <- check_lockOut1 <- check_lockOut2 <- NULL

  rlang::env_bind(environment(), !!!sidebar)

  # tagList(
  shiny::sidebarLayout(
    shiny::sidebarPanel(
      width = 4,
      shiny::p(shiny::HTML(
        "<strong>To Run Comparison:</strong> Select the features you want to compare
                                                and click 'Run Analysis'. For a detailed display of the spatial plans,
                                                targets and costs of the two analyses, navigate through the additional tabs."
      )),
      shiny::hr(style = "border-top: 1px solid #000000;"),
      shiny::splitLayout(
        shiny::h2(
          "Scenario 1",
          style = "width: 100%; text-align:center; display: block"
        ),
        shiny::h2(
          "Scenario 2",
          style = "width: 100%; text-align:center; display: block"
        ),
      ),
      shiny::splitLayout(
        shiny::actionButton(
          ns("copyFromScen2"),
          label = shiny::tagList(
            shiny::icon("arrow-left"),
            " Match Scenario 2"
          ),
          width = "100%",
          class = "btn btn-outline-secondary btn-sm"
        ),
        shiny::actionButton(
          ns("copyFromScen1"),
          label = shiny::tagList(
            shiny::icon("arrow-right"),
            " Match Scenario 1"
          ),
          width = "100%",
          class = "btn btn-outline-secondary btn-sm"
        )
      ),
      shiny::h2("1. Select Feature Targets"),
      shiny::actionButton(
        ns("resetSlider"),
        "Reset All Features",
        width = "100%",
        class = "btn btn-outline-primary",
        style = "display: block; margin-left: auto; margin-right: auto; padding:4px; font-size:120%"
      ),
      shiny::splitLayout(
        fcustom_sliderCategory(
          Vars1,
          labelNum = 1,
          lock_prefix = "lock1_",
          lock_label = "Lock Scenario 1 targets"
        ),
        fcustom_sliderCategory(
          Vars2,
          labelNum = 1,
          lock_prefix = "lock2_",
          lock_label = "Lock Scenario 2 targets"
        )
      ),
      shinyjs::hidden(div(
        id = ns("switchSilentFeatures"),
        # Hidden by default; shown by the server only when SilentFeature rows
        # exist in Dict (see utils_server.R fapply_ui_switches()). Each slider
        # represents one category; individual layers are never shown in the UI
        # but all receive the same target value when the prioritisation runs.
        shiny::h3(paste0(
          "1.",
          length(unique(Vars1$category)) + 1,
          " Grouped Features"
        )),
        shiny::splitLayout(
          shinyWidgets::materialSwitch(
            inputId = ns("lock_silent1"),
            label = "Lock Scenario 1 targets",
            value = FALSE,
            status = "primary"
          ),
          shinyWidgets::materialSwitch(
            inputId = ns("lock_silent2"),
            label = "Lock Scenario 2 targets",
            value = FALSE,
            status = "primary"
          )
        ),
        shiny::splitLayout(
          fcustom_sliderCategory(
            slider_varsSilent1,
            labelNum = 1,
            byCategory = TRUE
          ),
          fcustom_sliderCategory(
            slider_varsSilent2,
            labelNum = 1,
            byCategory = TRUE
          )
        ),
      )),
      shinyjs::hidden(div(
        id = ns("switchBioregions"),
        # Hidden by default; shown by the server only when options$include_bioregion
        # is TRUE (see utils_server.R fapply_ui_switches()). No UI-level conditional
        # is needed because shinyjs::hidden() already prevents rendering until shown.
        shiny::h3(paste0(
          "1.",
          length(unique(Vars1$category)) +
            length(unique(slider_varsSilent1$category)) +
            1,
          " Bioregions"
        )),
        shiny::splitLayout(
          shinyWidgets::materialSwitch(
            inputId = ns("lock_bioregion1"),
            label = "Lock Scenario 1 targets",
            value = FALSE,
            status = "primary"
          ),
          shinyWidgets::materialSwitch(
            inputId = ns("lock_bioregion2"),
            label = "Lock Scenario 2 targets",
            value = FALSE,
            status = "primary"
          )
        ),
        shiny::splitLayout(
          fcustom_sliderCategory(
            slider_varsBioR1,
            labelNum = 1,
            byCategory = TRUE
          ),
          fcustom_sliderCategory(
            slider_varsBioR2,
            labelNum = 1,
            byCategory = TRUE
          )
        ),
      )),
      shiny::h2("2. Select Cost Layer"),
      shiny::splitLayout(
        # This was needed to account for cost not expanding inside splitlayout
        # Thanks to https://stackoverflow.com/questions/40077388/shiny-splitlayout-and-selectinput-issue
        tags$head(tags$style(HTML(
          ".shiny-split-layout > div {overflow: visible;}"
        ))),
        cellWidths = c("0%", "50%", "50%"), # note the 0% here at position zero...
        create_fancy_dropdown(
          id,
          "costid1",
          Dict %>%
            dplyr::filter(.data$type == "Cost")
        ),
        create_fancy_dropdown(
          id,
          "costid2",
          Dict %>%
            dplyr::filter(.data$type == "Cost")
        ),
      ),
      # (the live visible_objectiveOptions version is rendered last, after
      # Constraints -- see below)
      if (!isTRUE(options$visible_objectiveOptions)) {
        shiny::tagList(
          shinyjs::hidden(div(
            id = ns("switchMinSet"),
            shiny::h3("Minimum Set"),
            shiny::p(
              "This analysis will use the minimum set objective which aims to find the set of
                 planning units that meets all targets for the smallest possible cost."
            )
          )),
          shinyjs::hidden(div(
            id = ns("switchMinShortfall"),
            shiny::h3("Choose a Budget"),
            shiny::p(
              "This analysis will use the minimum shortfall objective which aims to find the set of
                 planning units that minimize the overall shortfall for the targets for as many features
                 as possible while staying within a fixed budget."
            ),
            shiny::br(),
            shiny::p(
              "Choose the total budget (% of cost layer) for your analysis."
            ),
            shiny::splitLayout(
              shiny::numericInput(
                inputId = ns("budget1"),
                label = "Budget 1 (%)",
                value = 30,
                min = 0,
                max = 100
              ),
              shiny::numericInput(
                inputId = ns("budget2"),
                label = "Budget 2 (%)",
                value = 30,
                min = 0,
                max = 100
              ),
            ),
          ))
        )
      },
      if (isTRUE(options$include_climateChange)) {
        div(
          shiny::h2("3. Climate-smart"),
          shiny::p("Should the spatial plan be made climate-resilient?"),
          shiny::p(
            "NOTE: This will slow down the analysis significantly. Be patient."
          ),
          shiny::fluidRow(
            shiny::column(
              6,
              create_fancy_dropdown(
                id = id,
                id_in = "climateid1",
                Dict = Dict %>%
                  dplyr::filter(.data$type == "Climate") %>%
                  dplyr::add_row(
                    nameCommon = "Don't consider",
                    nameVariable = "NA",
                    category = "Climate",
                    type = "Climate",
                    .before = 1
                  )
              ),
              if (isTRUE(options$visible_climateOptions)) {
                fclimate_options_ui(id = id, options = options, suffix = "1")
              }
            ),
            shiny::column(
              6,
              create_fancy_dropdown(
                id = id,
                id_in = "climateid2",
                Dict = Dict %>%
                  dplyr::filter(.data$type == "Climate") %>%
                  dplyr::add_row(
                    nameCommon = "Don't consider",
                    nameVariable = "NA",
                    category = "Climate",
                    type = "Climate",
                    .before = 1
                  )
              ),
              if (isTRUE(options$visible_climateOptions)) {
                fclimate_options_ui(id = id, options = options, suffix = "2")
              }
            )
          )
        )
      },
      shinyjs::hidden(div(
        id = ns("switchConstraints"),
        shiny::h2(paste0(LI_num, ". Constraints")),
        shiny::p(
          "You can also lock-in or lock-out some pre-defined areas to ensure they are either specifically included (lock-in) or excluded (lock-out) from the protected area. Planning Units outside these areas will be selected if needed to meet the targets."
        ),
        if (nrow(check_lockIn1) > 0 || nrow(check_lockIn2) > 0) {
          shiny::h3(paste0(LI_num, ".1 Locked-In Areas"))
        },
        if (nrow(check_lockIn1) > 0 || nrow(check_lockIn2) > 0) {
          shiny::splitLayout(
            fcustom_checkCategory(check_lockIn1),
            fcustom_checkCategory(check_lockIn2)
          )
        },
        if (nrow(check_lockOut1) > 0 || nrow(check_lockOut2) > 0) {
          shiny::h3(paste0(LI_num, ".2 Locked-Out Areas"))
        },
        if (nrow(check_lockOut1) > 0 || nrow(check_lockOut2) > 0) {
          shiny::splitLayout(
            fcustom_checkCategory(check_lockOut1),
            fcustom_checkCategory(check_lockOut2)
          )
        }
      )),
      if (isTRUE(options$visible_objectiveOptions)) {
        # Live per-scenario objective dropdown + dynamic budget (replaces the
        # static switchMinSet / switchMinShortfall divs).
        div(
          shiny::h2(paste0(obj_num, ". Objective Function")),
          shiny::fluidRow(
            shiny::column(
              6,
              fobjective_options_ui(id = id, options = options, suffix = "1")
            ),
            shiny::column(
              6,
              fobjective_options_ui(id = id, options = options, suffix = "2")
            )
          )
        )
      },
      shiny::br(), # Leave space for analysis button at bottom
      shiny::br(), # Leave space for analysis button at bottom
      shiny::fixedPanel(
        style = "z-index:100", # To force the button above all plots.
        shiny::actionButton(
          ns("analyse"),
          "Run Analysis",
          shiny::icon("paper-plane"),
          width = "100%",
          class = "btn btn-primary",
          style = "display: block; float: left; padding:4px; font-size:150%;"
        ),
        right = "71%",
        bottom = "1%",
        left = "5%"
      ),
    ),
    shiny::mainPanel(
      tabsetPanel(
        id = ns("tabs"),
        type = "pills",
        tabPanel(
          "Comparison",
          value = 1,
          shiny::fixedPanel(
            style = "z-index:100", # To force the buttons above all plots.
            shiny::div(
              style = "display:flex; gap:10px; justify-content:flex-end; align-items:center;",
              shiny::downloadButton(
                ns("dlSpatialComp"),
                "Download Spatial File",
                style = "padding:4px; font-size:120%"
              ),
              shiny::downloadButton(
                ns("dlPlot1"),
                "Download Plot",
                style = "padding:4px; font-size:120%"
              )
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_comp")))),
          shiny::textOutput(ns("txt_comp")),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_comp"),
            height = "600px"
          ))
        ),
        tabPanel(
          "Explore",
          value = "11",
          shiny::span(shiny::h2("Explore Map")),
          shiny::p(
            "Compare the two scenarios spatially, or inspect each scenario's selected areas and constraints."
          ),
          shiny::br(),
          shiny::div(
            style = "position: relative;",
            shinycssloaders::withSpinner(
              leaflet::leafletOutput(
                ns("leaflet_map_explore"),
                height = "650px"
              )
            ),
            # Top-left: Display Mode controls. The leaflet zoom control for
            # this map lives at bottom-left only (see
            # output$leaflet_map_explore's renderLeaflet()), so this panel
            # does not need to be offset to clear it.
            shiny::absolutePanel(
              id = ns("displayModePanel"),
              class = "panel panel-default",
              fixed = FALSE,
              draggable = TRUE,
              top = "10px",
              left = "10px",
              width = "260px",
              style = "background-color: rgba(255, 255, 255, 0.9); padding: 10px; border-radius: 5px; z-index: 1000;",
              shiny::h4("Display Mode", style = "margin-top: 0;"),
              shiny::radioButtons(
                inputId = ns("exploreMode"),
                label = NULL,
                choices = c("Compare" = "compare", "Scenario" = "scenario"),
                selected = "compare"
              ),
              shinyjs::hidden(
                shiny::div(
                  id = ns("exploreScenarioToggles"),
                  shiny::checkboxInput(
                    ns("showScen1"),
                    "Show Scenario 1",
                    value = TRUE
                  ),
                  shiny::checkboxInput(
                    ns("showScen2"),
                    "Show Scenario 2",
                    value = TRUE
                  )
                )
              )
            ),
            # Top-right: Planning Unit click-to-inspect panel.
            shiny::absolutePanel(
              id = ns("planningUnitPanel"),
              class = "panel panel-default",
              fixed = FALSE,
              draggable = TRUE,
              top = "10px",
              right = "10px",
              width = "260px",
              style = "background-color: rgba(255, 255, 255, 0.9); padding: 10px; border-radius: 5px; max-height: 600px; overflow-y: auto; z-index: 1000;",
              # No static "Planning Unit" heading here - the single heading
              # ("Planning Unit" by default, "Planning Unit #<id>" once a
              # planning unit is clicked) is rendered entirely inside
              # exploreInfoPanelContent so the 2nd heading replaces the 1st
              # rather than appearing in addition to it.
              shiny::uiOutput(ns("exploreInfoPanelContent"))
            )
          )
        ),
        tabPanel(
          "Scenario",
          value = 2,
          shiny::fixedPanel(
            style = "z-index:100", # To force the buttons above all plots.
            shiny::div(
              style = "display:flex; gap:10px; justify-content:flex-end; align-items:center;",
              shiny::downloadButton(
                ns("dlSpatial1"),
                "Download Scenario 1 Spatial",
                style = "padding:4px; font-size:110%"
              ),
              shiny::downloadButton(
                ns("dlSpatial2"),
                "Download Scenario 2 Spatial",
                style = "padding:4px; font-size:110%"
              ),
              shiny::downloadButton(
                ns("dlPlot2"),
                "Download Plot",
                style = "padding:4px; font-size:120%"
              )
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::fluidRow(
            shiny::span(shiny::p(shiny::textOutput(ns("txt_soln")))),
            shiny::column(width = 1),
            shiny::column(
              width = 4,
              shiny::h2(shiny::textOutput(ns("hdr_soln1"))),
              shiny::p(shiny::textOutput(ns("txt_soln1")))
            ),
            shiny::column(width = 2),
            shiny::column(
              width = 4,
              shiny::h2(shiny::textOutput(ns("hdr_soln2"))),
              shiny::p(shiny::textOutput(ns("txt_soln2")))
            ),
            shiny::column(width = 1),
            shinycssloaders::withSpinner(shiny::plotOutput(
              ns("gg_soln"),
              height = "700px"
            ))
          ),
        ),
        tabPanel(
          "Targets",
          value = 3,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.=
            shiny::downloadButton(
              ns("dlPlot3"),
              "Download Plot",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_target")))),
          shiny::br(),
          shiny::selectInput(
            inputId = ns("checkSort"),
            label = "Sort plot by:",
            choices = c(
              "Category" = "category",
              # "Feature" = "feature",
              "Target" = "target",
              "Representation" = "representation",
              "Difference from Target" = "difference"
            ),
            selected = "category",
            multiple = FALSE
          ),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_target"),
            height = "700px"
          ))
        ),
        tabPanel(
          "Cost",
          value = 4,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.=
            shiny::downloadButton(
              ns("dlPlot4"),
              "Download Plot",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_cost")))),
          shiny::span(shiny::p(shiny::textOutput(ns("txt_cost")))),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_cost"),
            height = "700px"
          )),
        ),
        tabPanel(
          "Climate",
          value = 7,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.=
            shiny::downloadButton(
              ns("dlPlot7"),
              "Download Plot",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_clim")))),
          shiny::textOutput(ns("txt_clim")),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_clim"),
            height = "600px"
          ))
        ),
        tabPanel(
          "Details",
          value = 8,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.=
            shiny::downloadButton(
              ns("dlPlot8"),
              "Download Table",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_DetsSummary")))),
          shiny::br(),
          shiny::tableOutput(ns("SummaryTable")),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_DetsData")))),
          shiny::tableOutput(ns("DataTable")),
          shiny::uiOutput(ns("silentSection")),
        ),
        tabPanel(
          "Report",
          value = 10,
          shiny::span(shiny::h2("Generate Analysis Report")),
          shiny::p(
            "Download a comprehensive HTML report containing all analysis results from this scenario."
          ),
          shiny::p("The report includes:"),
          shiny::tags$ul(
            shiny::tags$li("Comparison map"),
            shiny::tags$li("Solution map with constraints"),
            shiny::tags$li("Target achievement chart"),
            shiny::tags$li("Cost analysis visualization"),
            shiny::tags$li("Climate resilience analysis (if enabled)"),
            shiny::tags$li(shiny::tagList(shiny::em("prioritizr"), " log")),
          ),
          shiny::br(),
          shiny::downloadButton(
            ns("downloadReportCompare"),
            "Download Report",
            style = "padding:10px 20px; font-size:120%"
          ),
          shiny::uiOutput(ns("reportStatus")),
          shiny::br(),
          shiny::br(),
          shiny::p(
            shiny::em(
              "Note: Report generation may take a few moments. The file will download automatically when ready."
            ),
            style = "color: #666;"
          )
        ),
        tabPanel(
          "Log",
          value = 9,
          shiny::span(shiny::h2("Solver Logs")),
          shiny::textOutput(ns("txt_log_hint")),
          shiny::tabsetPanel(
            id = ns("logTabs"),
            type = "tabs",
            shiny::tabPanel(
              "Scenario 1",
              shinycssloaders::withSpinner(
                shiny::verbatimTextOutput(ns("logText1"), placeholder = TRUE)
              )
            ),
            shiny::tabPanel(
              "Scenario 2",
              shinycssloaders::withSpinner(
                shiny::verbatimTextOutput(ns("logText2"), placeholder = TRUE)
              )
            )
          )
        ),
      )
    )
  )
}


#' 3compare Server Functions
#'
#' @param tab_visible A reactive that returns \code{TRUE} when the
#'   Comparison tab is the active top-level navbar tab, and \code{FALSE}
#'   otherwise. Passed from \code{app_server.R} as
#'   \code{reactive(input$navbar == "Comparison")}. Used alongside
#'   \code{input$tabs} to re-add the WebGL layer on the Explore sub-tab
#'   whenever the user returns to the Comparison navbar tab after visiting
#'   another top-level tab.
#'
#' @noRd
#'
#' @importFrom grDevices col2rgb
#' @importFrom htmlwidgets onRender
mod_3compare_server <- function(id, cfg, tab_visible = shiny::reactive(TRUE)) {
  # Extract config locals
  Dict <- cfg$Dict
  options <- cfg$options
  raw_sf <- cfg$raw_sf
  bndry <- cfg$bndry
  overlay <- cfg$overlay
  map_theme <- cfg$map_theme
  bar_theme <- cfg$bar_theme
  sidebar <- cfg$sidebar$compare

  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    . <- NULL

    # Unpack all pre-computed sidebar vars from config into the local environment.
    # rlang::env_bind() splices the named list so each key becomes a local variable
    # (e.g. sidebar$Vars1 -> Vars1, sidebar$check_lockIn1 -> check_lockIn1, etc.).
    Vars1 <- Vars2 <- slider_varsBioR1 <- slider_varsBioR2 <- slider_varsSilent1 <- slider_varsSilent2 <- check_lockIn1 <- check_lockIn2 <- check_lockOut1 <- check_lockOut2 <- NULL

    rlang::env_bind(environment(), !!!sidebar)

    # Declare all reactiveVals at the top so they are available to all observers
    # and handlers below, regardless of evaluation order.
    analysisTime <- shiny::reactiveVal("")
    solveLog1 <- shiny::reactiveVal(character(0))
    solveLog2 <- shiny::reactiveVal(character(0))

    # Apply all UI show/hide switches driven by options ----
    # Note: switches for elements not yet in the compare UI (switchBoundaryPenalty)
    # are silently ignored by shinyjs until those features are added to this module.
    # include_explore controls both mod_2scenario's and this module's Explore tabs.
    fapply_ui_switches(
      options,
      session,
      tab_climate = "7",
      tab_explore = "11",
      tab_report = "10",
      tab_log = "9"
    )

    # Show/hide the climate-smart approach controls for each scenario panel
    # (no-op unless options$visible_climateOptions is TRUE) ----
    fsetup_climate_option_observers(options, input, suffix = "1")
    fsetup_climate_option_observers(options, input, suffix = "2")

    # Show/hide each scenario's budget input from its live objective dropdown
    # (no-op unless options$visible_objectiveOptions is TRUE) ----
    fsetup_objective_option_observers(options, input, suffix = "1")
    fsetup_objective_option_observers(options, input, suffix = "2")

    shiny::observeEvent(
      input$resetSlider,
      {
        fresetSlider(session, Vars1)
        fresetSlider(session, Vars2)
        fresetSlider(session, slider_varsSilent1) # silent feature category sliders
        fresetSlider(session, slider_varsSilent2)
      },
      ignoreInit = TRUE
    )

    # On analyse: capture timestamp, reset to first tab, scroll to top.
    shiny::observeEvent(input$analyse, {
      analysisTime(format(Sys.time(), "%Y%m%d%H%M%S"))
      shiny::updateTabsetPanel(session, "tabs", selected = 1)
      shinyjs::runjs("window.scrollTo(0, 0)")
    })

    # Set up paired lock-in/lock-out mutual exclusion observers for each scenario
    fsetup_lock_observers(
      input,
      check_lockIn1,
      check_lockOut1,
      li_prefix = "check1LI_",
      lo_prefix = "check1LO_"
    )
    fsetup_lock_observers(
      input,
      check_lockIn2,
      check_lockOut2,
      li_prefix = "check2LI_",
      lo_prefix = "check2LO_"
    )

    # Set up category lock observers for each scenario column
    fsetup_category_lock_observers(
      input,
      session,
      Vars1,
      lock_prefix = "lock1_"
    )
    fsetup_category_lock_observers(
      input,
      session,
      Vars2,
      lock_prefix = "lock2_"
    )

    # Silent features lock for Scenario 1: lock_silent1 syncs all slider_varsSilent1 sliders
    if (!is.null(slider_varsSilent1) && nrow(slider_varsSilent1) > 0) {
      purrr::walk(slider_varsSilent1$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_silent1)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsSilent1$id_in, moved_id)
            purrr::walk(others, function(other_id) {
              current <- shiny::isolate(input[[other_id]])
              if (!identical(current, new_val)) {
                shiny::updateSliderInput(session, other_id, value = new_val)
              }
            })
          },
          ignoreInit = TRUE
        )
      })
    }

    # Silent features lock for Scenario 2: lock_silent2 syncs all slider_varsSilent2 sliders
    if (!is.null(slider_varsSilent2) && nrow(slider_varsSilent2) > 0) {
      purrr::walk(slider_varsSilent2$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_silent2)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsSilent2$id_in, moved_id)
            purrr::walk(others, function(other_id) {
              current <- shiny::isolate(input[[other_id]])
              if (!identical(current, new_val)) {
                shiny::updateSliderInput(session, other_id, value = new_val)
              }
            })
          },
          ignoreInit = TRUE
        )
      })
    }

    # Bioregion lock for Scenario 1: lock_bioregion1 syncs all slider_varsBioR1 sliders
    if (!is.null(slider_varsBioR1) && nrow(slider_varsBioR1) > 0) {
      purrr::walk(slider_varsBioR1$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_bioregion1)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsBioR1$id_in, moved_id)
            purrr::walk(others, function(other_id) {
              current <- shiny::isolate(input[[other_id]])
              if (!identical(current, new_val)) {
                shiny::updateSliderInput(session, other_id, value = new_val)
              }
            })
          },
          ignoreInit = TRUE
        )
      })
    }

    # Bioregion lock for Scenario 2: lock_bioregion2 syncs all slider_varsBioR2 sliders
    if (!is.null(slider_varsBioR2) && nrow(slider_varsBioR2) > 0) {
      purrr::walk(slider_varsBioR2$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_bioregion2)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsBioR2$id_in, moved_id)
            purrr::walk(others, function(other_id) {
              current <- shiny::isolate(input[[other_id]])
              if (!identical(current, new_val)) {
                shiny::updateSliderInput(session, other_id, value = new_val)
              }
            })
          },
          ignoreInit = TRUE
        )
      })
    }

    # Copy all Scenario 2 targets to Scenario 1 (sli2_ -> sli1_).
    # All Scenario 1 lock toggles are turned OFF before copying so that the
    # category-lock observers do not propagate values and overwrite the
    # individual targets being set. Locks are not restored — the user must
    # re-enable them manually after matching. This avoids the async race
    # condition that occurs when trying to restore locks in the same flush.
    shiny::observeEvent(
      input$copyFromScen2,
      {
        # Capture source values before any updates fire
        vals_main <- purrr::map(Vars2$id_in, ~ shiny::isolate(input[[.x]]))
        vals_silent <- purrr::map(
          slider_varsSilent2$id_in,
          ~ shiny::isolate(input[[.x]])
        )
        vals_bioR <- purrr::map(
          slider_varsBioR2$id_in,
          ~ shiny::isolate(input[[.x]])
        )

        # Turn off all Scenario 1 locks (permanently — user re-enables if needed)
        lock1_ids <- c(
          paste0("lock1_", unique(Vars1$categoryID)),
          "lock_silent1",
          "lock_bioregion1"
        )
        purrr::walk(
          lock1_ids,
          ~ shinyWidgets::updateMaterialSwitch(session, .x, value = FALSE)
        )

        # Copy slider values: Scenario 2 -> Scenario 1
        purrr::walk2(Vars1$id_in, vals_main, function(id1, val) {
          if (!is.null(val)) shiny::updateSliderInput(session, id1, value = val)
        })
        purrr::walk2(
          slider_varsSilent1$id_in,
          vals_silent,
          function(id1, val) {
            if (!is.null(val)) {
              shiny::updateSliderInput(session, id1, value = val)
            }
          }
        )
        purrr::walk2(
          slider_varsBioR1$id_in,
          vals_bioR,
          function(id1, val) {
            if (!is.null(val)) {
              shiny::updateSliderInput(session, id1, value = val)
            }
          }
        )
      },
      ignoreInit = TRUE
    )

    # Copy all Scenario 1 targets to Scenario 2 (sli1_ -> sli2_).
    # Same pattern as copyFromScen2: capture values, turn off Scenario 2 locks,
    # then apply captured values.
    shiny::observeEvent(
      input$copyFromScen1,
      {
        # Capture source values before any updates fire
        vals_main <- purrr::map(Vars1$id_in, ~ shiny::isolate(input[[.x]]))
        vals_silent <- purrr::map(
          slider_varsSilent1$id_in,
          ~ shiny::isolate(input[[.x]])
        )
        vals_bioR <- purrr::map(
          slider_varsBioR1$id_in,
          ~ shiny::isolate(input[[.x]])
        )

        # Turn off all Scenario 2 locks (permanently — user re-enables if needed)
        lock2_ids <- c(
          paste0("lock2_", unique(Vars2$categoryID)),
          "lock_silent2",
          "lock_bioregion2"
        )
        purrr::walk(
          lock2_ids,
          ~ shinyWidgets::updateMaterialSwitch(session, .x, value = FALSE)
        )

        # Copy slider values: Scenario 1 -> Scenario 2
        purrr::walk2(Vars2$id_in, vals_main, function(id2, val) {
          if (!is.null(val)) shiny::updateSliderInput(session, id2, value = val)
        })
        purrr::walk2(
          slider_varsSilent2$id_in,
          vals_silent,
          function(id2, val) {
            if (!is.null(val)) {
              shiny::updateSliderInput(session, id2, value = val)
            }
          }
        )
        purrr::walk2(
          slider_varsBioR2$id_in,
          vals_bioR,
          function(id2, val) {
            if (!is.null(val)) {
              shiny::updateSliderInput(session, id2, value = val)
            }
          }
        )
      },
      ignoreInit = TRUE
    )

    # Get Target Data
    targetData1 <- shiny::reactive({
      targets <- fget_targets_expanded(input, name_check = "sli1_", Dict = Dict)
      return(targets)
    })

    targetData2 <- shiny::reactive({
      targets <- fget_targets_expanded(input, name_check = "sli2_", Dict = Dict)
      return(targets)
    })

    # Normalise climate inputs: NULL (when dropdown not rendered) or "" -> "NA"
    climVal1 <- shiny::reactive({
      clim <- input$climateid1 %||% "NA"
      if (clim == "") "NA" else clim
    })

    climVal2 <- shiny::reactive({
      clim <- input$climateid2 %||% "NA"
      if (clim == "") "NA" else clim
    })

    # Define Problems
    # bindEvent(input$analyse) freezes p1Data/p2Data to the inputs at click time,
    # matching solution1()/solution2() which are also bound to input$analyse.
    # Without this, a cost/climate change after clicking Analyse but before visiting
    # the Targets tab would cause targetPlotData to be computed with different inputs
    # than the solution was solved with.
    p1Data <- shiny::reactive({
      p1 <- fdefine_problem(
        targetData1(),
        raw_sf,
        options,
        input,
        clim_input = climVal1(),
        compare_id = "1"
      )
      return(p1)
    }) %>%
      shiny::bindEvent(input$analyse)

    p2Data <- shiny::reactive({
      p2 <- fdefine_problem(
        targetData2(),
        raw_sf,
        options,
        input,
        clim_input = climVal2(),
        compare_id = "2"
      )
      return(p2)
    }) %>%
      shiny::bindEvent(input$analyse)

    # Solve the problems and capture logs -------------------------------------------------------

    solution1 <- shiny::reactive({
      res <- fsolve_with_log(p1Data(), cost_id = input$costid1)
      solveLog1(res$log)
      return(res$solution)
    }) %>%
      shiny::bindEvent(input$analyse)

    solution2 <- shiny::reactive({
      res <- fsolve_with_log(p2Data(), cost_id = input$costid2)
      solveLog2(res$log)
      return(res$solution)
    }) %>%
      shiny::bindEvent(input$analyse)

    #### Comparison Plot ####

    ggr_comp <- shiny::reactive({
      area1 <- solution1() %>%
        dplyr::filter(.data$solution_1 == 1) %>%
        nrow()
      area2 <- solution2() %>%
        dplyr::filter(.data$solution_1 == 1) %>%
        nrow()

      area_change1 <- round(((area2 - area1) / nrow(solution1())) * 100)
      area_change2 <- round(((area2 - area1) / area1) * 100)

      if (area_change1 > 0) {
        txt_comb <- paste0(
          "Area 2 is ",
          area_change2,
          "% larger than Area 1\nand contains ",
          area_change1,
          "% more of the\nplanning region"
        )
      } else if (area_change1 < 0) {
        txt_comb <- paste0(
          "Area 2 is ",
          abs(area_change2),
          "% smaller than Area 1\nand contains ",
          abs(area_change1),
          "% less of the\nplanning region"
        )
      } else if (area_change1 == 0) {
        txt_comb <- paste0("Area 1 and Area 2 are the same size.")
      }

      spatialplanr::splnr_plot_comparison(
        solution1(),
        solution2(),
        base_size = options$base_size
      ) +
        ggplot2::annotate(
          geom = "label",
          label = txt_comb,
          x = Inf,
          y = Inf,
          fill = "NA",
          hjust = 1.0,
          vjust = 1,
          size = options$base_size / ggplot2::.pt,
          linewidth = 0,
          label.padding = ggplot2::unit(0.2, "lines")
        ) +
        spatialplanr::splnr_gg_add(
          Bndry = bndry,
          overlay = overlay,
          cropOverlay = solution1(),
          ggtheme = map_theme
        ) +
        ggplot2::theme(
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          )
        )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated when both solutions resolve, not on tab visit.
    # updateTabsetPanel() redirects to tab 1 before solution1()/solution2()
    # are evaluated, so observeEvent(input$tabs == 1) always fires too early.
    # Both solutions are bindEvent(input$analyse), so observing solution2()
    # (evaluated after solution1()) fires exactly once per analysis run.
    ggr_comp_cache <- shiny::reactiveVal(NULL)

    shiny::observeEvent(
      solution2(),
      {
        val <- tryCatch(ggr_comp(), error = function(e) NULL)
        if (!is.null(val)) ggr_comp_cache(val)
      },
      ignoreNULL = TRUE
    )

    output$gg_comp <- shiny::renderPlot(
      {
        ggr_comp()
      },
      bg = "transparent"
    )

    output$dlPlot1 <- fDownloadPlotServer(
      gg_reactive = ggr_comp,
      gg_prefix = "Compare",
      time_date_reactive = analysisTime
    )

    # Download comparison spatial data (GeoJSON) showing which areas are in which scenario
    output$dlSpatialComp <- shiny::downloadHandler(
      filename = function() {
        paste0("Comparison_Spatial_", analysisTime(), ".geojson")
      },
      content = function(file) {
        sol1 <- solution1()
        sol2 <- solution2()
        if (!inherits(sol1, "sf") || !inherits(sol2, "sf")) {
          shiny::showNotification(
            "Please run an analysis before downloading the spatial file.",
            type = "error",
            duration = 5
          )
          stop("No solutions available.")
        }

        sol1_selected <- sol1$solution_1 == 1
        sol2_selected <- sol2$solution_1 == 1

        comp_sf <- sol1
        comp_sf$comparison <- dplyr::case_when(
          sol1_selected & sol2_selected ~ "Both scenarios",
          sol1_selected & !sol2_selected ~ "Scenario 1 only",
          !sol1_selected & sol2_selected ~ "Scenario 2 only",
          TRUE ~ "Neither scenario"
        )

        comp_out <- comp_sf %>%
          dplyr::filter(.data$comparison != "Neither scenario") %>%
          dplyr::select("comparison") %>%
          sf::st_transform("EPSG:4326")

        sf::st_write(
          comp_out,
          file,
          driver = "GeoJSON",
          delete_dsn = TRUE,
          quiet = TRUE
        )
      }
    )

    #### Binary Solution Plot ####

    ggr_soln <- shiny::reactive({
      plot_soln1 <- fplot_solution_with_constraints(
        soln = solution1(),
        input = input,
        raw_sf = raw_sf,
        bndry = bndry,
        overlay = overlay,
        map_theme = map_theme,
        num = "1",
        Dict = Dict,
        base_size = options$base_size
      )

      plot_soln2 <- fplot_solution_with_constraints(
        soln = solution2(),
        input = input,
        raw_sf = raw_sf,
        bndry = bndry,
        overlay = overlay,
        map_theme = map_theme,
        num = "2",
        Dict = Dict,
        base_size = options$base_size
      )

      patchwork::wrap_plots(
        plot_soln1,
        plot_soln2,
        nrow = 1,
        guides = "collect"
      ) &
        ggplot2::theme(
          legend.position = "bottom",
          legend.direction = "horizontal",
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.box = "horizontal"
        ) &
        ggplot2::guides(
          fill = ggplot2::guide_legend(
            nrow = 2,
            byrow = TRUE,
            title.position = "top",
            title.hjust = 0.5
          ),
          colour = ggplot2::guide_legend(
            nrow = 2,
            byrow = TRUE,
            title.position = "top",
            title.hjust = 0.5
          ),
          linetype = ggplot2::guide_legend(
            nrow = 2,
            byrow = TRUE,
            title.position = "top",
            title.hjust = 0.5
          )
        )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated when both solutions resolve (same rationale as ggr_comp_cache).
    # Tab 2 is always shown after analysis, so the tab observer fires too early.
    ggr_soln_cache <- shiny::reactiveVal(NULL)

    shiny::observeEvent(
      solution2(),
      {
        val <- tryCatch(ggr_soln(), error = function(e) NULL)
        if (!is.null(val)) ggr_soln_cache(val)
      },
      ignoreNULL = TRUE
    )

    output$gg_soln <- shiny::renderPlot(
      {
        ggr_soln()
      },
      bg = "transparent"
    )

    output$hdr_soln1 <- shiny::renderText("Scenario 1") %>%
      shiny::bindEvent(input$analyse)

    output$hdr_soln2 <- shiny::renderText("Scenario 2") %>%
      shiny::bindEvent(input$analyse)

    output$txt_soln <- shiny::renderText({
      paste(
        "These plots shows the optimal planning scenario for the study area
          that meet the selected targets for the chosen features whilst
          minimising the cost. The categorical map displays, which of
          the planning units were selected as important for meeting
          the conservation targets (dark blue) and which were not selected (light blue)
          either due to not being in an area prioritized for the selected features or
          because they are within areas valuable and accessible for other uses."
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_soln1 <- shiny::renderText({
      soln_text1 <- fSolnText(input, solution1(), input$costid1)
      paste(c(soln_text1[[1]], soln_text1[[2]]), collapse = " ")
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_soln2 <- shiny::renderText({
      soln_text2 <- fSolnText(input, solution2(), input$costid2)
      paste(c(soln_text2[[1]], soln_text2[[2]]), collapse = " ")
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot2 <- fDownloadPlotServer(
      gg_reactive = ggr_soln,
      gg_prefix = "Solution",
      time_date_reactive = analysisTime
    )

    # Download spatial data for Scenario 1
    output$dlSpatial1 <- shiny::downloadHandler(
      filename = function() {
        paste0("Scenario1_Spatial_", analysisTime(), ".geojson")
      },
      content = function(file) fdownload_solution_geojson(solution1(), file)
    )

    # Download spatial data for Scenario 2
    output$dlSpatial2 <- shiny::downloadHandler(
      filename = function() {
        paste0("Scenario2_Spatial_", analysisTime(), ".geojson")
      },
      content = function(file) fdownload_solution_geojson(solution2(), file)
    )

    ## Target Plot -------------------------------------------------------------

    # Shared feature-representation data — expensive computation, cached by analysis run.
    # Both ggr_target and DataTabler consume these reactives so fget_feature_representation
    # is called at most once per scenario per analysis, regardless of tabs visited.
    targetPlotData1 <- shiny::reactive({
      fget_feature_representation(
        soln = solution1(),
        problem_data = p1Data(),
        targets = targetData1(),
        climate_id = climVal1(),
        options = options,
        Dict = Dict,
        climate_change = as.numeric(
          input$climate_change1 %||% options$climate_change
        )
      )
    }) %>%
      # cache = "session" scopes this to the current browser session only.
      # The default cache = "app" is shared across ALL concurrent users; keying
      # solely on input$analyse (a per-session click counter that restarts at 1
      # for every new session) can otherwise return another user's stale
      # feature-representation data for the same click count.
      shiny::bindCache(input$analyse, cache = "session")

    targetPlotData2 <- shiny::reactive({
      fget_feature_representation(
        soln = solution2(),
        problem_data = p2Data(),
        targets = targetData2(),
        climate_id = climVal2(),
        options = options,
        Dict = Dict,
        climate_change = as.numeric(
          input$climate_change2 %||% options$climate_change
        )
      )
    }) %>%
      # cache = "session" — see note above on targetPlotData1's bindCache().
      shiny::bindCache(input$analyse, cache = "session")

    # On-screen reactive — updates when analyse is clicked or sort changes.
    # Consumes targetPlotData1/2() so the expensive data step is not repeated.
    # Uses $main to exclude SilentFeature rows (shown separately in Details tab).
    ggr_target <- shiny::reactive({
      tpd1 <- targetPlotData1()
      tpd2 <- targetPlotData2()

      if (is.null(tpd1) || is.null(tpd2)) {
        return(NULL)
      }

      patchwork::wrap_plots(
        spatialplanr::splnr_plot_featureRep(
          tpd1$main,
          nr = 2,
          showTarget = TRUE,
          category = fget_category(Dict = Dict),
          renameFeatures = TRUE,
          namesToReplace = Dict,
          sort_by = input$checkSort,
          base_size = options$base_size
        ) +
          bar_theme +
          ggplot2::ggtitle("Scenario 1"),
        spatialplanr::splnr_plot_featureRep(
          tpd2$main,
          nr = 2,
          showTarget = TRUE,
          category = fget_category(Dict = Dict),
          renameFeatures = TRUE,
          namesToReplace = Dict,
          sort_by = input$checkSort,
          base_size = options$base_size
        ) +
          bar_theme +
          ggplot2::ggtitle("Scenario 2"),
        nrow = 1,
        guides = "collect"
      ) &
        ggplot2::theme(
          legend.position = "bottom",
          legend.direction = "horizontal",
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          )
        )
    }) %>%
      # cache = "session" — see note above on targetPlotData1's bindCache().
      shiny::bindCache(input$analyse, input$checkSort, cache = "session")

    # Cache for report — populated on tab visit using the already-memoised ggr_target().
    # The report uses whatever sort the user last selected (input$checkSort).
    # ggr_target() hits bindCache — no recomputation if already visited with
    # the current sort selection.
    ggr_target_cache <- fmake_tab_cache(ggr_target, tab_id = 3, input = input)

    output$gg_target <- shiny::renderPlot(
      {
        ggr_target()
      },
      bg = "transparent"
    )

    output$hdr_target <- shiny::renderText("Targets") %>%
      shiny::bindEvent(input$analyse)

    output$txt_target <- shiny::renderText({
      "Given the scenario for the spatial planning problem formulated with
      the chosen inputs, these plots show the proportion of
      suitable habitat/area of each of the important and representative
      conservation features that are included. The dashed line represents
      the set target for the features. Hollow bars with a black border indicate incidental
      protection of features which were not chosen in this analysis but have areal overlap with selected planning units."
    })

    output$dlPlot3 <- fDownloadPlotServer(
      gg_reactive = ggr_target,
      gg_prefix = "Target",
      time_date_reactive = analysisTime
    )
    ## Cost Plot -------------------------------------------------------------

    ggr_cost <- shiny::reactive({
      # Look up the human-readable name for each selected cost layer from the dictionary.
      cost_label1 <- Dict %>%
        dplyr::filter(.data$nameVariable == input$costid1) %>%
        dplyr::pull(.data$nameCommon)

      cost_label2 <- Dict %>%
        dplyr::filter(.data$nameVariable == input$costid2) %>%
        dplyr::pull(.data$nameCommon)

      gg_cost1 <- spatialplanr::splnr_plot_costOverlay(
        soln = solution1(),
        cost = NA,
        costName = input$costid1,
        legendTitle = cost_label1,
        plotTitle = "Solution overlaid with cost",
        base_size = options$base_size,
        costAlpha = options$cost_plot_alpha %||% 0.1,
        costLowColour = options$cost_plot_low_colour %||% "#fff5eb",
        costHighColour = options$cost_plot_high_colour %||% "#d94801",
        costLowerPercentile = options$cost_plot_lower_percentile %||% 0.05,
        costUpperPercentile = options$cost_plot_upper_percentile %||% 0.95
      ) +
        spatialplanr::splnr_gg_add(
          Bndry = bndry,
          overlay = overlay,
          cropOverlay = solution1(),
          ggtheme = map_theme
        ) +
        ggplot2::theme(
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          )
        )

      gg_cost2 <- spatialplanr::splnr_plot_costOverlay(
        soln = solution2(),
        cost = NA,
        costName = input$costid2,
        legendTitle = cost_label2,
        plotTitle = "Solution overlaid with cost",
        base_size = options$base_size,
        costAlpha = options$cost_plot_alpha %||% 0.1,
        costLowColour = options$cost_plot_low_colour %||% "#fff5eb",
        costHighColour = options$cost_plot_high_colour %||% "#d94801",
        costLowerPercentile = options$cost_plot_lower_percentile %||% 0.05,
        costUpperPercentile = options$cost_plot_upper_percentile %||% 0.95
      ) +
        spatialplanr::splnr_gg_add(
          Bndry = bndry,
          overlay = overlay,
          cropOverlay = solution2(),
          ggtheme = map_theme
        ) +
        ggplot2::theme(
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          )
        )

      patchwork::wrap_plots(
        gg_cost1 + ggplot2::ggtitle("Scenario 1"),
        gg_cost2 + ggplot2::ggtitle("Scenario 2"),
        nrow = 1,
        guides = "collect"
      ) &
        ggplot2::theme(
          legend.position = "bottom",
          legend.direction = "horizontal",
          plot.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          ),
          legend.background = ggplot2::element_rect(
            fill = "transparent",
            colour = NA
          )
        ) &
        ggplot2::guides(
          fill = ggplot2::guide_colourbar(
            barwidth = ggplot2::unit(20, "lines"),
            barheight = ggplot2::unit(1.5, "lines"),
            title.position = "top",
            title.hjust = 0.5
          )
        )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    ggr_cost_cache <- fmake_tab_cache(ggr_cost, tab_id = 4, input = input)

    output$gg_cost <- shiny::renderPlot(
      {
        ggr_cost()
      },
      bg = "transparent"
    )

    output$hdr_cost <- shiny::renderText(
      "The Cost Layer Overlaid with Selection"
    ) %>%
      shiny::bindEvent(input$analyse)

    output$txt_cost <- shiny::renderText({
      cost_txt1 <- Dict %>% dplyr::filter(.data$nameVariable == input$costid1)
      cost_txt2 <- Dict %>% dplyr::filter(.data$nameVariable == input$costid2)
      # Strip a leading "This cost" sentence if present, otherwise use justification as-is.
      # Falls back to a generic sentence when no justification text is available (NA or "").
      strip_cost_prefix <- function(just) {
        if (length(just) == 0 || is.na(just) || nchar(just) == 0) {
          return("no further detail is provided on this cost layer.")
        }
        stripped <- stringr::str_remove(just, "^This cost[^.]*\\.\\s*")
        if (is.na(stripped) || nchar(stripped) == 0) just else stripped
      }
      paste0(
        "To illustrate how the chosen cost influences the spatial plan, this plot shows the",
        " spatial plan (= scenario) overlaid with the cost of including a planning unit in a",
        " reserve. The cost used on the left is ",
        cost_txt1$nameCommon,
        " and ",
        strip_cost_prefix(cost_txt1$justification),
        " The cost on the right is ",
        cost_txt2$nameCommon,
        " and ",
        strip_cost_prefix(cost_txt2$justification)
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot4 <- fDownloadPlotServer(
      gg_reactive = ggr_cost,
      gg_prefix = "Cost",
      time_date_reactive = analysisTime
    )

    ## Climate Resilience Plot -------------------------------------------------

    ggr_clim <- shiny::reactive({
      fplot_climate_density(
        soln_list = list(solution1(), solution2()),
        climate_ids = c(input$climateid1, input$climateid2),
        solution_names = c("solution_1", "solution_1"),
        Dict = Dict,
        base_size = options$base_size
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    ggr_clim_cache <- fmake_tab_cache(ggr_clim, tab_id = 7, input = input)

    output$gg_clim <- shiny::renderPlot(
      {
        clim1 <- input$climateid1 %||% "NA"
        clim2 <- input$climateid2 %||% "NA"
        if (clim1 != "NA" || clim2 != "NA") ggr_clim()
      },
      bg = "transparent"
    )

    output$hdr_clim <- shiny::renderText({
      clim1 <- input$climateid1 %||% "NA"
      clim2 <- input$climateid2 %||% "NA"
      if (clim1 != "NA" || clim2 != "NA") paste("Climate Resilience")
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_clim <- shiny::renderText({
      clim1 <- input$climateid1 %||% "NA"
      clim2 <- input$climateid2 %||% "NA"
      if (clim1 != "NA" || clim2 != "NA") {
        paste(
          "Kernel density estimates for the climate-resilience metric. The metric comprises two components,
          both based on projected temperature in 2100 from a suite of Earth System Models under a high emission scenario:
          1. Exposure to climate change (amount of warming); 2. Climate velocity (the pace of isotherm movement).
          These two components are combined into a single climate-resilience metric so that higher values represent areas
          likely to warm less and where biodiversity is more likely to be retained. The prioritization preferentially places protected areas
          where there are higher values of the climate-resilience metric, whilst still meeting the biodiversity targets and
          minimising overlap with costly areas. The dark blue polygon represents the climate-resilience metric in planning units
          selected for protection. The light blue polygon represents the climate-resilience metric in areas not selected for protection. The median values of the climate-resilience metric for the two groups are represented by the vertical lines."
        )
      } else {
        paste("Climate-smart spatial planning option not selected.")
      }
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot7 <- fDownloadPlotServer(
      gg_reactive = ggr_clim,
      gg_prefix = "Climate",
      time_date_reactive = analysisTime
    )

    ## Details / Feature Summary Table -----------------------------------------

    DataTabler <- shiny::reactive({
      # Consume the shared targetPlotData reactives — fget_feature_representation
      # has already been called (and cached) by ggr_target; no duplicate work here.
      # Uses $main to exclude SilentFeature rows (shown separately in Details tab).
      tbl1 <- fformat_feature_table(targetPlotData1()$main, Dict, suffix = " 1")
      tbl2 <- fformat_feature_table(targetPlotData2()$main, Dict, suffix = " 2")

      if (is.null(tbl1) || is.null(tbl2)) {
        return(NULL)
      }

      dplyr::full_join(tbl1, tbl2, by = c("Category", "Feature"))
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    DataTabler_cache <- fmake_tab_cache(DataTabler, tab_id = 8, input = input)

    output$DataTable <- shiny::renderTable({
      DataTabler()
    }) %>%
      shiny::bindEvent(input$analyse)

    output$hdr_DetsData <- shiny::renderText("Feature Summary") %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot8 <- fDownloadPlotServer(
      gg_reactive = DataTabler,
      gg_prefix = "DataSummary",
      time_date_reactive = analysisTime,
      type = "table"
    )

    # Silent Feature section — only rendered when SilentFeature rows exist in either scenario.
    # Uses the $silent element of targetPlotData1/2() (already computed, no extra cost).
    # renderUI is used so the heading and table are both absent when there are
    # no SilentFeature rows (avoids an empty h2 appearing in the Details tab).
    output$silentSection <- shiny::renderUI({
      tpd1 <- targetPlotData1()
      tpd2 <- targetPlotData2()
      if (is.null(tpd1) || is.null(tpd2)) {
        return(NULL)
      }
      if (is.null(tpd1$silent) && is.null(tpd2$silent)) {
        return(NULL)
      }
      tbl1 <- fformat_feature_table(tpd1$silent, Dict, suffix = " 1")
      tbl2 <- fformat_feature_table(tpd2$silent, Dict, suffix = " 2")
      if (is.null(tbl1) && is.null(tbl2)) {
        return(NULL)
      }
      shiny::tagList(
        shiny::span(shiny::h2("Grouped Feature Details")),
        shiny::tableOutput(session$ns("SilentTable_inner"))
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    output$SilentTable_inner <- shiny::renderTable({
      tpd1 <- targetPlotData1()
      tpd2 <- targetPlotData2()
      if (is.null(tpd1) || is.null(tpd2)) {
        return(NULL)
      }
      if (is.null(tpd1$silent) && is.null(tpd2$silent)) {
        return(NULL)
      }
      tbl1 <- fformat_feature_table(tpd1$silent, Dict, suffix = " 1")
      tbl2 <- fformat_feature_table(tpd2$silent, Dict, suffix = " 2")
      if (is.null(tbl1) || is.null(tbl2)) {
        return(NULL)
      }
      dplyr::full_join(tbl1, tbl2, by = c("Category", "Feature"))
    }) %>%
      shiny::bindEvent(input$analyse)

    ## Log Tab -----------------------------------------------------------------
    # Render log text for Scenario 1
    output$logText1 <- shiny::renderText({
      solution1() # Trigger the solve

      log <- solveLog1()
      if (is.null(log) || length(log) == 0 || nchar(log) == 0) {
        "No logs yet. Click 'Run Analysis' to generate output."
      } else {
        log
      }
    })

    # Render log text for Scenario 2
    output$logText2 <- shiny::renderText({
      solution2() # Trigger the solve

      log <- solveLog2()
      if (is.null(log) || length(log) == 0 || nchar(log) == 0) {
        "No logs yet. Click 'Run Analysis' to generate output."
      } else {
        log
      }
    })

    output$txt_log_hint <- shiny::renderText({
      "This tab displays the problem setup and solve summary for each scenario. Switch between tabs to view logs for Scenario 1 and Scenario 2."
    })

    ## Explore Map Tab -----------------------------------------------------

    # Coast overlay: pre-transformed to WGS84 once at module init, mirroring
    # mod_2scenario.R / mod_4afeatures.R. NULL when show_coast_overlay is
    # FALSE or overlay is empty.
    coast_overlay_wgs84 <- if (
      isTRUE(options$show_coast_overlay) &&
        inherits(overlay, "sf") &&
        nrow(overlay) > 0
    ) {
      sf::st_make_valid(fprep_wgs84(overlay, options$antimeridian))
    } else {
      NULL
    }

    # Area-of-interest bounding box, computed once from raw_sf at module
    # init (mirrors mod_4afeatures.R's `bbox`). Used to frame the base map
    # correctly on first paint, instead of leaving it zoomed to the whole
    # world until comp_map_sf() is populated asynchronously after a solve.
    aoi_bbox <- sf::st_bbox(fprep_wgs84(raw_sf, options$antimeridian))

    # Store the combined, WGS84-transformed sf object (both scenarios' state)
    # for the Explore tab. Populated once both solutions resolve (see
    # observeEvent(solution2()) below), mirroring the ggr_comp_cache pattern.
    comp_map_sf <- shiny::reactiveVal(NULL)

    # Store panel content (click-to-inspect) as a reactiveVal, mirroring
    # mod_2scenario.R's panel_content pattern.
    explore_panel_content <- shiny::reactiveVal(NULL)

    # Default placeholder includes its own "Planning Unit" heading so there
    # is only ever a single heading in this panel: the click handler's
    # content (built below) replaces this entire output - including the
    # heading, now "Planning Unit #<id>" - rather than appending to it.
    output$exploreInfoPanelContent <- shiny::renderUI({
      content <- explore_panel_content()
      if (is.null(content)) {
        shiny::tagList(
          shiny::h4("Planning Unit", style = "margin-top: 0;"),
          shiny::p(
            "Click a planning unit on the map to see its status in each scenario.",
            style = "color: #666; font-style: italic;"
          )
        )
      } else {
        content
      }
    })

    # Build comp_map_sf once both solutions resolve. Mirrors the timing fix
    # used for ggr_comp_cache/ggr_soln_cache: updateTabsetPanel() redirects to
    # tab 1 before solution1()/solution2() are evaluated, so an
    # observeEvent(input$tabs == "11") would fire too early. Observing
    # solution2() (evaluated after solution1()) fires exactly once per
    # analysis run, after both solves complete.
    shiny::observeEvent(
      solution2(),
      {
        sol1 <- solution1()
        sol2 <- solution2()
        shiny::req(inherits(sol1, "sf"), inherits(sol2, "sf"))

        # fprep_wgs84() shifts longitudes to 0-360 when options$antimeridian
        # is TRUE, so dateline-crossing regions render compactly on the map.
        soln_wgs84 <- sol1 %>%
          dplyr::mutate(
            pu_id = dplyr::row_number(),
            solution_2 = sol2[["solution_1"]]
          ) %>%
          fprep_wgs84(options$antimeridian)

        # Compute per-scenario lock state from raw_sf constraint columns,
        # mirroring mod_2scenario.R's is_locked_in/is_locked_out pattern but
        # computed independently for each scenario (num = "1" / "2").
        LI1 <- get_lockIn(input, num = "1")
        LO1 <- get_lockOut(input, num = "1")
        LI2 <- get_lockIn(input, num = "2")
        LO2 <- get_lockOut(input, num = "2")

        raw_no_geom <- sf::st_drop_geometry(raw_sf)

        if (nrow(raw_no_geom) == nrow(soln_wgs84)) {
          soln_wgs84 <- soln_wgs84 %>%
            dplyr::mutate(
              is_locked_in1 = if (length(LI1) > 0) {
                rowSums(raw_no_geom[LI1], na.rm = TRUE) > 0
              } else {
                FALSE
              },
              is_locked_out1 = if (length(LO1) > 0) {
                rowSums(raw_no_geom[LO1], na.rm = TRUE) > 0
              } else {
                FALSE
              },
              is_locked_in2 = if (length(LI2) > 0) {
                rowSums(raw_no_geom[LI2], na.rm = TRUE) > 0
              } else {
                FALSE
              },
              is_locked_out2 = if (length(LO2) > 0) {
                rowSums(raw_no_geom[LO2], na.rm = TRUE) > 0
              } else {
                FALSE
              }
            )
        } else {
          # Fallback: no constraint colouring if row counts diverge
          soln_wgs84 <- soln_wgs84 %>%
            dplyr::mutate(
              is_locked_in1 = FALSE,
              is_locked_out1 = FALSE,
              is_locked_in2 = FALSE,
              is_locked_out2 = FALSE
            )
        }

        comp_map_sf(soln_wgs84)

        # Reset click-to-inspect state for the new analysis
        explore_panel_content(NULL)
      },
      ignoreNULL = TRUE
    )

    # Re-fit the map to the new solution's bounds once per analysis run.
    # Fires only when comp_map_sf() changes (i.e. once per "Run Analysis"
    # click, after both solves complete) -- NOT on Display Mode or scenario
    # checkbox toggles, which must preserve the user's current zoom/pan
    # (see render_explore_layer(), which no longer calls fitBounds()).
    shiny::observeEvent(
      comp_map_sf(),
      {
        soln_wgs84 <- comp_map_sf()
        shiny::req(soln_wgs84)
        bbox <- sf::st_bbox(soln_wgs84)
        leaflet::leafletProxy("leaflet_map_explore", session = session) %>%
          leaflet::fitBounds(
            lng1 = as.numeric(bbox["xmin"]),
            lat1 = as.numeric(bbox["ymin"]),
            lng2 = as.numeric(bbox["xmax"]),
            lat2 = as.numeric(bbox["ymax"])
          )
      },
      ignoreNULL = TRUE
    )

    # Base map, created once (empty tiles only, framed to the AOI bbox so
    # the first paint is not zoomed to the whole world). The WebGL layer is
    # added separately via leafletProxy in render_explore_layer() below, so
    # it can be restored on every tab visit without recreating the base map
    # (which would wipe the GL layer). Mirrors mod_2scenario.R's
    # leaflet_map pattern, plus mod_4afeatures.R's initial fitBounds().
    #
    # The default top-left zoom control is suppressed at map-creation time
    # (zoomControl = FALSE) and a single replacement is added at bottom-left
    # via onRender() - without suppressing the default first, both would be
    # shown simultaneously (one top-left, one bottom-left).
    output$leaflet_map_explore <- leaflet::renderLeaflet({
      leaflet::leaflet(
        options = leaflet::leafletOptions(zoomControl = FALSE)
      ) %>%
        leaflet::addProviderTiles(
          options$leaflet_provider %||% "Esri.WorldGrayCanvas"
        ) %>%
        leaflet::fitBounds(
          lng1 = as.numeric(aoi_bbox["xmin"]),
          lat1 = as.numeric(aoi_bbox["ymin"]),
          lng2 = as.numeric(aoi_bbox["xmax"]),
          lat2 = as.numeric(aoi_bbox["ymax"])
        ) %>%
        htmlwidgets::onRender(
          "function(el, x) {
            L.control.zoom({ position: 'bottomleft' }).addTo(this);
          }"
        )
    })

    # Show/hide the Scenario-mode checkboxes depending on the selected mode.
    shiny::observeEvent(input$exploreMode, {
      if (identical(input$exploreMode, "scenario")) {
        shinyjs::show(id = "exploreScenarioToggles")
      } else {
        shinyjs::hide(id = "exploreScenarioToggles")
      }
    })

    # render_explore_layer(): builds and renders the WebGL layer(s) + legend
    # for the currently selected mode. Encapsulated so it can be called both
    # from the tab-visit/mode-change observer below and (if needed) from
    # future callers, without duplicating logic.
    render_explore_layer <- function(mode, show_scen1, show_scen2) {
      soln_wgs84 <- comp_map_sf()
      if (is.null(soln_wgs84)) {
        return()
      }

      # NOTE: deliberately no fitBounds() here. This function re-runs on
      # every Display Mode / scenario checkbox toggle; calling fitBounds()
      # here would reset the user's zoom/pan on every toggle. Bounds are
      # fitted exactly once per new analysis run, by a dedicated
      # observeEvent(comp_map_sf(), ...) above.
      base_proxy <- leaflet::leafletProxy(
        "leaflet_map_explore",
        session = session
      ) %>%
        leafgl::clearGlLayers() %>%
        leaflet::clearControls() %>%
        leaflet::clearGroup("highlight")

      if (identical(mode, "compare")) {
        # --- Compare mode: added / removed / selected-in-both -------------
        # Blue = added (Scenario 2 only), Red = removed (Scenario 1 only),
        # Grey = selected in both. Unselected-in-both cells are omitted
        # entirely (not drawn), matching every other plot in the app.
        pu_colour <- dplyr::case_when(
          soln_wgs84$solution_1 == 1 & soln_wgs84$solution_2 == 1 ~ "#808080",
          soln_wgs84$solution_1 == 0 & soln_wgs84$solution_2 == 1 ~ "#1f77b4",
          soln_wgs84$solution_1 == 1 & soln_wgs84$solution_2 == 0 ~ "#d62728",
          TRUE ~ NA_character_
        )

        keep <- !is.na(pu_colour)
        plot_data <- soln_wgs84[keep, , drop = FALSE]
        plot_colour <- pu_colour[keep]

        legend_colours <- character(0)
        legend_labels <- character(0)
        if (any(plot_colour == "#808080")) {
          legend_colours <- c(legend_colours, "#808080")
          legend_labels <- c(legend_labels, "Selected in Both")
        }
        if (any(plot_colour == "#1f77b4")) {
          legend_colours <- c(legend_colours, "#1f77b4")
          legend_labels <- c(legend_labels, "Added (Scenario 2 only)")
        }
        if (any(plot_colour == "#d62728")) {
          legend_colours <- c(legend_colours, "#d62728")
          legend_labels <- c(legend_labels, "Removed (Scenario 1 only)")
        }

        shinyjs::delay(0, {
          map_proxy <- if (nrow(plot_data) > 0) {
            fill_rgb <- t(col2rgb(plot_colour)) / 255
            base_proxy %>%
              leafgl::addGlPolygons(
                data = plot_data,
                layerId = ~pu_id,
                fillColor = fill_rgb,
                fillOpacity = 0.7,
                stroke = TRUE,
                group = "compare_polygons",
                digits = 5
              )
          } else {
            base_proxy
          }

          if (length(legend_colours) > 0) {
            map_proxy <- map_proxy %>%
              leaflet::addLegend(
                position = "bottomleft",
                colors = legend_colours,
                labels = legend_labels,
                title = "Comparison",
                opacity = 0.7
              )
          }

          fadd_coast_overlay(map_proxy, coast_overlay_wgs84, options)
        })
      } else {
        # --- Scenario mode: both scenarios' full 4-colour scheme ----------
        # Each scenario is split into two addGlPolygons() calls sharing the
        # same group= so clearGlLayers() removes both: one for
        # selected/locked-in/locked-out rows at fillOpacity 0.5, one for
        # not-selected rows at fillOpacity 0.15 (very transparent), so
        # overlaps between scenarios remain visually distinguishable.
        add_scenario_layer <- function(
          proxy,
          solution_col,
          locked_in_col,
          locked_out_col,
          colour_selected,
          colour_locked_in,
          colour_locked_out,
          colour_unselected,
          group
        ) {
          cat_colour <- dplyr::case_when(
            soln_wgs84[[locked_out_col]] ~ colour_locked_out,
            soln_wgs84[[locked_in_col]] ~ colour_locked_in,
            soln_wgs84[[solution_col]] == 1 ~ colour_selected,
            TRUE ~ colour_unselected
          )

          is_unselected <- cat_colour == colour_unselected

          proxy_out <- proxy
          if (any(!is_unselected)) {
            main_data <- soln_wgs84[!is_unselected, , drop = FALSE]
            main_rgb <- t(col2rgb(cat_colour[!is_unselected])) / 255
            proxy_out <- proxy_out %>%
              leafgl::addGlPolygons(
                data = main_data,
                fillColor = main_rgb,
                fillOpacity = 0.5,
                stroke = TRUE,
                group = group,
                digits = 5
              )
          }
          if (any(is_unselected)) {
            grey_data <- soln_wgs84[is_unselected, , drop = FALSE]
            grey_rgb <- t(col2rgb(cat_colour[is_unselected])) / 255
            proxy_out <- proxy_out %>%
              leafgl::addGlPolygons(
                data = grey_data,
                fillColor = grey_rgb,
                fillOpacity = 0.15,
                stroke = TRUE,
                group = group,
                digits = 5
              )
          }

          list(
            proxy = proxy_out,
            has_locked_in = any(soln_wgs84[[locked_in_col]]),
            has_locked_out = any(soln_wgs84[[locked_out_col]])
          )
        }

        shinyjs::delay(0, {
          map_proxy <- base_proxy
          legend_colours <- character(0)
          legend_labels <- character(0)

          if (isTRUE(show_scen1)) {
            res1 <- add_scenario_layer(
              map_proxy,
              solution_col = "solution_1",
              locked_in_col = "is_locked_in1",
              locked_out_col = "is_locked_out1",
              colour_selected = "#7fc97f",
              colour_locked_in = "#1f77b4",
              colour_locked_out = "#d62728",
              colour_unselected = "#a8a8a8",
              group = "scen1_polygons"
            )
            map_proxy <- res1$proxy
            legend_colours <- c(legend_colours, "#7fc97f")
            legend_labels <- c(legend_labels, "Scenario 1: Selected")
            if (res1$has_locked_in) {
              legend_colours <- c(legend_colours, "#1f77b4")
              legend_labels <- c(legend_labels, "Scenario 1: Locked In")
            }
            if (res1$has_locked_out) {
              legend_colours <- c(legend_colours, "#d62728")
              legend_labels <- c(legend_labels, "Scenario 1: Locked Out")
            }
          }

          if (isTRUE(show_scen2)) {
            res2 <- add_scenario_layer(
              map_proxy,
              solution_col = "solution_2",
              locked_in_col = "is_locked_in2",
              locked_out_col = "is_locked_out2",
              colour_selected = "#00441b",
              colour_locked_in = "#6baed6",
              colour_locked_out = "#fb6a4a",
              colour_unselected = "#a8a8a8",
              group = "scen2_polygons"
            )
            map_proxy <- res2$proxy
            legend_colours <- c(legend_colours, "#00441b")
            legend_labels <- c(legend_labels, "Scenario 2: Selected")
            if (res2$has_locked_in) {
              legend_colours <- c(legend_colours, "#6baed6")
              legend_labels <- c(legend_labels, "Scenario 2: Locked In")
            }
            if (res2$has_locked_out) {
              legend_colours <- c(legend_colours, "#fb6a4a")
              legend_labels <- c(legend_labels, "Scenario 2: Locked Out")
            }
          }

          if (length(legend_colours) > 0) {
            map_proxy <- map_proxy %>%
              leaflet::addLegend(
                position = "bottomleft",
                colors = legend_colours,
                labels = legend_labels,
                title = "Scenario",
                opacity = 0.7
              )
          }

          fadd_coast_overlay(map_proxy, coast_overlay_wgs84, options)
        })
      }
    }

    # Observer: re-render the Explore layer whenever the Explore sub-tab
    # becomes active (and the Comparison navbar tab is visible), or whenever
    # the mode/checkbox selection changes while already on the Explore tab.
    # Mirrors mod_2scenario.R's WebGL re-add observer, extended to include
    # the mode/checkbox reactives in the trigger list.
    shiny::observeEvent(
      list(
        input$tabs,
        tab_visible(),
        input$exploreMode,
        input$showScen1,
        input$showScen2
      ),
      {
        if (!isTRUE(tab_visible()) || !identical(input$tabs, "11")) {
          return()
        }
        render_explore_layer(
          mode = input$exploreMode %||% "compare",
          show_scen1 = input$showScen1 %||% TRUE,
          show_scen2 = input$showScen2 %||% TRUE
        )
      }
    )

    # Click-to-inspect popup: shows planning unit ID, selection status in
    # each scenario, cost values, and a feature list grouped by category
    # (mirroring mod_2scenario.R's click handler). Feature presence is
    # scenario-independent (only selection/targets differ between the two
    # scenarios), so a single shared list is shown rather than duplicating
    # it per scenario.
    shiny::observeEvent(
      input$leaflet_map_explore_glify_click,
      {
        tryCatch(
          {
            click <- input$leaflet_map_explore_glify_click
            if (is.null(click) || is.null(click$id)) {
              return()
            }

            soln_sf <- shiny::isolate(comp_map_sf())
            if (is.null(soln_sf)) {
              return()
            }

            # Compare mode filters rows before rendering, so the clicked
            # layerId is only meaningful there; in Scenario mode, polygons
            # are rendered without layerId (two scenarios share the map), so
            # this handler only fires usefully in Compare mode. Still guard
            # defensively against a missing match.
            pu_idx <- which(soln_sf$pu_id == click$id)
            if (length(pu_idx) == 0) {
              return()
            }

            pu_row <- sf::st_drop_geometry(soln_sf[pu_idx[1], , drop = FALSE])
            pu_id <- pu_row$pu_id

            sel1 <- isTRUE(as.logical(pu_row[["solution_1"]]) == TRUE)
            sel2 <- isTRUE(as.logical(pu_row[["solution_2"]]) == TRUE)

            cost_col1 <- shiny::isolate(input$costid1)
            cost_col2 <- shiny::isolate(input$costid2)

            get_cost_name <- function(cost_col) {
              if (is.null(cost_col) || cost_col == "Cost_None") {
                return("Cost")
              }
              info <- Dict[
                Dict$nameVariable == cost_col,
                "nameCommon",
                drop = TRUE
              ]
              if (length(info) > 0) info[1] else cost_col
            }

            get_cost_value <- function(cost_col) {
              if (
                is.null(cost_col) ||
                  !(cost_col %in% names(pu_row))
              ) {
                return(NA)
              }
              round(as.numeric(pu_row[[cost_col]]), 2)
            }

            cost_value1 <- get_cost_value(cost_col1)
            cost_value2 <- get_cost_value(cost_col2)

            # Feature list: union of both scenarios' target feature lists
            # (features physically present in a PU don't depend on which
            # scenario selected them), filtered to columns present in
            # pu_row with value == 1, then grouped by category from Dict —
            # same pattern as mod_2scenario.R's click handler.
            target_features <- union(
              shiny::isolate(targetData1()$feature),
              shiny::isolate(targetData2()$feature)
            )
            available_features <- intersect(target_features, names(pu_row))
            features_present <- available_features[
              vapply(
                available_features,
                function(feat) {
                  val <- pu_row[[feat]]
                  !is.na(val) && as.numeric(val) == 1
                },
                logical(1)
              )
            ]
            feature_info <- Dict[
              Dict$nameVariable %in% features_present,
              c("nameVariable", "nameCommon", "category"),
              drop = FALSE
            ]

            # Update highlight (clears any previous highlight polygon first)
            proxy <- leaflet::leafletProxy(
              "leaflet_map_explore",
              session = session
            ) %>%
              leaflet::clearGroup("highlight")

            proxy %>%
              leaflet::addPolygons(
                data = soln_sf[pu_idx[1], , drop = FALSE],
                layerId = paste0("highlight_", pu_id),
                fillColor = "yellow",
                fillOpacity = 0.5,
                color = "#FF6600",
                weight = 3,
                group = "highlight"
              )

            new_content <- shiny::tagList(
              shiny::h4(paste0("Planning Unit #", pu_id)),
              shiny::hr(style = "margin: 5px 0;"),
              shiny::p(
                shiny::strong("Scenario 1: "),
                if (sel1) "Selected" else "Not selected",
                style = "margin-bottom: 2px;"
              ),
              shiny::p(
                shiny::strong("Scenario 2: "),
                if (sel2) "Selected" else "Not selected",
                style = "margin-bottom: 8px;"
              ),
              shiny::hr(style = "margin: 5px 0;"),
              shiny::h5("Cost"),
              shiny::p(
                shiny::strong(paste0(
                  get_cost_name(cost_col1),
                  " (Scenario 1): "
                )),
                if (is.na(cost_value1)) {
                  "N/A"
                } else {
                  format(cost_value1, big.mark = ",")
                },
                style = "margin-bottom: 2px;"
              ),
              shiny::p(
                shiny::strong(paste0(
                  get_cost_name(cost_col2),
                  " (Scenario 2): "
                )),
                if (is.na(cost_value2)) {
                  "N/A"
                } else {
                  format(cost_value2, big.mark = ",")
                },
                style = "margin-bottom: 2px;"
              ),
              shiny::hr(style = "margin: 5px 0;"),
              shiny::h5("Feature List"),
              if (nrow(feature_info) == 0) {
                shiny::p(
                  "No features with targets found in this planning unit.",
                  style = "color: #666; font-style: italic;"
                )
              } else {
                categories <- unique(feature_info$category)
                lapply(categories, function(cat) {
                  feats <- feature_info$nameCommon[
                    feature_info$category == cat
                  ]
                  shiny::tagList(
                    shiny::p(shiny::strong(cat), style = "margin-bottom: 2px;"),
                    shiny::p(
                      paste(feats, collapse = ", "),
                      style = "margin-left: 10px; margin-top: 0; margin-bottom: 8px;"
                    )
                  )
                })
              }
            )

            explore_panel_content(new_content)
          },
          error = function(e) {
            message("Explore map click handler error: ", e$message)
          }
        )
      },
      ignoreInit = TRUE,
      ignoreNULL = TRUE
    )

    ## Report Generation -------------------------------------------------------
    # Registered once at module init; content function is lazy (only called on download click).
    # Reads from per-tab caches populated when the user visits each tab.
    output$downloadReportCompare <- shiny::downloadHandler(
      filename = function() {
        paste0("Comparison_Report_", analysisTime(), ".html")
      },
      content = function(file) {
        ts <- analysisTime()

        # Use tab-visit caches where available; fall back to evaluating the reactive
        frender_report(
          file = file,
          output = output,
          template_name = "report_compare.qmd",
          notification_id = "report_progress_compare",
          notification_msg = "Generating comparison report... This may take a moment. Do not click anything or navigate away from this page while you wait.",
          tmp_dir_prefix = "qrender_compare_",
          plots = list(
            comp = ggr_comp_cache() %||%
              tryCatch(ggr_comp(), error = function(e) NULL),
            soln = ggr_soln_cache() %||%
              tryCatch(ggr_soln(), error = function(e) NULL),
            target = ggr_target_cache() %||%
              tryCatch(ggr_target(), error = function(e) NULL),
            cost = ggr_cost_cache() %||%
              tryCatch(ggr_cost(), error = function(e) NULL),
            climate = ggr_clim_cache() %||%
              tryCatch(ggr_clim(), error = function(e) NULL)
          ),
          tables = list(
            details = DataTabler_cache() %||%
              tryCatch(DataTabler(), error = function(e) NULL)
          ),
          params = list(
            solver_log1 = tryCatch(
              paste0(solveLog1(), collapse = "\n"),
              error = function(e) ""
            ),
            solver_log2 = tryCatch(
              paste0(solveLog2(), collapse = "\n"),
              error = function(e) ""
            ),
            cost_id1 = input$costid1,
            cost_id2 = input$costid2,
            climate_id1 = input$climateid1,
            climate_id2 = input$climateid2,
            timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S")
          ),
          ts = ts
        )
      }
    )
  }) # end moduleServer
} # end mod_3compare_server

## To be copied in the UI
# mod_3compare_ui("3compare_ui_1")

## To be copied in the server
# mod_3compare_server("3compare_1")
