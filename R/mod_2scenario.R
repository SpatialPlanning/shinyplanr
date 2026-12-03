#' 2scenario UI Function
#'
#' @description A shiny Module.
#'
#' @param id,input,output,session Internal parameters for {shiny}.
#'
#' @noRd
#'
#' @importFrom grDevices col2rgb
#' @importFrom rlang .data
mod_2scenario_ui <- function(id, cfg) {
  # Extract config locals
  Dict <- cfg$Dict
  options <- cfg$options
  sidebar <- cfg$sidebar$scenario

  ns <- shiny::NS(id)

  # Multi-objective mode: validate N defensively (also checked in
  # validate_shinyplanr_data()). Cap of 3 -- see plans/multi-objective-optimisation.md.
  moo_on <- isTRUE(options$include_moo)
  if (moo_on) {
    n_moo <- options$moo_n_problems
    if (
      !is.numeric(n_moo) ||
        length(n_moo) != 1 ||
        is.na(n_moo) ||
        n_moo != round(n_moo) ||
        n_moo < 2 ||
        n_moo > 3
    ) {
      stop(
        "options$moo_n_problems must be a single whole number, 2 or 3 ",
        "when options$include_moo is TRUE.",
        call. = FALSE
      )
    }
  }

  # The Run Analysis button is identical in both layouts and visible on all
  # sidebar tabs (fixedPanel).
  run_button <- shiny::fixedPanel(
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
  )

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
  # (e.g. sidebar$slider_vars -> slider_vars, sidebar$check_lockIn -> check_lockIn, etc.).

  slider_vars <- slider_varsBioR <- slider_varsSilent <- check_lockIn <- check_lockOut <- NULL

  rlang::env_bind(environment(), !!!sidebar)

  # The single-objective sidebar body (identical to the layout used when
  # include_moo is FALSE). When include_moo is TRUE it is wrapped in a div that
  # the server shows/hides with the mode toggle.
  single_body <- shiny::tagList(
    shiny::h2("1. Select Feature Targets"),
    shiny::actionButton(
      ns("resetSlider"),
      "Reset All Features",
      width = "100%",
      class = "btn btn-outline-primary",
      style = "display: block; margin-left: auto; margin-right: auto; padding:4px; font-size:120%"
    ),
    shiny::hr(style = "border-top: 1px solid #000000;"),
    fcustom_sliderCategory(
      slider_vars,
      labelNum = 1,
      byCategory = FALSE,
      lock_prefix = "lock_"
    ),
    shinyjs::hidden(div(
      id = ns("switchSilentFeatures"),
      # Hidden by default; shown by the server only when SilentFeature rows
      # exist in Dict (see utils_server.R fapply_ui_switches()). Each slider
      # represents one category; the individual layers are never shown in the UI
      # but all receive the same target value when the prioritisation runs.
      shiny::h3(paste0(
        "1.",
        length(unique(slider_vars$category)) + 1,
        " Grouped Features"
      )),
      shinyWidgets::materialSwitch(
        inputId = ns("lock_silent"),
        label = "Lock targets",
        value = FALSE,
        status = "primary"
      ),
      fcustom_sliderCategory(
        slider_varsSilent,
        labelNum = 1,
        byCategory = TRUE
      ),
    )),
    shinyjs::hidden(div(
      id = ns("switchBioregions"),
      # Hidden by default; shown by the server only when options$include_bioregion
      # is TRUE (see utils_server.R fapply_ui_switches()). No UI-level conditional
      # is needed because shinyjs::hidden() already prevents rendering until shown.
      shiny::h3(paste0(
        "1.",
        length(unique(slider_vars$category)) +
          length(unique(slider_varsSilent$category)) +
          1,
        " Bioregions"
      )),
      shinyWidgets::materialSwitch(
        inputId = ns("lock_bioregion"),
        label = "Lock targets",
        value = FALSE,
        status = "primary"
      ),
      fcustom_sliderCategory(
        slider_varsBioR,
        labelNum = 1,
        byCategory = TRUE
      ),
    )),
    shiny::hr(style = "border-top: 1px solid #000000;"),
    shiny::h2("2. Select Cost Layer"),
    create_fancy_dropdown(
      id,
      "costid",
      Dict %>%
        dplyr::filter(.data$type == "Cost")
    ),

    # Define Objective Function -----
    # (the live visible_objectiveOptions version is rendered last, after
    # Constraints -- see below)

    if (!isTRUE(options$visible_objectiveOptions)) {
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
        shiny::numericInput(
          inputId = ns("budget"),
          label = NULL,
          value = 30,
          min = 0,
          max = 100,
          width = "50%"
        )
      ))
    },
    shinyjs::hidden(div(
      id = ns("switchBoundaryPenalty"),
      shiny::h4("Boundary Penalty"),
      shiny::p("The boundary penalty tries to......"),
      shiny::numericInput(
        inputId = ns("boundaryPenalty"),
        label = NULL,
        value = 100,
        min = 0,
        max = 1000,
      )
    )),
    if (isTRUE(options$include_climateChange)) {
      div(
        shiny::h2("3. Climate-smart"),
        shiny::p("Should the spatial plan be made climate-smart?"),
        shiny::p(
          "NOTE: This will slow down the analysis significantly. Be patient."
        ),
        create_fancy_dropdown(
          id = id,
          id_in = "climateid",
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
          fclimate_options_ui(id = id, options = options, suffix = "")
        }
      )
    },
    shinyjs::hidden(div(
      id = ns("switchConstraints"),
      shiny::h2(paste0(LI_num, ". Constraints")),
      shiny::p(
        "You can also lock-in or lock-out some pre-defined areas to ensure they are either specifically included (lock-in) or excluded (lock-out) from the protected area. Planning Units outside these areas will be selected if needed to meet the targets."
      ),
      if (nrow(check_lockIn) > 0) {
        shiny::h3(paste0(LI_num, ".1 Locked-In Areas"))
      },
      fcustom_checkCategory(check_lockIn),
      if (nrow(check_lockOut) > 0) {
        shiny::h3(paste0(LI_num, ".2 Locked-Out Areas"))
      },
      fcustom_checkCategory(check_lockOut),
    )),
    if (isTRUE(options$visible_objectiveOptions)) {
      # Live objective dropdown + dynamic budget (replaces the static div).
      div(
        shiny::h2(paste0(obj_num, ". Objective Function")),
        fobjective_options_ui(id = id, options = options, suffix = "")
      )
    }
  )

  # shiny::tagList(
  # shiny::fluidPage(
  # actionLink("sidebar_button","",icon = icon("bars")
  shiny::sidebarLayout(
    if (moo_on) {
      # include_moo = TRUE: a Single / Multiple objective toggle on top, then
      # BOTH sidebars. The single one is shown by default; the multi-objective
      # one (one tab per problem plus a MOO Settings tab with the shared
      # constraints) starts hidden and the server swaps them on the toggle.
      # Built with purrr::map() over seq_len(N) so a future dynamic N only
      # changes the N source.
      shiny::sidebarPanel(
        width = 4,
        fmoo_mode_toggle_ui(id),
        shiny::div(id = ns("sidebarSingle"), single_body),
        shinyjs::hidden(shiny::div(
          id = ns("sidebarMoo"),
          # moo-problem-nav (shinyplanr.css) spaces the pills away from the
          # toggle above and draws a rule between them and the sections below.
          shiny::div(
            class = "moo-problem-nav",
            shiny::div(class = "moo-problem-nav-label", "Problems"),
            do.call(
              shiny::tabsetPanel,
              c(
                list(id = ns("moo_tabs"), type = "pills"),
                purrr::map(
                  seq_len(options$moo_n_problems),
                  \(i) fmoo_problem_tab_ui(id, Dict, options, i)
                ),
                list(fmoo_settings_tab_ui(
                  id,
                  Dict,
                  options,
                  N = options$moo_n_problems
                ))
              )
            )
          )
        )),
        shiny::br(), # Leave space for analysis button at bottom
        shiny::br(), # Leave space for analysis button at bottom
        run_button
      )
    } else {
      shiny::sidebarPanel(
        width = 4,
        single_body,
        shiny::br(), # Leave space for analysis button at bottom
        shiny::br(), # Leave space for analysis button at bottom
        run_button
      )
    },
    shiny::mainPanel(
      tabsetPanel(
        id = ns("tabs"),
        type = "pills",
        tabPanel(
          "Scenario",
          value = "1",
          shiny::fixedPanel(
            style = "z-index:100", # To force the buttons above all plots.
            shiny::div(
              style = "display:flex; gap:10px; justify-content:flex-end; align-items:center;",
              shiny::downloadButton(
                ns("dlSpatial1"),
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
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_soln")))),
          shiny::textOutput(ns("txt_soln")),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_soln"),
            height = "700px"
          ))
        ),
        tabPanel(
          "Explore",
          value = 4,
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_map")))),
          shiny::textOutput(ns("txt_map")),
          shiny::br(),
          shiny::div(
            style = "position: relative;",
            shinycssloaders::withSpinner(
              leaflet::leafletOutput(ns("leaflet_map"), height = "650px")
            ),
            shiny::absolutePanel(
              id = ns("featurePanel"),
              class = "panel panel-default",
              fixed = FALSE,
              draggable = TRUE,
              top = "5%",
              right = "10px",
              width = "250px",
              style = "background-color: rgba(255, 255, 255, 0.9); padding: 10px; border-radius: 5px; max-height: 600px; overflow-y: auto; z-index: 1000;",
              shiny::uiOutput(ns("featurePanelContent"))
            )
          )
        ),
        tabPanel(
          "Targets",
          value = 2,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.
            shiny::downloadButton(
              ns("dlPlot2"),
              "Download Plot",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_target")))),
          shiny::textOutput(ns("txt_target")),
          shiny::br(),
          shiny::selectInput(
            inputId = ns("checkSort"),
            label = "Sort plot by:",
            choices = c(
              "Category" = "category",
              "Target" = "target",
              "Representation" = "representation",
              "Difference from Target" = "difference"
            ),
            selected = "category",
            multiple = FALSE
          ),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_targetPlot"),
            height = "600px"
          ))
        ),
        tabPanel(
          "Cost",
          value = 3,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.
            shiny::downloadButton(
              ns("dlPlot3"),
              "Download Plot",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_cost")))),
          shiny::textOutput(ns("txt_cost")),
          shinycssloaders::withSpinner(shiny::plotOutput(
            ns("gg_cost"),
            height = "700px"
          ))
        ),
        tabPanel(
          "Climate",
          value = 6,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.
            shiny::downloadButton(
              ns("dlPlot6"),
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
            height = "700px"
          ))
        ),
        tabPanel(
          "Ecosystem Services",
          value = 5,
          shiny::htmlOutput(ns("txt_ess")),
          shinycssloaders::withSpinner(reactable::reactableOutput(ns(
            "soln_ess"
          )))
        ),
        tabPanel(
          "Details",
          value = 7,
          shiny::fixedPanel(
            style = "z-index:100", # To force the button above all plots.=
            shiny::downloadButton(
              ns("dlPlot7"),
              "Download Table",
              style = "float: right; padding:4px; font-size:120%"
            ),
            right = "1%",
            bottom = "1%",
            left = "34%"
          ),
          shiny::span(shiny::h2(shiny::textOutput(ns("hdr_DetsData")))),
          shiny::tableOutput(ns("DataTable")),
          shiny::uiOutput(ns("silentSection"))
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
            shiny::tags$li("Solution map with constraints"),
            shiny::tags$li("Target achievement chart"),
            shiny::tags$li("Cost analysis visualization"),
            shiny::tags$li("Climate resilience analysis (if enabled)"),
            shiny::tags$li(shiny::tagList(shiny::em("prioritizr"), " log")),
          ),
          shiny::br(),
          shiny::downloadButton(
            ns("dlReport"),
            "Download Report",
            style = "padding:4px; font-size:120%"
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
          value = 8,
          shiny::span(shiny::h2("Solver Log")),
          shiny::textOutput(ns("txt_log_hint")),
          shinycssloaders::withSpinner(
            shiny::verbatimTextOutput(ns("logText"), placeholder = TRUE)
          )
        )
      )
    )
  )
  # ) # taglist end
}

