#' Apply all UI show/hide switches driven by the options list
#'
#' Centralises the imperative \code{shinyjs::show/hide} and
#' \code{shiny::hideTab} calls that are run once at server startup in both the
#' scenario and comparison modules.  Every argument that controls a tab has a
#' default of \code{NULL}; passing \code{NULL} skips that \code{hideTab} call,
#' so each module only needs to supply the tabs it actually owns.
#'
#' Switches for UI elements that do not yet exist in a given module (e.g.
#' \code{switchBoundaryPenalty} in the comparison module) are silently ignored
#' by \code{shinyjs} — the calls are included here so the comparison module is
#' ready to adopt those features without further changes to this helper.
#'
#' @param options Named list of app options (from \code{load_config()}).
#' @param session Shiny session object from the enclosing \code{moduleServer}.
#' @param tab_climate Character tab value for the Climate tab, or \code{NULL}
#'   to skip.
#' @param tab_explore Character tab value for the Explore tab, or \code{NULL}
#'   to skip.
#' @param tab_ess Character tab value for the Ecosystem Services tab, or
#'   \code{NULL} to skip.
#' @param tab_report Character tab value for the Report tab, or \code{NULL}
#'   to skip.
#' @param tab_log Character tab value for the Log tab, or \code{NULL} to skip.
#'
#' @return Invisibly \code{NULL}. Called for its side-effects.
#'
#' @noRd
#'
fapply_ui_switches <- function(
  options,
  session,
  tab_climate = NULL,
  tab_explore = NULL,
  tab_ess = NULL,
  tab_report = NULL,
  tab_log = NULL
) {
  # --- Objective function switches ---
  # Skipped when options$visible_objectiveOptions is TRUE: the static divs are
  # not rendered then (see fobjective_options_ui() /
  # fsetup_objective_option_observers()).
  if (!isTRUE(options$visible_objectiveOptions)) {
    if (options$obj_func == "min_shortfall") {
      shinyjs::show(id = "switchMinShortfall")
    } else {
      shinyjs::hide(id = "switchMinShortfall")
    }

    if (options$obj_func == "min_set") {
      shinyjs::show(id = "switchMinSet")
    } else {
      shinyjs::hide(id = "switchMinSet")
    }
  }

  # --- Optional feature switches (no-op if element absent) ---
  if (isTRUE(options$switchBoundaryPenalty)) {
    shinyjs::show(id = "switchBoundaryPenalty")
  }

  if (isTRUE(options$include_silentFeature)) {
    shinyjs::show(id = "switchSilentFeatures")
  }

  if (isTRUE(options$include_bioregion)) {
    shinyjs::show(id = "switchBioregions")
  }

  if (isTRUE(options$include_lockedArea)) {
    shinyjs::show(id = "switchConstraints")
  }

  # --- Tab visibility ---
  if (!isTRUE(options$include_climateChange) && !is.null(tab_climate)) {
    shiny::hideTab(inputId = "tabs", target = tab_climate, session = session)
  }

  if (!isTRUE(options$include_explore) && !is.null(tab_explore)) {
    shiny::hideTab(inputId = "tabs", target = tab_explore, session = session)
  }

  if (!isTRUE(options$include_ess) && !is.null(tab_ess)) {
    shiny::hideTab(inputId = "tabs", target = tab_ess, session = session)
  }

  if (!isTRUE(options$include_report) && !is.null(tab_report)) {
    shiny::hideTab(inputId = "tabs", target = tab_report, session = session)
  }

  if (!isTRUE(options$include_log) && !is.null(tab_log)) {
    shiny::hideTab(inputId = "tabs", target = tab_log, session = session)
  }

  invisible(NULL)
}