#' 2scenario Server Functions
#'
#' @param tab_visible A reactive that returns \code{TRUE} when the Scenario
#'   tab is the active top-level navbar tab, and \code{FALSE} otherwise.
#'   Passed from \code{app_server.R} as
#'   \code{reactive(input$navbar == "Scenario")}.  Used alongside
#'   \code{input$tabs} to re-add the WebGL layer on the Explore sub-tab
#'   whenever the user returns to the Scenario navbar tab after visiting
#'   another top-level tab.
#'
#' @noRd
mod_2scenario_server <- function(id, cfg, tab_visible) {
  # Extract config locals
  Dict <- cfg$Dict
  options <- cfg$options
  raw_sf <- cfg$raw_sf
  bndry <- cfg$bndry
  overlay <- cfg$overlay
  coast_overlay_wgs84 <- if (
    isTRUE(options$show_coast_overlay) &&
      inherits(overlay, "sf") &&
      nrow(overlay) > 0
  ) {
    # st_make_valid() corrects ring winding order after projection transform.
    # Some projected CRS (e.g. EPSG:8859 Equal Earth) produce CW exterior rings
    # after st_transform() to WGS84, which leaflet's SVG renderer interprets as
    # holes — filling the ocean black instead of the island polygons.
    # st_make_valid() enforces CCW exterior / CW hole convention.
    # fprep_wgs84() additionally shifts longitudes to 0-360 when
    # options$antimeridian is TRUE, so regions crossing the dateline (e.g.
    # WestPacific) render as a compact polygon instead of spanning the globe.
    sf::st_make_valid(fprep_wgs84(overlay, options$antimeridian))
  } else {
    NULL
  }
  map_theme <- cfg$map_theme
  bar_theme <- cfg$bar_theme
  sidebar <- cfg$sidebar$scenario
  tx_2solution <- cfg$tx_2solution
  tx_2targets <- cfg$tx_2targets
  tx_2cost <- cfg$tx_2cost
  tx_2climate <- cfg$tx_2climate
  tx_2ess <- cfg$tx_2ess

  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns

    . <- NULL

    # Apply all UI show/hide switches driven by options ----
    fapply_ui_switches(
      options,
      session,
      tab_climate = "6",
      tab_explore = "4",
      tab_ess = "5",
      tab_report = "10",
      tab_log = "8"
    )

    # Multi-objective mode ----
    # moo_on: MOO is available in this deployment (options$include_moo), i.e.
    # the Single / Multiple toggle exists. moo_active(): the user has chosen
    # "Multiple-objective". Both sidebars are always rendered when moo_on, so
    # the observers for both are registered; the mode only decides what Run
    # Analysis solves.
    #
    # active_id is the input-id suffix of the problem the main panel reports on
    # ("" for a single problem, so non-MOO behaviour is unchanged). In multi
    # mode it is the problem with the lowest priority (the last one solved,
    # whose solution hierarchical optimisation returns). It is a reactiveVal
    # updated when Run Analysis is clicked (see below), so it always matches the
    # analysis that was run; read it with active_id().
    moo_on <- isTRUE(options$include_moo)
    moo_n <- options$moo_n_problems
    moo_active <- function() moo_on && identical(input$moo_mode, "multi")
    active_id <- shiny::reactiveVal("")

    # num for get_lockIn()/get_lockOut()/fplot_solution_with_constraints(): the
    # shared multi-objective constraints use "m", the single sidebar's "".
    # A reactiveVal set when Run Analysis is clicked (see below), so plots and
    # popups keep describing the analysis that was run even if the toggle is
    # changed afterwards. Read it with lock_num().
    lock_num <- shiny::reactiveVal("")

    # User priorities (1 = solved first), one per problem; a missing or invalid
    # value falls back to the tab position. Only valid priorities reach the
    # solver: fdefine_multi_problem() rejects anything that is not a
    # permutation of 1..N.
    moo_priorities <- function() {
      purrr::map_int(seq_len(moo_n), \(i) {
        val <- suppressWarnings(as.integer(input[[paste0("moo_priority", i)]]))
        if (length(val) == 0 || is.na(val)) i else val
      })
    }

    if (moo_on) {
      # Single mode: report on the single problem (""). Multi mode: report on
      # the problem solved last (priority N). Runs before the analyse-bound
      # reactives (priority 10) so they see the new value. If the priorities
      # are invalid the solve is aborted anyway, so keep the previous value.
      shiny::observeEvent(
        input$analyse,
        {
          lock_num(if (moo_active()) "m" else "")
          if (!moo_active()) {
            active_id("")
            return()
          }
          pr <- moo_priorities()
          if (setequal(pr, seq_len(moo_n))) {
            active_id(as.character(which(pr == moo_n)))
          }
        },
        priority = 10
      )

      # Swap the visible sidebar with the Single / Multiple toggle. The
      # multi-objective sidebar starts hidden (see mod_2scenario_ui()).
      shiny::observeEvent(
        input$moo_mode,
        {
          shinyjs::toggle(id = "sidebarSingle", condition = !moo_active())
          shinyjs::toggle(id = "sidebarMoo", condition = moo_active())
        },
        ignoreInit = TRUE
      )

      # Live one-line summary of each problem's objective and cost layer
      purrr::walk(seq_len(moo_n), \(i) {
        # renderUI is a deliberate, small exception to the "avoid renderUI"
        # rule: a two-line read-only summary with bold labels (no inputs).
        output[[paste0("moo_summary", i)]] <- shiny::renderUI({
          fmoo_problem_summary(
            obj_func = input[[paste0("obj_func", i)]],
            budget = input[[paste0("budget", i)]],
            cost_id = input[[paste0("costid", i)]],
            Dict = Dict
          )
        })
      })
    }

    if (moo_on) {
      # Per-problem observers (reset, locks, climate, objective) and the shared
      # constraint observers for the multi-objective sidebar.
      fsetup_moo_problem_observers(
        options,
        input,
        session,
        Dict,
        N = options$moo_n_problems,
        id = id
      )
    }

    # Single-problem sidebar observers (always registered; with include_moo
    # they act on the unsuffixed ids of the single sidebar).
    # Show/hide the climate-smart approach controls (no-op unless
    # options$visible_climateOptions is TRUE) ----
    fsetup_climate_option_observers(options, input, suffix = "")

    # Show/hide the budget input from the live objective dropdown (no-op unless
    # options$visible_objectiveOptions is TRUE) ----
    fsetup_objective_option_observers(options, input, suffix = "")

    # Input ids of the problem being reported on (see active_id above).
    costid_in <- function() paste0("costid", active_id())
    climateid_in <- function() paste0("climateid", active_id())
    climate_change_in <- function() paste0("climate_change", active_id())

    # Go back to the first tab and top of page when analyse is clicked.
    shiny::observeEvent(input$analyse, {
      shiny::updateTabsetPanel(session, "tabs", selected = "1")
      shinyjs::runjs("window.scrollTo(0, 0)")
    })

    # Unpack all pre-computed sidebar vars from config into the local environment.
    # rlang::env_bind() splices the named list so each key becomes a local variable
    # (e.g. sidebar$slider_vars -> slider_vars, sidebar$check_lockIn -> check_lockIn, etc.).
    slider_vars <- slider_varsBioR <- slider_varsSilent <- check_lockIn <- check_lockOut <- NULL

    rlang::env_bind(environment(), !!!sidebar)

    # Reset all individual feature sliders to their initial targets.
    shiny::observeEvent(
      input$resetSlider,
      {
        fresetSlider(session, slider_vars)
        fresetSlider(session, slider_varsSilent) # silent feature category sliders
      },
      ignoreInit = TRUE
    )

    # Set up paired lock-in/lock-out mutual exclusion observers
    fsetup_lock_observers(
      input,
      check_lockIn,
      check_lockOut,
      li_prefix = "checkLI_",
      lo_prefix = "checkLO_"
    )

    # Set up category lock observers — when a category lock toggle is ON,
    # moving any slider in that category updates all others in the same category.
    fsetup_category_lock_observers(
      input,
      session,
      slider_vars,
      lock_prefix = "lock_"
    )

    # Silent features lock: one global toggle (lock_silent) syncs all silent
    # feature category sliders when any one of them is moved.
    if (!is.null(slider_varsSilent) && nrow(slider_varsSilent) > 0) {
      purrr::walk(slider_varsSilent$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_silent)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsSilent$id_in, moved_id)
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

    # Bioregion lock: one global toggle (lock_bioregion) syncs all bioregion
    # category sliders when any one of them is moved.
    if (!is.null(slider_varsBioR) && nrow(slider_varsBioR) > 0) {
      purrr::walk(slider_varsBioR$id_in, function(moved_id) {
        shiny::observeEvent(
          input[[moved_id]],
          {
            if (!isTRUE(input$lock_bioregion)) {
              return()
            }
            new_val <- input[[moved_id]]
            others <- setdiff(slider_varsBioR$id_in, moved_id)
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

    # Observe events from individual targets
    # Return targets and names for all features from sliders ---------------------------------------------------
    # In multi mode this reads the active problem's sliders (sli<N>_...);
    # otherwise the single sidebar's (sli_...).
    targetData <- shiny::reactive({
      targets <- fget_targets_expanded(
        input,
        name_check = paste0("sli", active_id(), "_"),
        Dict = Dict
      )
      return(targets)
    })

    # bindEvent(input$analyse) freezes p1Data to the inputs at click time,
    # matching solution() which is also bound to input$analyse.
    # Without this, a cost/climate change after clicking Analyse but before visiting
    # the Targets tab would cause targetPlotData to be computed with different inputs
    # than the solution was solved with.
    # p1Data is the plain (single) problem used for REPORTING (feature
    # representation etc.). In multi mode it is the active (lowest-priority)
    # problem; the object that is actually solved is solveObj() below.
    p1Data <- shiny::reactive({
      # In multi mode an empty problem makes solveObj() NULL (alert already
      # shown), so skip building the display problem to avoid a second alert.
      if (moo_active() && is.null(solveObj())) {
        return(NULL)
      }
      # Validate climate input - default to "NA" if NULL or empty
      clim_val <- input[[climateid_in()]]
      if (is.null(clim_val) || length(clim_val) == 0 || clim_val == "") {
        clim_val <- "NA"
      }
      # In multi mode this builds the active problem's single problem
      # (suffixed inputs, shared "m" constraints) for reporting only.
      p1 <- fdefine_problem(
        targetData(),
        raw_sf,
        options,
        input,
        clim_input = clim_val,
        compare_id = active_id(),
        lock_id = lock_num()
      )
      return(p1)
    }) %>%
      shiny::bindEvent(input$analyse)

    # Object to solve ---------------------------------------------------------
    # Single mode: the single problem. Multi mode: the hierarchical
    # multi_problem built from all problem tabs (returns NULL, after an alert,
    # if a problem is empty). Tolerances come from the MOO Settings tab; a
    # cleared box (NULL or NA) falls back to the default -- 0-1 is enforced
    # client-side by autonumericInput().
    solveObj <- shiny::reactive({
      if (!moo_active()) {
        return(p1Data())
      }
      n_prob <- options$moo_n_problems
      default_tol <- options$moo_default_rel_tol %||% 0.05
      rel_tol <- purrr::map_dbl(seq_len(n_prob - 1), \(i) {
        val <- input[[paste0("moo_rel_tol", i)]]
        if (is.null(val) || is.na(val)) default_tol else as.numeric(val)
      })
      fdefine_multi_problem(
        raw_sf = raw_sf,
        options = options,
        input = input,
        Dict = Dict,
        N = n_prob,
        rel_tol = rel_tol,
        approach = input$moo_approach %||% options$moo_approach %||% "hier",
        priority = moo_priorities()
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Solve the problem -------------------------------------------------------
    # Build custom log with problem summary and solve statistics
    solveLog <- shiny::reactiveVal(character(0))

    solution <- shiny::reactive({
      # Get the problem object
      prob <- solveObj()
      if (is.null(prob)) {
        # e.g. an empty MOO problem (alert already shown)
        solveLog(character(0))
        return(NULL)
      }

      # Use consolidated helper that solves and builds a clean log
      res <- fsolve_with_log(prob, cost_id = input[[costid_in()]])

      sol <- res$solution

      # In multi mode, solve() returns the planning-unit data of the FIRST
      # sub-problem only, so the active (last) problem's cost and feature
      # columns may be missing. The Cost tab, solution text and Explore popup
      # read them from the solution, so attach them from raw_sf (planning-unit
      # order is preserved by prioritizr::solve(), as relied on elsewhere in
      # this module).
      if (moo_active() && inherits(sol, "sf") && nrow(sol) == nrow(raw_sf)) {
        needed <- c(input[[costid_in()]], targetData()$feature)
        missing_cols <- setdiff(
          intersect(needed, names(raw_sf)),
          names(sol)
        )
        for (col in missing_cols) {
          sol[[col]] <- raw_sf[[col]]
        }
      }

      # Update log
      solveLog(res$log)

      # Return solution
      return(sol)
    }) %>%
      shiny::bindEvent(input$analyse)

    # Render the log tab contents
    output$logText <- shiny::renderText({
      log <- solveLog()
      if (is.null(log) || length(log) == 0 || nchar(log) == 0) {
        "No logs yet. Click 'Run Analysis' to generate output."
      } else {
        log
      }
    })

    output$txt_log_hint <- shiny::renderText({
      "This tab displays the problem setup and solve summary for the last analysis run."
    })

    # analysisTime is a reactiveVal so it can be read outside reactive contexts
    # (e.g. inside downloadHandler filename functions).
    analysisTime <- shiny::reactiveVal("")

    shiny::observeEvent(input$analyse, {
      analysisTime(format(Sys.time(), "%Y%m%d%H%M%S"))
    })

    ############## Plot reactives and caches ##################################
    #
    # Design: plots are computed lazily — only when the user visits the
    # relevant tab.  Each plot has:
    #   (a) a reactive() bound to input$analyse (invalidates on new analysis,
    #       but does NOT execute until called)
    #   (b) a reactiveVal(NULL) caching the last evaluated ggplot object
    #   (c) population strategy depends on the tab:
    #       - Tab 1 (Scenario): populated via observeEvent(solution()) because
    #         updateTabsetPanel() redirects to tab 1 *before* solution() has
    #         been evaluated, so an observeEvent(input$tabs == 1) fires too
    #         early and always sees a NULL solution.
    #       - All other tabs: populated via observeEvent(input$tabs) when the
    #         user navigates to that tab (lazy — only if visited).
    #
    # The report handler reads from the caches.  If a cache is NULL (tab never
    # visited), the report evaluates the reactive directly at download time.

    ## --- Solution plot (tab 1) -----------------------------------------------

    plot_data1 <- shiny::reactive({
      if (!inherits(solution(), "sf")) {
        return(NULL)
      }
      fplot_solution_with_constraints(
        soln = solution(),
        input = input,
        raw_sf = raw_sf,
        bndry = bndry,
        overlay = overlay,
        map_theme = map_theme,
        num = lock_num(),
        Dict = Dict,
        base_size = options$base_size
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    plot_data1_cache <- shiny::reactiveVal(NULL)

    # Populate cache when solution() resolves, not on tab visit.
    # updateTabsetPanel() redirects to tab 1 before solution() is evaluated,
    # so observeEvent(input$tabs == 1) always fires too early and sees NULL.
    # solution() is bindEvent(input$analyse), so this fires exactly once per
    # analysis run, after the solve completes.
    shiny::observeEvent(
      solution(),
      {
        val <- tryCatch(plot_data1(), error = function(e) NULL)
        if (!is.null(val)) plot_data1_cache(val)
      },
      ignoreNULL = TRUE
    )

    output$gg_soln <- shiny::renderPlot(
      {
        req(inherits(solution(), "sf"))
        plot_data1()
      },
      bg = "transparent"
    )

    output$hdr_soln <- shiny::renderText({
      "Your Scenario"
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_soln <- shiny::renderText({
      if (!inherits(solution(), "sf")) {
        return(
          "No solution could be generated with the current settings. Try lowering targets or adjusting constraints."
        )
      }
      soln_text <- fSolnText(input, solution(), input[[costid_in()]])
      if (input[[costid_in()]] != "Cost_None") {
        paste(tx_2solution, soln_text[[1]], soln_text[[2]])
      } else {
        paste(tx_2solution, soln_text[[1]])
      }
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot1 <- fDownloadPlotServer(
      gg_reactive = plot_data1_cache,
      gg_prefix = "Solution",
      time_date_reactive = analysisTime
    )

    output$dlSpatial1 <- shiny::downloadHandler(
      filename = function() {
        paste0("Scenario_Spatial_", analysisTime(), ".geojson")
      },
      content = function(file) fdownload_solution_geojson(solution(), file)
    )

    ## Target Plot -------------------------------------------------------------

    # Shared feature-representation data — expensive computation, cached by analysis run.
    # Both gg_Target and DataTabler consume this reactive so fget_feature_representation
    # is called at most once per analysis, regardless of how many tabs the user visits.
    targetPlotData <- shiny::reactive({
      fget_feature_representation(
        soln = solution(),
        problem_data = p1Data(),
        targets = targetData(),
        climate_id = input[[climateid_in()]] %||% "NA",
        options = options,
        Dict = Dict,
        climate_change = as.numeric(
          input[[climate_change_in()]] %||% options$climate_change
        )
      )
    }) %>%
      # cache = "session" scopes this to the current browser session only.
      # The default cache = "app" is shared across ALL concurrent users; keying
      # solely on input$analyse (a per-session click counter that restarts at 1
      # for every new session) can otherwise return another user's stale
      # feature-representation data for the same click count.
      shiny::bindCache(input$analyse, cache = "session")

    # Reactive for on-screen display — updates when analyse is clicked or sort changes.
    # Consumes targetPlotData() so the expensive data step is not repeated.
    gg_Target <- shiny::reactive({
      tpd <- targetPlotData()
      if (is.null(tpd)) {
        return(NULL)
      }

      spatialplanr::splnr_plot_featureRep(
        tpd$main,
        category = fget_category(Dict = Dict),
        renameFeatures = TRUE,
        namesToReplace = Dict,
        nr = 2,
        showTarget = TRUE,
        sort_by = input$checkSort,
        base_size = options$base_size
      ) +
        bar_theme
    }) %>%
      # cache = "session" — see note above on targetPlotData's bindCache().
      shiny::bindCache(input$analyse, input$checkSort, cache = "session")

    # Cache for report — populated on tab visit using the already-memoised gg_Target().
    # The report uses whatever sort the user last selected (input$checkSort).
    # gg_Target() hits bindCache — no recomputation if the user has already
    # visited this tab with the current sort selection.
    gg_Target_cache <- fmake_tab_cache(gg_Target, tab_id = 2, input = input)

    output$gg_targetPlot <- shiny::renderPlot(
      {
        gg_Target()
      },
      bg = "transparent"
    )

    output$hdr_target <- shiny::renderText({
      "Targets"
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_target <- shiny::renderText({
      tx_2targets
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot2 <- fDownloadPlotServer(
      gg_reactive = gg_Target,
      gg_prefix = "Target",
      time_date_reactive = analysisTime
    )

    ## Cost Plot -------------------------------------------------------------

    costPlotData <- shiny::reactive({
      # Look up the human-readable name for the selected cost layer from the dictionary.
      cost_label <- Dict %>%
        dplyr::filter(.data$nameVariable == input[[costid_in()]]) %>%
        dplyr::pull(.data$nameCommon)

      spatialplanr::splnr_plot_costOverlay(
        soln = solution(),
        cost = NA,
        costName = input[[costid_in()]],
        legendTitle = cost_label,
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
          cropOverlay = solution(),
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
          ) # Makes the legend background transparent
        )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    costPlotData_cache <- fmake_tab_cache(
      costPlotData,
      tab_id = 3,
      input = input
    )

    output$gg_cost <- shiny::renderPlot(
      {
        costPlotData()
      },
      bg = "transparent"
    )

    output$hdr_cost <- shiny::renderText({
      "Cost Layer Overlaid with Selection"
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_cost <- shiny::renderText({
      # Extract cost info from Dictionary for justification
      cost_txt <- Dict %>%
        dplyr::filter(.data$nameVariable == input[[costid_in()]]) %>%
        dplyr::pull("justification")

      # Fall back to a generic sentence when no justification text is available
      # (NA or empty), so the UI doesn't display the literal string "NA".
      if (length(cost_txt) == 0 || is.na(cost_txt) || nchar(cost_txt) == 0) {
        cost_txt <- "No further detail is provided on this cost layer."
      }

      paste(tx_2cost, "\n", "\n", cost_txt)
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot3 <- fDownloadPlotServer(
      gg_reactive = costPlotData,
      gg_prefix = "Cost",
      time_date_reactive = analysisTime
    )

    ## Climate Tab -------------------------------------------------

    ggr_clim <- shiny::reactive({
      # Use consolidated helper function for climate plotting
      fplot_climate_density(
        soln_list = list(solution()),
        climate_ids = input[[climateid_in()]],
        solution_names = "solution_1",
        Dict = Dict,
        base_size = options$base_size
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    ggr_clim_cache <- fmake_tab_cache(ggr_clim, tab_id = 6, input = input)

    output$gg_clim <- shiny::renderPlot(
      {
        clim <- input[[climateid_in()]] %||% "NA"
        if (clim != "NA") {
          ggr_clim()
        }
      },
      bg = "transparent"
    )

    output$hdr_clim <- shiny::renderText({
      clim <- input[[climateid_in()]] %||% "NA"
      if (clim != "NA") {
        paste("Climate Resilience")
      }
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_clim <- shiny::renderText({
      clim <- input[[climateid_in()]] %||% "NA"
      if (clim != "NA") {
        paste(tx_2climate)
      } else {
        paste("Climate-smart spatial planning option not selected.")
      }
    }) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot6 <- fDownloadPlotServer(
      gg_reactive = ggr_clim,
      gg_prefix = "Climate",
      time_date_reactive = analysisTime
    )

    # Table of Targets --------------------------------------------------------

    DataTabler <- shiny::reactive({
      # Consume the shared targetPlotData reactive — fget_feature_representation
      # has already been called (and cached) by gg_Target; no duplicate work here.
      fformat_feature_table(targetPlotData()$main, Dict)
    }) %>%
      shiny::bindEvent(input$analyse)

    # Cache populated on tab visit
    DataTabler_cache <- fmake_tab_cache(DataTabler, tab_id = 7, input = input)

    output$DataTable <- shiny::renderTable({
      DataTabler()
    }) %>%
      shiny::bindEvent(input$analyse)

    output$hdr_DetsData <- shiny::renderText(
      "Feature Summary"
    ) %>%
      shiny::bindEvent(input$analyse)

    output$dlPlot7 <- fDownloadPlotServer(
      gg_reactive = DataTabler,
      gg_prefix = "DataSummary",
      time_date_reactive = analysisTime,
      type = "table"
    )

    # Silent Feature section — only rendered when SilentFeature rows exist.
    # Uses the $silent element of targetPlotData() (already computed, no extra cost).
    # renderUI is used so the heading and table are both absent when there are
    # no SilentFeature rows (avoids an empty h2 appearing in the Details tab).
    output$silentSection <- shiny::renderUI({
      tpd <- targetPlotData()
      if (is.null(tpd) || is.null(tpd$silent)) {
        return(NULL)
      }
      tbl <- fformat_feature_table(tpd$silent, Dict)
      if (is.null(tbl)) {
        return(NULL)
      }
      shiny::tagList(
        shiny::span(shiny::h2("Grouped Feature Details")),
        shiny::tableOutput(session$ns("SilentTable_inner"))
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    output$SilentTable_inner <- shiny::renderTable({
      tpd <- targetPlotData()
      if (is.null(tpd) || is.null(tpd$silent)) {
        return(NULL)
      }
      fformat_feature_table(tpd$silent, Dict)
    }) %>%
      shiny::bindEvent(input$analyse)

    # Ecosystem Services Tab -------------------------------------------------

    # Header and description text for ESS tab from markdown
    output$txt_ess <- shiny::renderText(
      shiny::markdown(tx_2ess)
    ) %>%
      shiny::bindEvent(input$analyse)

    ess_para <- shiny::reactive({
      if (!inherits(solution(), "sf")) {
        return(NULL)
      }

      ess_layers <- Dict %>%
        dplyr::filter(.data$type == "EcosystemServices") %>%
        dplyr::pull("nameVariable")

      # Return NULL if no ESS layers
      if (length(ess_layers) == 0) {
        return(NULL)
      }

      # Calculate total value per ESS layer across all planning units
      total_values <- raw_sf %>%
        dplyr::select(dplyr::all_of(ess_layers)) %>%
        sf::st_drop_geometry() %>%
        tidyr::pivot_longer(
          cols = dplyr::everything(),
          names_to = "nameVariable",
          values_to = "Value"
        ) %>%
        dplyr::summarise(
          TotalValue = sum(.data$Value, na.rm = TRUE),
          .by = "nameVariable"
        )

      # Calculate value in selected planning units (solution).
      ess_values <- raw_sf %>%
        dplyr::select(dplyr::all_of(ess_layers)) %>%
        dplyr::mutate(.row_id = dplyr::row_number()) %>%
        dplyr::left_join(
          solution() %>%
            sf::st_drop_geometry() %>%
            dplyr::select("solution_1") %>%
            dplyr::mutate(.row_id = dplyr::row_number()),
          by = ".row_id"
        ) %>%
        dplyr::select(-".row_id") %>%
        dplyr::filter(.data$solution_1 == 1) %>%
        dplyr::select(dplyr::all_of(ess_layers)) %>%
        sf::st_drop_geometry() %>%
        tidyr::pivot_longer(
          cols = dplyr::everything(),
          names_to = "nameVariable",
          values_to = "Value"
        ) %>%
        dplyr::summarise(
          SelectedValue = sum(.data$Value, na.rm = TRUE),
          .by = "nameVariable"
        ) %>%
        dplyr::left_join(total_values, by = "nameVariable") %>%
        dplyr::left_join(
          Dict %>%
            dplyr::select(
              "nameVariable",
              "nameCommon",
              "justification",
              "units"
            ),
          by = "nameVariable"
        ) %>%
        dplyr::mutate(
          Name = .data$nameCommon,
          Description = .data$justification,
          Value = paste0(round(.data$SelectedValue, 0), " ", .data$units),
          pct_selected = round(
            (.data$SelectedValue / .data$TotalValue) * 100,
            1
          ),
          pct_unselected = 100 - .data$pct_selected
        ) %>%
        dplyr::select(
          "Name",
          "Description",
          "Value",
          "pct_selected",
          "pct_unselected"
        )

      return(ess_values)
    }) %>%
      shiny::bindEvent(input$analyse)

    output$soln_ess <- reactable::renderReactable({
      ess_data <- ess_para()

      if (is.null(ess_data)) {
        return(NULL)
      }

      reactable::reactable(
        ess_data,
        columns = list(
          Name = reactable::colDef(
            name = "Name",
            align = "left",
            minWidth = 120
          ),
          Description = reactable::colDef(
            name = "Description",
            align = "left",
            minWidth = 250
          ),
          Value = reactable::colDef(
            name = "Value",
            align = "right",
            minWidth = 80
          ),
          pct_selected = reactable::colDef(
            name = "% of Value in Solution",
            align = "center",
            minWidth = 200,
            cell = function(value, index) {
              pct_sel <- ess_data$pct_selected[index]
              pct_unsel <- ess_data$pct_unselected[index]

              # Create progress bar using CSS classes from custom.css
              # Pass --pct variable for consistent gradient scaling across rows
              htmltools::div(
                class = "ess-progress-container",
                htmltools::div(
                  class = "ess-progress-bar",
                  htmltools::div(
                    class = "ess-progress-selected",
                    style = sprintf(
                      "width: %.1f%%; --pct: %.1f;",
                      pct_sel,
                      pct_sel
                    ),
                    if (pct_sel >= 12) sprintf("%.1f%%", pct_sel) else ""
                  ),
                  htmltools::div(
                    class = "ess-progress-unselected",
                    style = sprintf("width: %.1f%%;", pct_unsel),
                    if (pct_unsel >= 12) sprintf("%.1f%%", pct_unsel) else ""
                  )
                ),
                htmltools::div(
                  class = "ess-progress-legend",
                  htmltools::span(class = "ess-legend-selected"),
                  "In Solution",
                  htmltools::span(class = "ess-legend-unselected"),
                  "Not Selected"
                )
              )
            },
            html = TRUE
          ),
          pct_unselected = reactable::colDef(show = FALSE)
        ),
        defaultColDef = reactable::colDef(
          headerStyle = list(background = "#f7f7f8", fontWeight = "600")
        ),
        bordered = TRUE,
        striped = TRUE,
        highlight = TRUE,
        compact = FALSE,
        fullWidth = TRUE
      )
    }) %>%
      shiny::bindEvent(input$analyse)

    ## Report Generation -------------------------------------------------------
    # Registered once at module init; content function is lazy (only called on download click).
    # Reads from per-tab caches populated when the user visits each tab.
    output$dlReport <- shiny::downloadHandler(
      filename = function() {
        paste0("Scenario_Report_", analysisTime(), ".html")
      },
      content = function(file) {
        ts <- analysisTime()

        # Use tab-visit caches where available; fall back to evaluating the reactive
        frender_report(
          file = file,
          output = output,
          template_name = "report_scenario.qmd",
          notification_id = "report_progress",
          notification_msg = "Generating report... This may take a moment. Do not click anything or navigate away from this page while you wait.",
          tmp_dir_prefix = "qrender_",
          plots = list(
            solution = plot_data1_cache() %||%
              tryCatch(plot_data1(), error = function(e) NULL),
            target = gg_Target_cache() %||%
              tryCatch(gg_Target(), error = function(e) NULL),
            cost = costPlotData_cache() %||%
              tryCatch(costPlotData(), error = function(e) NULL),
            climate = ggr_clim_cache() %||%
              tryCatch(
                if ((input[[climateid_in()]] %||% "NA") != "NA") {
                  ggr_clim()
                } else {
                  NULL
                },
                error = function(e) NULL
              )
          ),
          tables = list(
            details = DataTabler_cache() %||%
              tryCatch(DataTabler(), error = function(e) NULL)
          ),
          params = list(
            solver_log = tryCatch(
              paste0(solveLog(), collapse = "\n"),
              error = function(e) ""
            ),
            cost_id = input[[costid_in()]],
            climate_id = input[[climateid_in()]],
            timestamp = format(Sys.time(), "%Y-%m-%d %H:%M:%S")
          ),
          ts = ts
        )
      }
    )

    ## Interactive Map Tab -----------------------------------------------------

    # Store the current solution sf transformed to WGS84 for Leaflet.
    # Populated by observeEvent(solution()) so it is ready when the user
    # navigates to the Explore tab.
    map_solution_sf <- shiny::reactiveVal(NULL)

    # Store the ID of the currently highlighted planning unit
    highlighted_pu <- shiny::reactiveVal(NULL)

    # Store panel content as a reactiveVal to avoid nested renderUI issues
    panel_content <- shiny::reactiveVal(NULL)

    # Render feature panel content from reactiveVal
    output$featurePanelContent <- shiny::renderUI({
      content <- panel_content()
      if (is.null(content)) {
        shiny::p(
          "Click a planning unit on the map to see the features it contains.",
          style = "color: #666; font-style: italic;"
        )
      } else {
        content
      }
    })

    # Header and description text for Map tab
    output$hdr_map <- shiny::renderText({
      "Interactive Solution Map"
    }) %>%
      shiny::bindEvent(input$analyse)

    output$txt_map <- shiny::renderText({
      "Click on a planning unit to see which features are driving its selection."
    }) %>%
      shiny::bindEvent(input$analyse)

    # renderLeaflet runs once at module initialisation to create the base map.
    #
    # Previously this was gated on req(input$tabs == "4"), which caused
    # renderLeaflet to re-run on every tab visit and send a fresh empty base map
    # to the browser — wiping all WebGL layers added via leafletProxy.
    #
    # The WebGL zero-canvas problem (glify needs a visible canvas with non-zero
    # dimensions) is handled by the observeEvent(input$tabs) below, which only
    # adds the WebGL polygon layer when the Explore tab is active, using
    # shinyjs::delay(0) to defer until the browser has made the canvas visible.
    #
    # Rendering the base map unconditionally is safe: leaflet.js defers canvas
    # sizing until the element is visible, so initialising while hidden causes
    # no layout issues.
    output$leaflet_map <- leaflet::renderLeaflet({
      leaflet::leaflet() %>%
        leaflet::addProviderTiles(
          options$leaflet_provider %||% "Esri.WorldGrayCanvas"
        )
    })

    # Observer 1: prepare WGS84 solution data whenever a new analysis completes.
    # Runs regardless of which tab is active so the data is ready when the user
    # navigates to the Explore tab.  Mirrors the pattern used for plot_data1_cache
    # (observeEvent(solution(), ...)) elsewhere in this module.
    shiny::observeEvent(
      solution(),
      {
        shiny::req(inherits(solution(), "sf"))

        # fprep_wgs84() shifts longitudes to 0-360 when options$antimeridian
        # is TRUE, so dateline-crossing regions render compactly on the map.
        soln_wgs84 <- solution() %>%
          dplyr::mutate(pu_id = dplyr::row_number()) %>%
          fprep_wgs84(options$antimeridian)

        # Compute per-cell lock state from raw_sf constraint columns.
        # raw_sf rows are guaranteed to align with solution() rows because
        # prioritizr::solve() preserves the planning unit order from the
        # problem() call (which uses raw_sf directly).
        # We add is_locked_in / is_locked_out as logical columns so that
        # Observer 2 (colour) and the click handler (popup) can both read
        # them without re-computing.
        LI <- get_lockIn(input, num = lock_num())
        LO <- get_lockOut(input, num = lock_num())

        raw_no_geom <- sf::st_drop_geometry(raw_sf)

        # Defensive check: row counts must match before we can align columns
        if (nrow(raw_no_geom) == nrow(soln_wgs84)) {
          soln_wgs84 <- soln_wgs84 %>%
            dplyr::mutate(
              # rowSums returns a length-n vector; scalar FALSE is recycled by
              # dplyr::mutate() when no lock-in/lock-out columns are selected.
              is_locked_in = if (length(LI) > 0) {
                rowSums(raw_no_geom[LI], na.rm = TRUE) > 0
              } else {
                FALSE
              },
              is_locked_out = if (length(LO) > 0) {
                rowSums(raw_no_geom[LO], na.rm = TRUE) > 0
              } else {
                FALSE
              }
            )
        } else {
          # Fallback: no constraint colouring if row counts diverge
          soln_wgs84 <- soln_wgs84 %>%
            dplyr::mutate(
              is_locked_in = FALSE,
              is_locked_out = FALSE
            )
        }

        map_solution_sf(soln_wgs84)

        # Reset interaction state for the new solution
        highlighted_pu(NULL)
        panel_content(NULL)
      },
      ignoreNULL = TRUE
    )

    # Observer 2: add (or restore) the WebGL polygon layer whenever the Explore
    # sub-tab is active AND the Scenario navbar tab is visible.
    #
    # The base map is created once by renderLeaflet (above).  However, the
    # WebGL canvas context is destroyed by the browser when any ancestor tab
    # panel is hidden (display:none), so the GL layer must be re-added via
    # leafletProxy on every tab visit — both when the user switches to the
    # Explore inner sub-tab AND when they return to the Scenario navbar tab
    # while already on the Explore sub-tab.
    #
    # We observe list(input$tabs, tab_visible()) so the observer fires on
    # either change.  This is the same compound-reactive pattern used by
    # fmake_tab_cache() elsewhere in this module.
    #
    # shinyjs::delay(0) defers the leafletProxy commands to the next browser
    # event loop tick (via a zero-millisecond setTimeout round-trip).  This
    # gives the browser time to make the canvas visible and assign it correct
    # dimensions before the WebGL polygon commands arrive.
    shiny::observeEvent(list(input$tabs, tab_visible()), {
      if (!isTRUE(tab_visible()) || input$tabs != "4") {
        return()
      }

      soln_wgs84 <- map_solution_sf()
      if (is.null(soln_wgs84)) {
        return()
      }

      # Capture all values before the delay — shinyjs::delay() executes its
      # body asynchronously after a browser round-trip, so reactive reads
      # inside it may see stale or invalidated values.
      bbox <- sf::st_bbox(soln_wgs84)

      # 4-state colour scheme (priority: locked-out > locked-in > selected > unselected).
      # A cell cannot logically be both locked-in and locked-out, but the
      # priority order is a safe guard against malformed data.
      #
      # leafgl 0.2.4 requires fillColor as a 3-column numeric matrix with
      # values in [0, 1] (r, g, b per row) for per-polygon colours.
      # Passing a character hex vector triggers the hex branch in addGlPolygons
      # which uses the `color=` argument instead of `fillColor=`, silently
      # rendering all polygons the same colour.  col2rgb() + normalisation
      # ensures the matrix branch is always taken.
      pu_colour <- dplyr::case_when(
        soln_wgs84$is_locked_out ~ "#d62728", # red   — locked out
        soln_wgs84$is_locked_in ~ "#1f77b4", # blue  — locked in
        soln_wgs84$solution_1 == 1 ~ "#2ca02c", # green — selected (free)
        TRUE ~ "#a8a8a8" # grey  — not selected
      )
      fill_rgb <- t(col2rgb(pu_colour)) / 255 # normalise to [0, 1]; result is nrow x 3 matrix

      # Build legend entries — only include locked-in/locked-out when at
      # least one such cell exists in the current solution.
      legend_colours <- c("#2ca02c", "#a8a8a8")
      legend_labels <- c("Selected", "Not Selected")
      if (any(soln_wgs84$is_locked_in)) {
        legend_colours <- c(legend_colours, "#1f77b4")
        legend_labels <- c(legend_labels, "Locked In")
      }
      if (any(soln_wgs84$is_locked_out)) {
        legend_colours <- c(legend_colours, "#d62728")
        legend_labels <- c(legend_labels, "Locked Out")
      }

      # Defer proxy commands to the next browser event loop tick so the
      # browser has initialised the leaflet map from renderLeaflet first.
      shinyjs::delay(0, {
        # Add WebGL polygons via leafletProxy.
        # clearGlLayers() removes any previous GL layer (e.g. from a prior visit).
        # The highlight group (SVG) is cleared separately with clearGroup().
        map_proxy <- leaflet::leafletProxy("leaflet_map", session = session) %>%
          leafgl::clearGlLayers() %>%
          leaflet::clearControls() %>%
          leaflet::clearGroup("highlight") %>%
          leaflet::fitBounds(
            lng1 = as.numeric(bbox["xmin"]),
            lat1 = as.numeric(bbox["ymin"]),
            lng2 = as.numeric(bbox["xmax"]),
            lat2 = as.numeric(bbox["ymax"])
          ) %>%
          leafgl::addGlPolygons(
            data = soln_wgs84,
            layerId = ~pu_id,
            fillColor = fill_rgb,
            fillOpacity = 0.7,
            stroke = TRUE,
            group = "solution_polygons",
            # digits truncates coordinate precision in the serialised GeoJSON
            # payload sent to the browser on every render. leafgl has no
            # incremental-update API (addGlPolygons() always re-serialises the
            # full geometry), so reducing per-coordinate precision is the main
            # lever available to cut websocket payload size, which matters far
            # more on hosted infrastructure (e.g. Posit Connect Cloud) than on
            # localhost. 5 decimal degrees (~1.1 m at the equator) is well
            # below planning-unit scale. See mod_4afeatures.R for full rationale.
            digits = 5
          ) %>%
          leaflet::addLegend(
            position = "bottomleft",
            colors = legend_colours,
            labels = legend_labels,
            title = "Solution",
            opacity = 0.7
          )

        # Coast overlay: drawn as SVG on top of the WebGL planning-unit layer.
        # SVG polygons always render above WebGL in leaflet, so the coastline
        # is visible even when planning units cover the same area.
        # fadd_coast_overlay() is a no-op when coast_overlay_wgs84 is NULL
        # (i.e. show_coast_overlay = FALSE in shinyplanr_options).
        fadd_coast_overlay(map_proxy, coast_overlay_wgs84, options)
      })
    })

    # Handle polygon click events.
    # leafgl fires input$<mapId>_glify_click (not _shape_click).
    # The highlight overlay is still drawn with leaflet::addPolygons() (SVG),
    # which fires _shape_click — we ignore those via the "highlight_" prefix guard.
    shiny::observeEvent(
      input$leaflet_map_glify_click,
      {
        tryCatch(
          {
            click <- input$leaflet_map_glify_click

            # Guard against NULL clicks
            if (is.null(click) || is.null(click$id)) {
              return()
            }

            pu_id <- click$id

            # Use isolate to prevent reactive dependency on map_solution_sf
            soln_sf <- shiny::isolate(map_solution_sf())

            # Guard against missing solution data
            if (is.null(soln_sf)) {
              return()
            }

            # Get the clicked planning unit row using base R for better performance
            pu_idx <- which(soln_sf$pu_id == pu_id)
            if (length(pu_idx) == 0) {
              return()
            }

            pu_row <- sf::st_drop_geometry(soln_sf[pu_idx[1], , drop = FALSE])

            # Get feature names from targetData (only features with target > 0)
            # Use isolate to prevent reactive loop
            target_features <- shiny::isolate(targetData()$feature)

            # Find features present in this planning unit (value == 1)
            # Pre-filter to only columns that exist in pu_row for efficiency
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

            # Create lookup for common names and categories from Dict
            feature_info <- Dict[
              Dict$nameVariable %in% features_present,
              c("nameVariable", "nameCommon", "category"),
              drop = FALSE
            ]

            # Update highlight using clearGroup for reliable removal
            # This clears ALL polygons in the "highlight" group, avoiding accumulation
            proxy <- leaflet::leafletProxy("leaflet_map", session = session) %>%
              leaflet::clearGroup("highlight")

            # Add new highlight polygon
            highlight_data <- soln_sf[pu_idx[1], , drop = FALSE]
            proxy %>%
              leaflet::addPolygons(
                data = highlight_data,
                layerId = paste0("highlight_", pu_id),
                fillColor = "yellow",
                fillOpacity = 0.5,
                color = "#FF6600",
                weight = 3,
                group = "highlight"
              )

            # Update tracked highlighted PU (use isolate to avoid triggering reactivity)
            shiny::isolate(highlighted_pu(pu_id))

            # Extract selection status and cost value
            is_selected <- if ("solution_1" %in% names(pu_row)) {
              as.logical(pu_row[["solution_1"]])
            } else {
              NA
            }

            # Get cost column name from input and extract value
            cost_col <- shiny::isolate(input[[costid_in()]])
            cost_value <- if (
              !is.null(cost_col) && cost_col %in% names(pu_row)
            ) {
              round(as.numeric(pu_row[[cost_col]]), 2)
            } else {
              NA
            }

            # Get cost display name from Dict
            cost_name <- if (!is.null(cost_col) && cost_col != "Cost_None") {
              cost_info <- Dict[
                Dict$nameVariable == cost_col,
                "nameCommon",
                drop = TRUE
              ]
              if (length(cost_info) > 0) cost_info[1] else cost_col
            } else {
              "Cost"
            }

            # Determine constraint membership for this planning unit.
            # soln_sf already has is_locked_in / is_locked_out columns (added in
            # Observer 1), so we read them directly rather than re-querying raw_sf.
            pu_is_locked_in <- isTRUE(pu_row[["is_locked_in"]])
            pu_is_locked_out <- isTRUE(pu_row[["is_locked_out"]])

            # Identify which specific lock-in/lock-out areas this cell belongs to,
            # using nameCommon from Dict for human-readable labels.
            li_names <- if (pu_is_locked_in) {
              li_vars <- shiny::isolate(get_lockIn(input, num = lock_num()))
              raw_row <- sf::st_drop_geometry(raw_sf)[
                pu_idx[1],
                li_vars,
                drop = FALSE
              ]
              active_li <- li_vars[vapply(
                li_vars,
                function(v) {
                  val <- raw_row[[v]]
                  !is.na(val) && as.numeric(val) == 1
                },
                logical(1)
              )]
              # Look up nameCommon; fall back to nameVariable if not in Dict
              li_lookup <- Dict[
                Dict$nameVariable %in% active_li,
                c("nameVariable", "nameCommon"),
                drop = FALSE
              ]
              dplyr::coalesce(
                li_lookup$nameCommon[match(active_li, li_lookup$nameVariable)],
                active_li
              )
            } else {
              character(0)
            }

            lo_names <- if (pu_is_locked_out) {
              lo_vars <- shiny::isolate(get_lockOut(input, num = lock_num()))
              raw_row <- sf::st_drop_geometry(raw_sf)[
                pu_idx[1],
                lo_vars,
                drop = FALSE
              ]
              active_lo <- lo_vars[vapply(
                lo_vars,
                function(v) {
                  val <- raw_row[[v]]
                  !is.na(val) && as.numeric(val) == 1
                },
                logical(1)
              )]
              lo_lookup <- Dict[
                Dict$nameVariable %in% active_lo,
                c("nameVariable", "nameCommon"),
                drop = FALSE
              ]
              dplyr::coalesce(
                lo_lookup$nameCommon[match(active_lo, lo_lookup$nameVariable)],
                active_lo
              )
            } else {
              character(0)
            }

            # Build the constraints section — only rendered when the cell has
            # at least one lock-in or lock-out membership.
            has_constraints <- length(li_names) > 0 || length(lo_names) > 0
            constraints_section <- if (has_constraints) {
              shiny::tagList(
                shiny::hr(style = "margin: 5px 0;"),
                shiny::h5("Constraints"),
                if (length(li_names) > 0) {
                  shiny::tagList(
                    shiny::p(
                      shiny::strong("Locked In:"),
                      style = "margin-bottom: 2px; color: #1f77b4;"
                    ),
                    shiny::p(
                      paste(li_names, collapse = ", "),
                      style = "margin-left: 10px; margin-top: 0; margin-bottom: 8px;"
                    )
                  )
                },
                if (length(lo_names) > 0) {
                  shiny::tagList(
                    shiny::p(
                      shiny::strong("Locked Out:"),
                      style = "margin-bottom: 2px; color: #d62728;"
                    ),
                    shiny::p(
                      paste(lo_names, collapse = ", "),
                      style = "margin-left: 10px; margin-top: 0; margin-bottom: 8px;"
                    )
                  )
                }
              )
            } else {
              NULL
            }

            # Generate panel content grouped by category
            new_content <- if (nrow(feature_info) == 0) {
              shiny::tagList(
                shiny::h4(shiny::strong(paste0("Planning Unit #", pu_id))),
                shiny::hr(style = "margin: 5px 0;"),
                constraints_section,
                shiny::p(
                  "No features with targets found in this planning unit.",
                  style = "color: #666; font-style: italic;"
                )
              )
            } else {
              # Group features by category using base R for performance
              categories <- unique(feature_info$category)
              category_list <- lapply(categories, function(cat) {
                feats <- feature_info$nameCommon[feature_info$category == cat]
                shiny::tagList(
                  shiny::p(shiny::strong(cat), style = "margin-bottom: 2px;"),
                  shiny::p(
                    paste(feats, collapse = ", "),
                    style = "margin-left: 10px; margin-top: 0; margin-bottom: 8px;"
                  )
                )
              })

              shiny::tagList(
                shiny::h4(paste0("Planning Unit")),
                shiny::p(shiny::strong(paste0("Number: ", pu_id))),
                shiny::p(
                  shiny::strong("Selected: "),
                  if (is.na(is_selected)) {
                    "N/A"
                  } else if (is_selected) {
                    "TRUE"
                  } else {
                    "FALSE"
                  },
                  style = "margin-bottom: 2px;"
                ),
                constraints_section,
                shiny::hr(style = "margin: 5px 0;"),
                shiny::h5("Cost Value"),
                shiny::p(
                  shiny::strong(paste0(cost_name, ": ")),
                  if (is.na(cost_value)) {
                    "N/A"
                  } else {
                    format(cost_value, big.mark = ",")
                  },
                  style = "margin-bottom: 2px;"
                ),
                shiny::hr(style = "margin: 5px 0;"),
                shiny::h5("Feature List"),
                category_list
              )
            }

            # Update panel content
            panel_content(new_content)
          },
          error = function(e) {
            # Log error but don't crash the observer
            message("Map click handler error: ", e$message)
          }
        )
      },
      ignoreInit = TRUE,
      ignoreNULL = TRUE
    )
  }) # end moduleServer
} # end mod_2scenario_server

## To be copied in the UI
# mod_2scenario_ui("2scenario_1")

## To be copied in the server
# mod_2scenario_server("2scenario_1")