#' Render a Quarto report and stream it to a Shiny download handler
#'
#' Encapsulates the boilerplate shared by the scenario and comparison report
#' download handlers:
#' \enumerate{
#'   \item Show a progress notification and spinner in \code{output$reportStatus}.
#'   \item Resolve the QMD template via \code{system.file()} with a local
#'     \code{inst/} fallback.
#'   \item Save each ggplot in \code{plots} as a PNG and each data frame in
#'     \code{tables} as a CSV into \code{tempdir()}.
#'   \item Copy the QMD into a fresh temp sub-directory and call
#'     \code{quarto::quarto_render()}, passing the saved file paths plus any
#'     additional scalar \code{params} as \code{execute_params}.
#'   \item Copy the rendered HTML to \code{file} (the path Shiny expects).
#'   \item Show a success or error notification and update
#'     \code{output$reportStatus}.
#' }
#'
#' The names of \code{plots} and \code{tables} become the \code{execute_params}
#' keys for the file paths: plot names get a \code{"_plot_path"} suffix
#' (e.g. \code{list(solution = p)} → param key \code{"solution_plot_path"}),
#' and table names get a \code{"_table_path"} suffix
#' (e.g. \code{list(details = d)} → param key \code{"details_table_path"}).
#' These must match the \code{params:} block in the QMD template.
#' Additional scalar params are passed through \code{params} unchanged.
#'
#' @param file Character. The file path provided by Shiny's
#'   \code{downloadHandler} \code{content} function.
#' @param output Shiny output list from the enclosing \code{moduleServer}.
#'   Used to update \code{output$reportStatus}.
#' @param template_name Character. Filename of the QMD template inside
#'   \code{inst/app/} (e.g. \code{"report_scenario.qmd"}).
#' @param notification_id Character. ID passed to
#'   \code{shiny::showNotification()} / \code{shiny::removeNotification()}.
#' @param notification_msg Character. Message shown in the progress
#'   notification while the report is rendering.
#' @param tmp_dir_prefix Character. Prefix for the temporary render directory
#'   (e.g. \code{"qrender_"} or \code{"qrender_compare_"}).
#' @param plots Named list of ggplot objects (or \code{NULL} entries).  Each
#'   non-\code{NULL} entry is saved as a PNG; the param key is
#'   \code{paste0(name, "_plot_path")}.
#' @param tables Named list of data frames (or \code{NULL} entries).  Each
#'   non-\code{NULL} entry is saved as a CSV; the param key is
#'   \code{paste0(name, "_table_path")}.
#' @param params Named list of additional scalar values passed directly to
#'   \code{execute_params} (e.g. \code{list(solver_log = "...", cost_id = "x")}).
#' @param ts Character. Timestamp string used to make temp file names unique.
#'   Typically \code{analysisTime()}.
#'
#' @return Invisibly \code{NULL}. Called for its side-effects.
#'
#' @noRd
#'
frender_report <- function(
  file,
  output,
  template_name,
  notification_id,
  notification_msg,
  tmp_dir_prefix,
  plots,
  tables,
  params,
  ts
) {
  # 1. Progress notification + spinner
  shiny::showNotification(
    notification_msg,
    duration = NULL,
    closeButton = FALSE,
    id = notification_id,
    type = "message"
  )
  output$reportStatus <- shiny::renderUI({
    shiny::tagList(
      shiny::icon("spinner", class = "fa-spin"),
      shiny::span(" Generating report\u2026")
    )
  })

  # 2. Resolve template
  template_path <- system.file("app", template_name, package = "shinyplanr")
  if (template_path == "" || !file.exists(template_path)) {
    template_path <- file.path("inst", "app", template_name)
  }
  if (!file.exists(template_path)) {
    shiny::removeNotification(notification_id)
    shiny::showNotification(
      paste0("Report template not found: ", template_name),
      type = "error",
      duration = 10
    )
    return(invisible(NULL))
  }

  out_dir <- tempdir()

  # 3a. Save plots → build path params
  plot_paths <- purrr::imap(plots, function(plt, nm) {
    if (is.null(plt)) {
      return(NULL)
    }
    path <- file.path(out_dir, paste0(nm, "_", ts, ".png"))
    try(
      ggplot2::ggsave(
        path,
        plot = plt,
        width = 10,
        height = 8,
        dpi = 150,
        bg = "white"
      ),
      silent = TRUE
    )
    path
  })

  # 3b. Save tables → build path params
  table_paths <- purrr::imap(tables, function(tbl, nm) {
    if (is.null(tbl)) {
      return(NULL)
    }
    path <- file.path(out_dir, paste0(nm, "_", ts, ".csv"))
    try(utils::write.csv(tbl, path, row.names = FALSE), silent = TRUE)
    path
  })

  # Rename to *_plot_path / *_table_path keys for execute_params,
  # matching the param names declared in the QMD templates.
  path_params <- c(
    stats::setNames(plot_paths, paste0(names(plot_paths), "_plot_path")),
    stats::setNames(table_paths, paste0(names(table_paths), "_table_path"))
  )

  # 4. Render
  tryCatch(
    {
      tmp_dir <- file.path(tempdir(), paste0(tmp_dir_prefix, ts))
      if (!dir.exists(tmp_dir)) {
        dir.create(tmp_dir, recursive = TRUE)
      }
      tmp_qmd <- file.path(tmp_dir, template_name)
      file.copy(template_path, tmp_qmd, overwrite = TRUE)

      quarto::quarto_render(
        input = tmp_qmd,
        output_file = "report.html",
        execute_params = c(path_params, params)
      )

      # 5. Copy rendered HTML to Shiny's expected path
      out_html <- file.path(tmp_dir, "report.html")
      if (!file.exists(out_html)) {
        stop("Rendered report not found at ", out_html)
      }
      file.copy(out_html, file, overwrite = TRUE)

      # 6a. Success
      shiny::removeNotification(notification_id)
      shiny::showNotification(
        "Report generated successfully!",
        type = "message",
        duration = 3
      )
      output$reportStatus <- shiny::renderUI({
        shiny::tagList(
          shiny::icon("check-circle"),
          shiny::span(paste(
            " Report generated at",
            format(Sys.time(), "%Y-%m-%d %H:%M:%S")
          ))
        )
      })
    },
    error = function(e) {
      # 6b. Error
      shiny::removeNotification(notification_id)
      shiny::showNotification(
        paste("Error generating report:", e$message),
        type = "error",
        duration = 10
      )
      output$reportStatus <- shiny::renderUI({
        shiny::tagList(
          shiny::icon("exclamation-triangle"),
          shiny::span(paste(" Error generating report:", e$message))
        )
      })
    }
  )

  invisible(NULL)
}


#' Create a tab-visit cache for a plot or table reactive
#'
#' Encapsulates the repeated three-part pattern used throughout the scenario and
#' comparison modules:
#' \enumerate{
#'   \item A \code{reactiveVal(NULL)} that stores the last evaluated result.
#'   \item An \code{observeEvent} on \code{input$analyse} that resets the cache
#'     to \code{NULL} whenever a new analysis is run, preventing stale plots
#'     from appearing in downloaded reports.
#'   \item An \code{observeEvent} on \code{input[[tabs_id]]} that populates the
#'     cache when the user navigates to \code{tab_id}.
#' }
#'
#' The cache is used by the report download handler so that plots do not need to
#' be re-evaluated at download time if the user has already visited the tab.
#' The reset on \code{input$analyse} ensures that if the user runs a new analysis
#' and downloads the report without revisiting a tab, the report handler's
#' \code{\%||\%} fallback correctly re-evaluates the reactive rather than
#' returning a plot from the previous analysis.
#'
#' Must be called from inside \code{shiny::moduleServer()} so that the observers
#' are correctly bound to the active session.
#'
#' @param gg_reactive A reactive expression (no parentheses) that returns the
#'   plot or table object to cache.
#' @param tab_id The value of the tab panel (as set in \code{tabPanel(value = ...)})
#'   that should trigger cache population.
#' @param input Shiny input object from the enclosing \code{moduleServer}.
#' @param tabs_id Character. The input ID of the \code{tabsetPanel} to watch.
#'   Default \code{"tabs"}.
#'
#' @return A \code{reactiveVal} initialised to \code{NULL}. Assign the return
#'   value to a named variable (e.g. \code{costPlotData_cache <- fmake_tab_cache(...)}).
#'
#' @noRd
#'
fmake_tab_cache <- function(gg_reactive, tab_id, input, tabs_id = "tabs") {
  cache <- shiny::reactiveVal(NULL)

  # Reset cache on every new analysis so the report handler's %||% fallback
  # re-evaluates the reactive rather than returning a plot from a prior run.
  shiny::observeEvent(
    input$analyse,
    {
      cache(NULL)
    },
    ignoreInit = TRUE
  )

  # Populate cache when the user visits this tab.
  shiny::observeEvent(input[[tabs_id]], {
    if (input[[tabs_id]] == tab_id) {
      val <- tryCatch(gg_reactive(), error = function(e) NULL)
      if (!is.null(val)) cache(val)
    }
  })

  cache
}


#' Set up paired lock-in / lock-out observers
#'
#' For each conservation feature that appears in both the lock-in and lock-out
#' checkbox lists, registers a pair of \code{observeEvent} handlers so that
#' enabling one automatically disables the other (mutual exclusion).
#'
#' This helper must be called from inside \code{shiny::moduleServer()} so that
#' the observers are correctly bound to the active session.
#'
#' @param input Shiny input object (from the enclosing \code{moduleServer}).
#' @param check_lockIn Data frame. Output of \code{fcreate_check()} for the
#'   lock-in type. Must contain column \code{id_in}.
#' @param check_lockOut Data frame. Output of \code{fcreate_check()} for the
#'   lock-out type. Must contain column \code{id_in}.
#' @param li_prefix Character. The prefix used in lock-in input IDs
#'   (e.g. \code{"checkLI_"} for scenario, \code{"check1LI_"} for compare
#'   scenario 1).
#' @param lo_prefix Character. The prefix used in lock-out input IDs
#'   (e.g. \code{"checkLO_"} for scenario, \code{"check1LO_"} for compare
#'   scenario 1).
#'
#' @return Invisibly \code{NULL}. Called for its side-effect of registering
#'   Shiny observers.
#'
#' @noRd
#'
fsetup_lock_observers <- function(
  input,
  check_lockIn,
  check_lockOut,
  li_prefix,
  lo_prefix
) {
  get_feature <- function(id, prefix) stringr::str_remove(id, prefix)

  lockIn_features <- purrr::map_chr(
    check_lockIn$id_in,
    get_feature,
    prefix = li_prefix
  )
  lockOut_features <- purrr::map_chr(
    check_lockOut$id_in,
    get_feature,
    prefix = lo_prefix
  )

  shared_features <- intersect(lockIn_features, lockOut_features)

  purrr::walk(shared_features, function(feat) {
    lockInId <- paste0(li_prefix, feat)
    lockOutId <- paste0(lo_prefix, feat)
    shiny::observeEvent(
      input[[lockInId]],
      {
        shinyjs::toggleState(lockOutId)
      },
      ignoreInit = TRUE
    )
    shiny::observeEvent(
      input[[lockOutId]],
      {
        shinyjs::toggleState(lockInId)
      },
      ignoreInit = TRUE
    )
  })

  invisible(NULL)
}


#' Set up category lock observers for linked sliders
#'
#' For each category in \code{slider_vars} that has two or more sliders,
#' registers an \code{observeEvent} on every individual slider in that
#' category.  When a slider moves and the category lock toggle is \code{TRUE},
#' all other sliders in the same category are updated to the same value.
#' Single-feature categories are skipped (they have no lock toggle).
#'
#' A reactive cycle guard is applied: before calling
#' \code{shiny::updateSliderInput()}, the current value of the target slider is
#' read with \code{shiny::isolate()}.  If it already equals the new value, no
#' update is sent, breaking the A -> B -> A cascade.
#'
#' Must be called from inside \code{shiny::moduleServer()} so that the
#' observers are correctly bound to the active session.
#'
#' @param input Shiny input object (from the enclosing \code{moduleServer}).
#' @param session Shiny session object (from the enclosing \code{moduleServer}).
#' @param slider_vars Data frame. Output of \code{fcreate_vars()} with
#'   \code{categoryOut = TRUE} and \code{byCategory = FALSE}. Must contain
#'   columns \code{id_in}, \code{category}, \code{categoryID}.
#' @param lock_prefix Character. Prefix used when building lock toggle input
#'   IDs (e.g. \code{"lock_"} for scenario, \code{"lock1_"} for compare
#'   scenario 1). The full ID is \code{paste0(lock_prefix, categoryID)}.
#'
#' @return Invisibly \code{NULL}. Called for its side-effect of registering
#'   Shiny observers.
#'
#' @noRd
#'
fsetup_category_lock_observers <- function(
  input,
  session,
  slider_vars,
  lock_prefix = "lock_"
) {
  if (is.null(slider_vars) || nrow(slider_vars) == 0) {
    return(invisible(NULL))
  }

  categories <- unique(slider_vars$category)

  purrr::walk(categories, function(cat) {
    cat_sliders <- dplyr::filter(slider_vars, .data$category == cat)

    # No lock toggle is rendered for single-feature categories (see
    # fcustom_sliderCategory()), so there is nothing to link.
    if (nrow(cat_sliders) < 2) {
      return(invisible(NULL))
    }

    cat_id <- cat_sliders$categoryID[1]
    lock_id <- paste0(lock_prefix, cat_id)

    purrr::walk(cat_sliders$id_in, function(moved_id) {
      shiny::observeEvent(
        input[[moved_id]],
        {
          if (!isTRUE(input[[lock_id]])) {
            return()
          }
          new_val <- input[[moved_id]]
          others <- setdiff(cat_sliders$id_in, moved_id)
          # Only update sliders whose current value differs from new_val.
          # This breaks the reactive cascade: B's observer fires, sees its
          # value already equals new_val, and skips the updateSliderInput call.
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
  })

  invisible(NULL)
}


#' Download Plot - Server Side
#'
#' Creates a \code{downloadHandler} for a ggplot or data frame output.
#'
#' @param gg_reactive A \strong{reactive} (callable, no parentheses) that
#'   returns the current ggplot object or data frame. Evaluated lazily inside
#'   the \code{content} function so it always reflects the latest analysis.
#' @param gg_prefix Character. Filename prefix (e.g. \code{"Solution"},
#'   \code{"DataSummary"}).
#' @param time_date_reactive A \strong{reactive} or \strong{reactiveVal}
#'   (callable, no parentheses) that returns a timestamp string used in the
#'   filename. Evaluated lazily inside \code{filename}.
#' @param type Character. Either \code{"plot"} (default, saves a PNG via
#'   \code{ggplot2::ggsave()}) or \code{"table"} (saves a CSV via
#'   \code{readr::write_csv()}).
#' @param width,height Numeric. PNG dimensions in inches. Default 19 × 18.
#'   Ignored when \code{type = "table"}.
#'
#' @noRd
#'
fDownloadPlotServer <- function(
  gg_reactive,
  gg_prefix,
  time_date_reactive,
  type = c("plot", "table"),
  width = 19,
  height = 18
) {
  type <- match.arg(type)

  if (type == "plot") {
    dlPlot <- shiny::downloadHandler(
      filename = function() {
        paste0(gg_prefix, "_", time_date_reactive(), ".png")
      },
      content = function(file) {
        gg <- gg_reactive()
        if (is.null(gg)) {
          shiny::showNotification(
            "Please run an analysis and generate the plot before downloading.",
            type = "error",
            duration = 5
          )
          stop("No plot available to download.")
        }
        ggplot2::ggsave(
          file,
          plot = gg,
          device = "png",
          width = width,
          height = height,
          units = "in",
          dpi = 400
        )
      }
    )
  } else {
    dlPlot <- shiny::downloadHandler(
      filename = function() {
        paste0(gg_prefix, "_", time_date_reactive(), ".csv")
      },
      content = function(file) {
        dat <- gg_reactive()
        if (is.null(dat) || !is.data.frame(dat)) {
          shiny::showNotification(
            "No data available to download yet. Please run an analysis first.",
            type = "error",
            duration = 5
          )
          stop("No data available to download.")
        }
        readr::write_csv(dat, file)
      }
    )
  }

  return(dlPlot)
}


#' Download a solution sf object as a GeoJSON file
#'
#' Shared helper used by \code{mod_2scenario_server} and \code{mod_3compare_server}
#' for the individual-scenario spatial download buttons. Transforms the solution
#' to WGS84 (EPSG:4326), renames \code{solution_1} to \code{solution} if needed,
#' and writes a GeoJSON file.
#'
#' @param sol An \code{sf} object returned by the solver (must contain a
#'   \code{solution_1} or \code{solution} column).
#' @param file Character. Output file path supplied by Shiny's
#'   \code{downloadHandler} content function.
#'
#' @return Invisibly \code{NULL}; called for its side-effect of writing \code{file}.
#'
#' @noRd
#'
fdownload_solution_geojson <- function(sol, file) {
  if (!inherits(sol, "sf")) {
    shiny::showNotification(
      "Please run an analysis before downloading the spatial file.",
      type = "error",
      duration = 5
    )
    stop("No solution available.")
  }

  # Normalise column name: solution_1 -> solution
  if (!("solution" %in% names(sol))) {
    if ("solution_1" %in% names(sol)) {
      names(sol)[names(sol) == "solution_1"] <- "solution"
    } else {
      sol <- dplyr::mutate(sol, solution = NA_integer_)
    }
  }

  sol_out <- sol %>%
    dplyr::select("solution") %>%
    sf::st_transform("EPSG:4326")

  sf::st_write(
    sol_out,
    file,
    driver = "GeoJSON",
    delete_dsn = TRUE,
    quiet = TRUE
  )
  invisible(NULL)
}


#' Set up show/hide observers for the climate-smart approach controls
#'
#' Wires the visibility behaviour for the panel built by
#' \code{fclimate_options_ui()}: the whole panel is shown only once the user
#' selects an actual climate layer in the corresponding climate dropdown
#' (\code{climateid<suffix>}), and the \code{refugiaTarget} slider within it
#' is additionally hidden whenever the Percentile approach
#' (\code{climate_change == 3}) is selected, since it has no effect on that
#' approach (see \code{fdefine_problem()}).
#'
#' No-op (not registered) unless \code{options$visible_climateOptions} is
#' \code{TRUE} -- the panel is never rendered in that case, so there is
#' nothing to show/hide.
#'
#' @param options List of app options (from \code{load_config()}).
#' @param input Shiny input object (from the enclosing \code{moduleServer}).
#' @param suffix Character. Matches the suffix passed to
#'   \code{fclimate_options_ui()}: \code{""} for the Scenario module,
#'   \code{"1"} / \code{"2"} for the two Compare module panels.
#'
#' @return Invisibly \code{NULL}. Called for its side-effect of registering
#'   Shiny observers.
#'
#' @noRd
#'
fsetup_climate_option_observers <- function(options, input, suffix = "") {
  if (!isTRUE(options$visible_climateOptions)) {
    return(invisible(NULL))
  }

  climateid <- paste0("climateid", suffix)
  climate_change_id <- paste0("climate_change", suffix)
  panel_id <- paste0("climateOptionsPanel", suffix)
  refugia_wrapper_id <- paste0("refugiaTargetWrapper", suffix)

  shiny::observeEvent(
    input[[climateid]],
    {
      if ((input[[climateid]] %||% "NA") != "NA") {
        shinyjs::show(id = panel_id)
      } else {
        shinyjs::hide(id = panel_id)
      }
    },
    ignoreNULL = FALSE
  )

  shiny::observeEvent(
    input[[climate_change_id]],
    {
      if ((input[[climate_change_id]] %||% "1") == "3") {
        shinyjs::hide(id = refugia_wrapper_id)
      } else {
        shinyjs::show(id = refugia_wrapper_id)
      }
    },
    ignoreNULL = FALSE
  )

  invisible(NULL)
}


#' Set up the show/hide observer for the objective function budget input
#'
#' Wires the visibility behaviour for the panel built by
#' \code{fobjective_options_ui()}: the budget input (inside
#' \code{objectiveBudgetPanel<suffix>}) is shown only while "Minimum
#' shortfall" is selected in the \code{obj_func<suffix>} dropdown.
#'
#' No-op (not registered) unless \code{options$visible_objectiveOptions} is
#' \code{TRUE} (or \code{force = TRUE}) -- the panel is never rendered
#' otherwise, so there is nothing to show/hide.
#'
#' @param options List of app options (from \code{load_config()}).
#' @param input Shiny input object (from the enclosing \code{moduleServer}).
#' @param suffix Character. Matches the suffix passed to
#'   \code{fobjective_options_ui()}: \code{""} for the Scenario module,
#'   \code{"1"} / \code{"2"} for the two Compare module panels.
#' @param force Logical. Register the observer even when
#'   \code{options$visible_objectiveOptions} is not \code{TRUE}. Used by the
#'   multi-objective problem tabs, which always render the objective
#'   controls. Default \code{FALSE}.
#'
#' @return Invisibly \code{NULL}. Called for its side-effect of registering
#'   a Shiny observer.
#'
#' @noRd
#'
fsetup_objective_option_observers <- function(
  options,
  input,
  suffix = "",
  force = FALSE
) {
  if (!isTRUE(force) && !isTRUE(options$visible_objectiveOptions)) {
    return(invisible(NULL))
  }

  obj_func_id <- paste0("obj_func", suffix)
  panel_id <- paste0("objectiveBudgetPanel", suffix)

  shiny::observeEvent(
    input[[obj_func_id]],
    {
      if ((input[[obj_func_id]] %||% options$obj_func) == "min_shortfall") {
        shinyjs::show(id = panel_id)
      } else {
        shinyjs::hide(id = panel_id)
      }
    },
    ignoreNULL = FALSE
  )

  invisible(NULL)
}


#' Swap priorities when one problem's priority dropdown is changed
#'
#' Keeps the priorities a permutation of \code{1..N}: when problem
#' \code{changed} is given \code{new_value}, the problem that currently holds
#' \code{new_value} takes the priority that \code{changed} just gave up. Works
#' for any N (2 or 3). Invalid or out-of-range values leave the priorities
#' unchanged.
#'
#' @param priorities Integer vector of length N. Current priority of each
#'   problem (1 = solved first).
#' @param changed Integer. Index of the problem whose dropdown was changed.
#' @param new_value The newly selected priority (coerced to integer).
#'
#' @return Integer vector of length N with the updated priorities.
#'
#' @noRd
#'
fswap_moo_priorities <- function(priorities, changed, new_value) {
  new_value <- suppressWarnings(as.integer(new_value))
  if (
    length(new_value) != 1 ||
      is.na(new_value) ||
      !new_value %in% seq_along(priorities)
  ) {
    return(priorities)
  }
  # The problem that held new_value takes the priority `changed` gave up
  other <- setdiff(which(priorities == new_value), changed)
  if (length(other) == 1) {
    priorities[other] <- priorities[changed]
  }
  priorities[changed] <- new_value
  priorities
}


#' Set up all per-problem observers for the multi-objective Scenario sidebar
#'
#' For each problem \code{1..N} registers the same observers the
#' single-problem Scenario sidebar uses, with the matching suffix: the
#' per-tab "Reset All Features" button, the category target-lock observers,
#' the silent / bioregion lock observers, and the climate-smart and objective
#' show/hide observers. Also registers the lock-in / lock-out mutual
#' exclusion observers ONCE for the shared constraints (unsuffixed ids), and
#' the observers that link the priority dropdowns (see
#' \code{fswap_moo_priorities()}).
#'
#' Prefixes come from \code{fmoo_sidebar_vars()}, the same helper used by
#' the UI builder, so ids cannot drift. No-op unless
#' \code{options$include_moo} is \code{TRUE}.
#'
#' Must be called from inside \code{shiny::moduleServer()}.
#'
#' @param options List of app options (from \code{load_config()}).
#' @param input Shiny input object (from the enclosing \code{moduleServer}).
#' @param session Shiny session object (from the enclosing \code{moduleServer}).
#' @param Dict Data frame. Feature dictionary.
#' @param N Integer. Number of problems (\code{options$moo_n_problems}).
#' @param id Character. Raw module id; only used to build the sidebar
#'   metadata (the \code{id} column is not used by the observers).
#'
#' @return Invisibly \code{NULL}. Called for its side-effect of registering
#'   Shiny observers.
#'
#' @noRd
#'
fsetup_moo_problem_observers <- function(
  options,
  input,
  session,
  Dict,
  N,
  id = ""
) {
  if (!isTRUE(options$include_moo)) {
    return(invisible(NULL))
  }

  # Shared constraints: one mutual-exclusion observer set (D10). Ids use
  # num = "m" (checkmLI_/checkmLO_) so they differ from the single-objective
  # sidebar's checkLI_/checkLO_ (both sidebars are rendered, D41).
  fsetup_lock_observers(
    input,
    fcreate_check(id, Dict, "LockIn", "checkmLI_", categoryOut = TRUE),
    fcreate_check(id, Dict, "LockOut", "checkmLO_", categoryOut = TRUE),
    li_prefix = "checkmLI_",
    lo_prefix = "checkmLO_"
  )

  # Linked priority dropdowns: changing one swaps with the problem that held
  # the chosen value, so the priorities stay a permutation of 1..N for any N.
  # `priority_model` is the last known permutation. The dropdowns that the swap
  # updates then fire their own observers, but their new value already equals
  # the model, so the swap is a no-op and the chain ends.
  priority_model <- shiny::reactiveVal(seq_len(N))
  purrr::walk(seq_len(N), function(i) {
    shiny::observeEvent(
      input[[paste0("moo_priority", i)]],
      {
        before <- priority_model()
        after <- fswap_moo_priorities(
          before,
          changed = i,
          new_value = input[[paste0("moo_priority", i)]]
        )
        priority_model(after)
        purrr::walk(which(after != before & seq_len(N) != i), function(j) {
          shiny::updateSelectInput(
            session,
            paste0("moo_priority", j),
            selected = after[j]
          )
        })
      },
      ignoreInit = TRUE
    )
  })

  # Silent / bioregion: one global toggle syncs all category sliders of that
  # type when any one is moved (same behaviour as the single-problem sidebar).
  fsync_toggle_sliders <- function(slider_df, toggle_id) {
    if (is.null(slider_df) || nrow(slider_df) == 0) {
      return(invisible(NULL))
    }
    purrr::walk(slider_df$id_in, function(moved_id) {
      shiny::observeEvent(
        input[[moved_id]],
        {
          if (!isTRUE(input[[toggle_id]])) {
            return()
          }
          new_val <- input[[moved_id]]
          others <- setdiff(slider_df$id_in, moved_id)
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
    invisible(NULL)
  }

  purrr::walk(seq_len(N), function(i) {
    i <- as.character(i)
    vars <- fmoo_sidebar_vars(id, Dict, i)

    # Reset only this problem's sliders (D20).
    shiny::observeEvent(
      input[[paste0("resetSlider", i)]],
      {
        fresetSlider(session, vars$slider_vars)
        fresetSlider(session, vars$slider_varsSilent)
        fresetSlider(session, vars$slider_varsBioR)
      },
      ignoreInit = TRUE
    )

    fsetup_category_lock_observers(
      input,
      session,
      vars$slider_vars,
      lock_prefix = vars$lock_prefix
    )
    fsync_toggle_sliders(vars$slider_varsSilent, vars$lock_silent_id)
    fsync_toggle_sliders(vars$slider_varsBioR, vars$lock_bioregion_id)

    fsetup_climate_option_observers(options, input, suffix = i)
    # The objective controls are always rendered per problem (D24).
    fsetup_objective_option_observers(options, input, suffix = i, force = TRUE)
  })

  invisible(NULL)
}
