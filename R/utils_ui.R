#' Build a variable metadata data frame for slider inputs
#'
#' Filters the feature dictionary to a given data type and returns a tibble
#' containing the information needed to build \code{sliderInput} widgets:
#' input IDs, display labels, target range values, and (optionally) category
#' groupings.
#'
#' @param id Character. Shiny module namespace ID used to prefix input IDs.
#' @param Dict Data frame. Feature dictionary (must contain columns
#'   \code{type}, \code{nameVariable}, \code{nameCommon}, \code{category},
#'   \code{categoryID}, \code{targetMin}, \code{targetMax},
#'   \code{targetInitial}, \code{justification}, \code{includeApp},
#'   \code{includeJust}).
#' @param name_check Character. Prefix for slider input IDs (e.g.
#'   \code{"sli_"} for Scenario, \code{"sli1_"} / \code{"sli2_"} for Compare).
#' @param categoryOut Logical. If \code{TRUE} (default \code{FALSE}), include
#'   \code{category} and \code{categoryID} columns in the output.
#' @param byCategory Logical. If \code{TRUE}, collapse to one row per category
#'   (for category-level master sliders). Requires \code{categoryOut = TRUE}.
#' @param dataType Character. The \code{type} value to filter \code{Dict} on
#'   (default \code{"Feature"}).
#'
#' @return A tibble with columns \code{id}, \code{id_in}, \code{nameCommon},
#'   \code{targetMin}, \code{targetMax}, \code{targetInitial}, and optionally
#'   \code{category} and \code{categoryID}.
#'
#' @noRd
#'
fcreate_vars <- function(
  id,
  Dict,
  name_check = "check",
  categoryOut = FALSE,
  byCategory = FALSE,
  dataType = "Feature"
) {
  vars <- Dict %>%
    dplyr::filter(.data$type == dataType) %>%
    dplyr::select(-c("justification", "includeApp", "includeJust", "type")) %>%
    dplyr::mutate(
      id = id,
      id_in = paste(name_check, .data$nameVariable, sep = "")
    )

  if (nrow(vars) > 0) {
    # If dataType doesn't exist, vars will be 0 here. Just return

    if (categoryOut == TRUE) {
      vars <- vars %>%
        dplyr::select(
          "id",
          "id_in",
          "nameCommon",
          "category",
          "categoryID",
          "targetMin",
          "targetMax",
          "targetInitial"
        )
    } else {
      vars <- vars %>%
        dplyr::select(
          "id",
          "id_in",
          "nameCommon",
          "targetMin",
          "targetMax",
          "targetInitial"
        )
    }

    if (isTRUE(byCategory) & isTRUE(categoryOut)) {
      vars <- vars %>%
        dplyr::summarise(
          id = dplyr::first(.data$id),
          id_in = paste0(name_check, dplyr::first(.data$categoryID)),
          nameCommon = if (dataType == "SilentFeature") {
            paste0(dplyr::first(.data$category), " (n = ", dplyr::n(), ")")
          } else {
            dplyr::first(.data$category)
          },
          targetMin = min(.data$targetMin, na.rm = TRUE),
          targetMax = max(.data$targetMax, na.rm = TRUE),
          targetInitial = round(mean(.data$targetInitial, na.rm = TRUE)),
          .by = "category"
        )
    }
  }

  return(vars)
}


#' Build a variable metadata data frame for checkbox inputs
#'
#' Filters the feature dictionary to a given lock-in or lock-out type and
#' returns a tibble containing the information needed to build
#' \code{prettyCheckbox} widgets.
#'
#' @param id Character. Shiny module namespace ID used to prefix input IDs.
#' @param Dict Data frame. Feature dictionary (must contain columns
#'   \code{type}, \code{nameVariable}, \code{nameCommon}, \code{category}).
#' @param idType Character. The \code{type} value to filter \code{Dict} on
#'   (e.g. \code{"LockIn"} or \code{"LockOut"}).
#' @param name_check Character. Prefix for checkbox input IDs (e.g.
#'   \code{"checkLI_"}, \code{"checkLO_"}).
#' @param categoryOut Logical. If \code{TRUE} (default \code{FALSE}), include
#'   the \code{category} column in the output.
#'
#' @return A tibble with columns \code{id}, \code{id_in}, \code{nameCommon},
#'   and optionally \code{category}.
#'
#' @noRd
#'
fcreate_check <- function(
  id,
  Dict,
  idType,
  name_check = "check",
  categoryOut = FALSE
) {
  vars <- Dict %>%
    dplyr::filter(.data$type == idType) %>%
    dplyr::select(tidyselect::all_of(c(
      "nameCommon",
      "nameVariable",
      "category"
    ))) %>%
    dplyr::mutate(
      id = id,
      id_in = paste(name_check, .data$nameVariable, sep = "")
    )

  if (categoryOut == TRUE) {
    vars <- vars %>%
      dplyr::select("id", "id_in", "nameCommon", "category")
  } else {
    vars <- vars %>%
      dplyr::select("id", "id_in", "nameCommon")
  }

  return(vars)
}

#' Create a single \code{sliderInput} for a conservation feature
#'
#' Wraps \code{shiny::sliderInput()} with consistent label styling and step
#' size. Used internally by \code{fcustom_sliderCategory()}.
#'
#' @param id Character. Shiny module namespace ID.
#' @param id_in Character. The input ID (within the namespace) for this slider.
#' @param nameCommon Character. Display label shown above the slider.
#' @param targetMin Numeric. Minimum slider value (percentage, 0–100).
#' @param targetMax Numeric. Maximum slider value (percentage, 0–100).
#' @param targetInitial Numeric. Initial slider value (percentage, 0–100).
#'
#' @return A \code{sliderInput} tag.
#'
#' @noRd
#'
fcustom_slider <- function(
  id,
  id_in,
  nameCommon,
  targetMin,
  targetMax,
  targetInitial
) {
  shiny::sliderInput(
    inputId = shiny::NS(namespace = id, id = id_in),
    label = shiny::div(
      shiny::h5(nameCommon),
      style = "word-wrap: break-word; overflow-wrap: break-word; white-space: normal; width: 100%;"
    ),
    min = targetMin,
    max = targetMax,
    step = 5,
    value = targetInitial
  )
}


#' Build a list of sliders grouped by category
#'
#' Takes the output of \code{fcreate_vars()} and returns a list of Shiny tags
#' comprising category headers (h3), optional lock toggles, and individual
#' \code{sliderInput} widgets, ready to be passed into a \code{sidebarPanel}.
#'
#' @param varsIn Data frame. Output of \code{fcreate_vars()} containing
#'   columns \code{id}, \code{id_in}, \code{nameCommon}, \code{category},
#'   \code{categoryID}, \code{targetMin}, \code{targetMax},
#'   \code{targetInitial}.
#' @param labelNum Character or numeric. Section number prepended to category
#'   headings (e.g. \code{1} produces headings "1.1 Habitat", "1.2 Coral").
#' @param byCategory Logical. If \code{TRUE}, one slider per category is
#'   rendered (silent feature / bioregion sliders). No lock toggle is shown
#'   in this mode. Default \code{FALSE}.
#' @param labelCategory Logical. If \code{FALSE}, category headings are
#'   replaced with an invisible spacer (used in the two-column Compare layout).
#'   A lock toggle is still rendered below the spacer when
#'   \code{labelCategory = FALSE}, using \code{lock_prefix} and
#'   \code{lock_label}. Default \code{TRUE}. In both layouts the lock toggle is
#'   omitted for categories containing only one feature.
#' @param lock_prefix Character. Prefix for the lock toggle input IDs.
#'   The full ID is \code{paste0(lock_prefix, categoryID)}, e.g.
#'   \code{"lock_Habitat"} for the scenario module or
#'   \code{"lock1_Habitat"} / \code{"lock2_Habitat"} for the compare module.
#'   Default \code{"lock_"}.
#' @param lock_label Character. Label text shown next to the lock toggle.
#'   Default \code{"Lock targets"}. Use \code{"Lock Scenario 1 targets"} /
#'   \code{"Lock Scenario 2 targets"} in the two-column Compare layout.
#'
#' @return A list of Shiny tags.
#'
#' @noRd
#'
fcustom_sliderCategory <- function(
  varsIn,
  labelNum,
  byCategory = FALSE,
  labelCategory = TRUE,
  lock_prefix = "lock_",
  lock_label = "Lock targets"
) {
  if (is.null(varsIn) || nrow(varsIn) == 0) {
    return(NULL)
  }

  ctgs <- unique(varsIn$category)

  if (isFALSE(byCategory)) {
    shinyList <- vector("list", length = length(ctgs) * 2)

    for (ctg in seq_along(ctgs)) {
      feats <- varsIn %>%
        dplyr::filter(.data$category == ctgs[ctg]) %>%
        dplyr::select(-c("category", "categoryID"))

      cat_id <- varsIn %>%
        dplyr::filter(.data$category == ctgs[ctg]) %>%
        dplyr::pull(.data$categoryID) %>%
        dplyr::first()

      shinyList[ctg * 2] <- # times as many entries as you want to have for one category per list: here: title and sliders (=2); for example with gap between = 3
        list(purrr::pmap(feats, fcustom_slider))

      lock_id <- paste0(lock_prefix, cat_id)

      # Locking targets is meaningless with a single feature, so the toggle is
      # only built for categories with two or more sliders (NULL is dropped by
      # shiny::div()). fsetup_category_lock_observers() applies the same rule.
      lock_switch <- if (nrow(feats) > 1) {
        shinyWidgets::materialSwitch(
          inputId = shiny::NS(namespace = feats$id[1], id = lock_id),
          label = lock_label,
          value = FALSE,
          status = "primary"
        )
      }

      if (isTRUE(labelCategory)) {
        # Show category label above, lock toggle below
        shinyList[ctg * 2 - 1] <- list(
          shiny::div(
            shiny::h3(paste0(labelNum, ".", ctg, " ", ctgs[ctg])),
            lock_switch
          )
        )
      } else {
        # Invisible spacer heading to preserve column alignment, lock toggle below
        shinyList[ctg * 2 - 1] <- list(
          shiny::div(
            shiny::HTML("<h3>&nbsp;</h3>"),
            lock_switch
          )
        )
      }
    }
  } else {
    shinyList <- vector("list", length = length(ctgs))

    for (ctg in seq_along(ctgs)) {
      feats <- varsIn %>%
        dplyr::filter(.data$category == ctgs[ctg]) %>%
        dplyr::select(-"category")

      shinyList[ctg] <- list(purrr::pmap(feats, fcustom_slider))
    }
  }

  return(shinyList)
}


#' Build a list of checkboxes grouped by category
#'
#' Takes the output of \code{fcreate_check()} and returns a list of Shiny
#' tags comprising category sub-headings (h5) and individual
#' \code{prettyCheckbox} widgets (from \code{shinyWidgets}), ready to be
#' passed into a \code{sidebarPanel}.
#'
#' @param varsIn Data frame. Output of \code{fcreate_check()} containing
#'   columns \code{id}, \code{id_in}, \code{nameCommon}, \code{category}.
#' @param value Logical. Default checked state for all checkboxes.
#'   Default \code{FALSE}.
#' @param labelNum Character or numeric or \code{NULL}. If provided, prepended
#'   to category headings (e.g. \code{"3"} produces "3.1 MPAs"). Default
#'   \code{NULL} (no number prefix).
#'
#' @return A list of Shiny tags.
#'
#' @noRd
#'
fcustom_checkCategory <- function(varsIn, value = FALSE, labelNum = NULL) {
  if (nrow(varsIn) == 0) {
    return(NULL)
  }

  fcustom_checkbox <- function(id, id_in, nameCommon, value = FALSE) {
    shinyWidgets::prettyCheckbox(
      inputId = shiny::NS(namespace = id, id = id_in),
      label = nameCommon,
      value = value,
      thick = TRUE,
      animation = "pulse",
      status = "info"
    )
  }

  ctgs <- unique(varsIn$category)

  shinyList <- vector("list", length = length(ctgs) * 2)

  for (ctg in seq_along(ctgs)) {
    feats <- varsIn %>%
      dplyr::filter(.data$category == ctgs[ctg]) %>%
      dplyr::select(-"category")

    shinyList[ctg * 2] <- # times as many entries as you want to have for one category per list: here: title and sliders (=2); for example with gap between =3
      list(purrr::pmap(feats, fcustom_checkbox, value))

    if (is.null(labelNum)) {
      shinyList[ctg * 2 - 1] <- list(shiny::h5(
        ctgs[ctg]
      ))
    } else {
      shinyList[ctg * 2 - 1] <- list(shiny::h5(
        paste0(labelNum, ".", ctg, " ", ctgs[ctg])
      ))
    }
  }

  return(shinyList)
}

#' Fancy dropdown menu with categories
#'
#' Builds a grouped \code{selectInput} from the feature dictionary.  For
#' \code{Bioregion} rows the individual zone columns are collapsed to a single
#' entry per \code{categoryID}: the display label is the shared \code{category}
#' string and the value is the \code{categoryID} (which matches the combined
#' display column added by \code{fbuild_bioregion_display()}).  All other types
#' are listed individually as before.
#'
#' @param width Passed to \code{shiny::selectInput()}. Defaults to \code{"100\%"}
#'   so the widget fills its container correctly even when initialised inside a
#'   hidden element (e.g. \code{shinyjs::hidden}).
#'
#' @noRd
#'
create_fancy_dropdown <- function(id, id_in, Dict, width = "100%") {
  . <- NULL

  # For Bioregion rows: collapse to one entry per categoryID.
  # The value is the categoryID (= the combined display column name).
  # The display label is the shared category string.
  bioregion_entries <- Dict %>%
    dplyr::filter(.data$type == "Bioregion") %>%
    dplyr::distinct(.data$category, .data$categoryID) %>%
    dplyr::rename(nameCommon = "category", nameVariable = "categoryID")

  # For all other displayable types: keep individual rows.
  other_entries <- Dict %>%
    dplyr::filter(.data$type != "Bioregion") %>%
    dplyr::select("nameCommon", "nameVariable", "category")

  # Combine and build grouped list.
  combined <- dplyr::bind_rows(
    other_entries,
    bioregion_entries %>% dplyr::mutate(category = .data$nameCommon)
  )

  # Group order follows dplyr::group_by()'s handling of the grouping key:
  # when Dict$category is an ordered factor (see forder_dict_categories()),
  # groups are emitted in factor level order (the app's canonical category
  # order), not alphabetically. For plain character category columns this
  # falls back to alphabetical grouping, matching the historical behaviour.
  #
  # .x$category[1] returns a length-1 factor (not character) when category
  # is a factor; as.character() is required because purrr::map_chr() does
  # not coerce factors and would otherwise error.
  # NOTE: as.list(setNames(vals, nms)) is used instead of tibble::deframe()
  # because deframe() returns a named *vector*, and selectize.js (Shiny's
  # default select widget) re-sorts named vector elements alphabetically within
  # each optgroup — overriding the Dict row order. A named *list* is preserved
  # in insertion order by selectize.js, so Dict row order (controlled by
  # forder_dict_categories() and the CSV row sequence) is respected.
  featureList <- combined %>%
    dplyr::group_by(.data$category) %>%
    dplyr::group_split() %>%
    purrr::set_names(purrr::map_chr(., ~ as.character(.x$category[1]))) %>%
    purrr::map(~ as.list(setNames(.x$nameVariable, .x$nameCommon)))

  shiny::selectInput(
    inputId = shiny::NS(namespace = id, id = id_in),
    label = NULL,
    choices = featureList,
    multiple = FALSE,
    width = width
  )
}


#' Build the climate-smart approach controls (approach, percentile,
#' direction, refugia target)
#'
#' Renders the four climate-smart planning parameters
#' (\code{climate_change}, \code{percentile}, \code{direction},
#' \code{refugiaTarget}) as Shiny inputs, for use when
#' \code{options$visible_climateOptions} is \code{TRUE}. When this option is
#' \code{FALSE} (the default), these parameters stay fixed at their
#' deploy-time \code{options} values and this UI is never rendered.
#'
#' The whole panel is wrapped in \code{shinyjs::hidden()}: it is shown by the
#' server only once the user selects an actual climate layer in the
#' corresponding climate dropdown (see \code{fsetup_climate_option_observers()}
#' in \code{utils_server.R}). The \code{refugiaTarget} slider is nested in its
#' own \code{shinyjs::hidden()} wrapper because it has no effect on the
#' Percentile approach (\code{climate_change == 3}); it is shown/hidden by the
#' same server helper whenever the approach changes. The slider is displayed
#' as a 0-100 percentage (consistent with the \code{percentile} control and
#' the feature-target sliders), even though \code{options$refugiaTarget} and
#' the value ultimately passed to \code{spatialplanr} are on a 0-1 scale --
#' see the conversion in \code{fdefine_problem()}.
#'
#' @param id Character. Shiny module namespace ID (the raw module id string,
#'   matching the convention used by \code{create_fancy_dropdown()}).
#' @param options List. App options (from the deployment config), used to set
#'   each control's initial value (\code{options$climate_change},
#'   \code{options$percentile}, \code{options$direction},
#'   \code{options$refugiaTarget}).
#' @param suffix Character. Appended to each input ID: \code{""} for the
#'   Scenario module, \code{"1"} / \code{"2"} for the two Compare module
#'   panels. Default \code{""}.
#'
#' @return A Shiny tag (\code{div}) containing the four controls.
#'
#' @noRd
#'
fclimate_options_ui <- function(id, options, suffix = "") {
  panel_id <- shiny::NS(
    namespace = id,
    id = paste0("climateOptionsPanel", suffix)
  )
  refugia_wrapper_id <- shiny::NS(
    namespace = id,
    id = paste0("refugiaTargetWrapper", suffix)
  )

  shinyjs::hidden(
    shiny::div(
      id = panel_id,
      shiny::selectInput(
        inputId = shiny::NS(
          namespace = id,
          id = paste0("climate_change", suffix)
        ),
        label = "Climate-smart approach",
        choices = c(
          "Climate Priority Area (CPA)" = "1",
          "Feature" = "2",
          "Percentile" = "3"
        ),
        selected = as.character(options$climate_change %||% 1)
      ),
      shiny::sliderInput(
        inputId = shiny::NS(namespace = id, id = paste0("percentile", suffix)),
        label = "Percentile",
        min = 0,
        max = 100,
        step = 1,
        value = options$percentile %||% 5
      ),
      shiny::selectInput(
        inputId = shiny::NS(namespace = id, id = paste0("direction", suffix)),
        label = "Direction",
        choices = c(
          "High values are refugia" = "1",
          "Low values are refugia" = "-1"
        ),
        selected = as.character(options$direction %||% -1)
      ),
      shinyjs::hidden(
        shiny::div(
          id = refugia_wrapper_id,
          shiny::sliderInput(
            inputId = shiny::NS(
              namespace = id,
              id = paste0("refugiaTarget", suffix)
            ),
            label = "Refugia target (%)",
            min = 0,
            max = 100,
            step = 5,
            # options$refugiaTarget is stored on a 0-1 scale (the scale
            # spatialplanr expects); the slider displays it as a 0-100
            # percentage, consistent with the percentile control. The
            # reverse conversion happens in fdefine_problem().
            value = (options$refugiaTarget %||% 1) * 100
          )
        )
      )
    )
  )
}


#' Build the objective function controls (objective dropdown and budget)
#'
#' Renders the objective function selector (\code{obj_func<suffix>}) and the
#' budget input (\code{budget<suffix>}) as Shiny inputs, for use when
#' \code{options$visible_objectiveOptions} is \code{TRUE}. When this option is
#' \code{FALSE} (the default), the objective stays fixed at the deploy-time
#' \code{options$obj_func} value and this UI is never rendered (the static
#' \code{switchMinShortfall} / \code{switchMinSet} divs are used instead).
#'
#' The budget input is wrapped in \code{shinyjs::hidden()}: it is shown by the
#' server only while "Minimum shortfall" is selected (see
#' \code{fsetup_objective_option_observers()} in \code{utils_server.R}). The
#' input ids match what \code{fdefine_problem()} reads
#' (\code{obj_func<compare_id>} and \code{budget<compare_id>}).
#'
#' @param id Character. Shiny module namespace ID (the raw module id string,
#'   matching the convention used by \code{create_fancy_dropdown()}).
#' @param options List. App options (from the deployment config); the
#'   dropdown's initial value is \code{options$obj_func}.
#' @param suffix Character. Appended to each input ID: \code{""} for the
#'   Scenario module, \code{"1"} / \code{"2"} for the two Compare module
#'   panels. Default \code{""}.
#'
#' @return A Shiny tag (\code{div}) containing the dropdown and budget input.
#'
#' @noRd
#'
fobjective_options_ui <- function(id, options, suffix = "") {
  shiny::div(
    shiny::selectInput(
      inputId = shiny::NS(namespace = id, id = paste0("obj_func", suffix)),
      label = NULL,
      choices = c(
        "Minimum set" = "min_set",
        "Minimum shortfall" = "min_shortfall"
      ),
      selected = options$obj_func %||% "min_set"
    ),
    shinyjs::hidden(
      shiny::div(
        id = shiny::NS(
          namespace = id,
          id = paste0("objectiveBudgetPanel", suffix)
        ),
        shiny::p(
          "Minimum shortfall minimises the overall shortfall for the targets
           while staying within a fixed budget. Choose the total budget (% of
           cost layer) for your analysis."
        ),
        shiny::numericInput(
          inputId = shiny::NS(namespace = id, id = paste0("budget", suffix)),
          label = NULL,
          value = 30,
          min = 0,
          max = 100,
          width = "50%"
        )
      )
    )
  )
}


#' Build the per-problem sidebar metadata for one MOO problem
#'
#' Single source of truth for the slider metadata of problem \code{i} in the
#' multi-objective (MOO) Scenario sidebar. It is called by BOTH the UI
#' builder (\code{fmoo_problem_tab_ui()}) and the server observers
#' (\code{fsetup_moo_problem_observers()}) so the input-id prefixes cannot
#' drift apart. This matters because \code{fget_targets_expanded()} derives
#' the silent / bioregion prefixes from the base prefix (\code{"sli<i>_"}) and
#' would silently read zeros if they were inconsistent.
#'
#' Computed on the fly from \code{Dict} (rather than pre-baked into the
#' deployment config), so MOO needs no config schema change. Constraints
#' (lock-in / lock-out) are shared by all problems and are NOT part of this
#' list.
#'
#' @param id Character. Shiny module namespace ID (raw module id string).
#' @param Dict Data frame. Feature dictionary (see \code{fcreate_vars()}).
#' @param i Integer or character. Problem index (1..N).
#'
#' @return A named list: \code{slider_vars}, \code{slider_varsSilent},
#'   \code{slider_varsBioR} (data frames from \code{fcreate_vars()}), plus the
#'   character prefixes \code{lock_prefix} (category lock toggles),
#'   \code{lock_silent_id} and \code{lock_bioregion_id}.
#'
#' @noRd
#'
fmoo_sidebar_vars <- function(id, Dict, i) {
  list(
    slider_vars = fcreate_vars(
      id,
      Dict,
      paste0("sli", i, "_"),
      categoryOut = TRUE,
      byCategory = FALSE
    ),
    slider_varsSilent = fcreate_vars(
      id,
      Dict,
      paste0("silent_sli", i, "_"),
      categoryOut = TRUE,
      byCategory = TRUE,
      dataType = "SilentFeature"
    ),
    slider_varsBioR = fcreate_vars(
      id,
      Dict,
      paste0("bioregion_sli", i, "_"),
      categoryOut = TRUE,
      byCategory = TRUE,
      dataType = "Bioregion"
    ),
    lock_prefix = paste0("lock", i, "_"),
    lock_silent_id = paste0("lock_silent", i),
    lock_bioregion_id = paste0("lock_bioregion", i)
  )
}


#' Build the sidebar tab for one problem in the multi-objective UI
#'
#' Assembles the existing building blocks into one \code{tabPanel} holding
#' everything that is per-problem: reset button, feature targets (plus silent
#' / bioregion sections when \code{Dict} has them), cost layer, optional
#' climate-smart settings and the objective function. Constraints are shared
#' by all problems and live in the "MOO Settings" tab (see
#' \code{fmoo_settings_tab_ui()}), so only an explanatory note appears here.
#'
#' The silent / bioregion / climate sections are rendered at build time from
#' \code{Dict} and \code{options} (no \code{shinyjs} show/hide), so this tab
#' does not depend on \code{fapply_ui_switches()}. The objective controls are
#' ALWAYS rendered (independent of \code{options$visible_objectiveOptions}),
#' since per-problem objectives are the point of MOO.
#'
#' @param id Character. Shiny module namespace ID (raw module id string).
#' @param Dict Data frame. Feature dictionary.
#' @param options List. App options (from the deployment config).
#' @param problem_index Integer. Problem index (1..N); used as the input-id
#'   suffix.
#'
#' @return A \code{shiny::tabPanel}.
#'
#' @noRd
#'
fmoo_problem_tab_ui <- function(id, Dict, options, problem_index) {
  i <- as.character(problem_index)
  vars <- fmoo_sidebar_vars(id, Dict, i)
  ns <- shiny::NS(id)

  n_silent <- nrow(vars$slider_varsSilent)
  n_bioregion <- nrow(vars$slider_varsBioR)
  n_cats <- length(unique(vars$slider_vars$category))
  n_silent_cats <- length(unique(vars$slider_varsSilent$category))

  # Section numbers follow the preceding sections with no gaps:
  # 1 targets, 2 cost, [3 climate], then objective.
  climate_on <- isTRUE(options$include_climateChange)
  obj_num <- if (climate_on) 4 else 3

  shiny::tabPanel(
    title = paste("Problem", i),
    value = paste0("moo_problem", i),
    shiny::h2("1. Select Feature Targets"),
    shiny::actionButton(
      ns(paste0("resetSlider", i)),
      "Reset All Features",
      width = "100%",
      class = "btn btn-outline-primary",
      style = "display: block; margin-left: auto; margin-right: auto; padding:4px; font-size:120%"
    ),
    shiny::hr(style = "border-top: 1px solid #000000;"),
    fcustom_sliderCategory(
      vars$slider_vars,
      labelNum = 1,
      byCategory = FALSE,
      lock_prefix = vars$lock_prefix
    ),
    if (n_silent > 0) {
      shiny::div(
        shiny::h3(paste0("1.", n_cats + 1, " Grouped Features")),
        shinyWidgets::materialSwitch(
          inputId = ns(vars$lock_silent_id),
          label = "Lock targets",
          value = FALSE,
          status = "primary"
        ),
        fcustom_sliderCategory(
          vars$slider_varsSilent,
          labelNum = 1,
          byCategory = TRUE
        )
      )
    },
    if (n_bioregion > 0) {
      shiny::div(
        shiny::h3(paste0("1.", n_cats + n_silent_cats + 1, " Bioregions")),
        shinyWidgets::materialSwitch(
          inputId = ns(vars$lock_bioregion_id),
          label = "Lock targets",
          value = FALSE,
          status = "primary"
        ),
        fcustom_sliderCategory(
          vars$slider_varsBioR,
          labelNum = 1,
          byCategory = TRUE
        )
      )
    },
    shiny::hr(style = "border-top: 1px solid #000000;"),
    shiny::h2("2. Select Cost Layer"),
    create_fancy_dropdown(
      id,
      paste0("costid", i),
      Dict %>% dplyr::filter(.data$type == "Cost")
    ),
    if (climate_on) {
      shiny::div(
        shiny::h2("3. Climate-smart"),
        shiny::p("Should the spatial plan be made climate-smart?"),
        shiny::p(
          "NOTE: This will slow down the analysis significantly. Be patient."
        ),
        create_fancy_dropdown(
          id = id,
          id_in = paste0("climateid", i),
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
          fclimate_options_ui(id = id, options = options, suffix = i)
        }
      )
    },
    shiny::h2(paste0(obj_num, ". Objective Function")),
    fobjective_options_ui(id = id, options = options, suffix = i),
    if (isTRUE(options$include_lockedArea)) {
      shiny::p(
        shiny::em(
          "Constraints (lock-in / lock-out areas) apply to all problems and are set in the MOO Settings tab."
        )
      )
    },
    shiny::br(),
    shiny::br()
  )
}


#' Summary of a problem's objective and cost layer
#'
#' Shown at the top of the MOO Settings tab so the user can see each problem's
#' set-up next to its priority. The "Objective" and "Cost" labels are bold and
#' each is on its own line. Pure function (no reactive context) so it can be
#' unit tested. Text comes from inputs/Dict and is HTML-escaped.
#'
#' @param obj_func Character. \code{"min_set"} or \code{"min_shortfall"}
#'   (\code{NULL} is treated as \code{"min_set"}).
#' @param budget Numeric. Budget (percent); only shown for
#'   \code{"min_shortfall"}.
#' @param cost_id Character. Cost column name (\code{nameVariable} in Dict).
#' @param Dict Data frame. Feature dictionary, used for the cost label.
#'
#' @return A \code{shiny::tagList} with one \code{div} per line.
#'
#' @noRd
#'
fmoo_problem_summary <- function(obj_func, budget, cost_id, Dict) {
  obj_txt <- if (identical(obj_func, "min_shortfall")) {
    paste0(
      "Minimum shortfall",
      if (!is.null(budget) && !is.na(budget)) {
        paste0(" (budget ", budget, "%)")
      }
    )
  } else {
    "Minimum set"
  }

  cost_txt <- NULL
  if (!is.null(cost_id) && length(cost_id) == 1 && !is.na(cost_id)) {
    cost_txt <- Dict %>%
      dplyr::filter(.data$nameVariable == cost_id) %>%
      dplyr::pull("nameCommon")
    cost_txt <- if (length(cost_txt) == 0) cost_id else cost_txt[[1]]
  }

  shiny::tagList(
    shiny::div(shiny::strong("Objective:"), " ", obj_txt),
    if (!is.null(cost_txt)) {
      shiny::div(shiny::strong("Cost:"), " ", cost_txt)
    }
  )
}


#' Build the Single / Multiple objective toggle section
#'
#' Shown at the top of the Scenario sidebar only when
#' \code{options$include_moo} is \code{TRUE}. The choice (input id
#' \code{moo_mode}: \code{"single"} or \code{"multi"}) decides which sidebar
#' is visible and which solve path Run Analysis uses. Single is the default.
#'
#' @param id Character. Shiny module namespace ID (raw module id string).
#'
#' @return A \code{shiny::div}.
#'
#' @noRd
#'
fmoo_mode_toggle_ui <- function(id) {
  ns <- shiny::NS(id)

  shiny::div(
    shiny::h2("Optimisation Type"),
    shiny::p(
      "Choose whether to plan with a single objective, or to combine ",
      "multiple objectives (problems) that are solved in priority order. ",
      "Settings for each type are kept separately."
    ),
    shinyWidgets::radioGroupButtons(
      inputId = ns("moo_mode"),
      label = NULL,
      choices = c(
        "Single-objective" = "single",
        "Multiple-objective" = "multi"
      ),
      selected = "single",
      justified = TRUE,
      status = "primary"
    ),
    shiny::hr(style = "border-top: 1px solid #000000;")
  )
}


#' Build the "MOO Settings" sidebar tab for the multi-objective UI
#'
#' Holds the settings shared by all problems:
#' \itemize{
#'   \item the approach dropdown (\code{moo_approach}; currently only
#'     "Hierarchical"), initial value \code{options$moo_approach};
#' \item one block per problem: a live summary of its objective and cost
#' layer (\code{htmlOutput} \code{moo_summary<i>}, filled by the server)
#'     and its priority dropdown (\code{moo_priority<i>}, choices 1..N, 1 =
#'     solved first, default \code{i} = tab order);
#'   \item N - 1 tolerance inputs (\code{moo_rel_tol<k>}, k = 1..N-1), indexed
#'     by solve (priority) position: how much worse (0-1) the objective of the
#'     k-th solved problem may become to improve the next. Initial value
#'     \code{options$moo_default_rel_tol} (default 0.05). Built with
#'     \code{shinyWidgets::autonumericInput()} so values outside 0-1 cannot be
#'     typed; a cleared box sends \code{NULL}, which the server replaces with
#'     the default;
#'   \item the constraints (lock-in / lock-out checkboxes, ids
#'     \code{checkmLI_*} / \code{checkmLO_*}, i.e. \code{num = "m"} for
#'     \code{get_lockIn()}; distinct from the single-objective sidebar's
#'     \code{checkLI_*} / \code{checkLO_*} because both sidebars are rendered);
#'     prioritizr unions the locked constraints of every sub-problem, so they
#'     are set once here rather than per problem.
#' }
#'
#' The Constraints section is rendered at build time only when
#' \code{options$include_lockedArea} is \code{TRUE} (no \code{shinyjs}
#' show/hide).
#'
#' @param id Character. Shiny module namespace ID (raw module id string).
#' @param Dict Data frame. Feature dictionary.
#' @param options List. App options (from the deployment config).
#' @param N Integer. Number of problems (2 or 3); N - 1 tolerance inputs are
#'   created.
#'
#' @return A \code{shiny::tabPanel}.
#'
#' @noRd
#'
fmoo_settings_tab_ui <- function(id, Dict, options, N) {
  ns <- shiny::NS(id)
  default_rel_tol <- options$moo_default_rel_tol %||% 0.05

  check_lockIn <- fcreate_check(
    id,
    Dict,
    "LockIn",
    "checkmLI_",
    categoryOut = TRUE
  )
  check_lockOut <- fcreate_check(
    id,
    Dict,
    "LockOut",
    "checkmLO_",
    categoryOut = TRUE
  )

  shiny::tabPanel(
    title = "MOO Settings",
    value = "moo_settings",
    shiny::h2("Approach"),
    shiny::selectInput(
      inputId = ns("moo_approach"),
      label = NULL,
      choices = c("Hierarchical" = "hier"),
      selected = options$moo_approach %||% "hier"
    ),
    shiny::p(
      "Problems are solved in priority order: priority 1 is solved first. ",
      "The result shown is the solution to the lowest-priority (last solved) problem."
    ),
    shiny::h3("Problems and priorities"),
    purrr::map(
      seq_len(N),
      \(i) {
        shiny::div(
          shiny::strong(paste0("Problem ", i)),
          shiny::htmlOutput(ns(paste0("moo_summary", i))),
          shiny::selectInput(
            inputId = ns(paste0("moo_priority", i)),
            label = "Set Priority (1 = solved first)",
            choices = seq_len(N),
            selected = i,
            width = "50%"
          )
        )
      }
    ),
    shiny::p(
      shiny::em(
        "Targets (Minimum set) and budgets (Minimum shortfall) of every ",
        "problem apply in every stage, so the combined problems must be ",
        "jointly feasible. Tolerances only relax the objective of a problem ",
        "that has already been solved."
      )
    ),
    shiny::h3("Tolerances"),
    shiny::p(
      "How much worse (0-1) the objective of a problem may become so that the ",
      "next problem can be improved. 0 allows no loss; 0.1 allows up to 10% worse."
    ),
    purrr::map(
      seq_len(N - 1),
      \(i) {
        shinyWidgets::autonumericInput(
          inputId = ns(paste0("moo_rel_tol", i)),
          label = paste0(
            "Tolerance after solving the priority ",
            i,
            " problem"
          ),
          value = default_rel_tol,
          minimumValue = 0,
          maximumValue = 1,
          decimalPlaces = 2,
          emptyInputBehavior = "null",
          align = "left",
          width = "50%"
        )
      }
    ),
    shiny::hr(style = "border-top: 1px solid #000000;"),
    if (isTRUE(options$include_lockedArea)) {
      shiny::div(
        shiny::h2("Constraints"),
        shiny::p(
          "You can also lock-in or lock-out some pre-defined areas to ensure they are either specifically included (lock-in) or excluded (lock-out) from the protected area. These constraints apply to all problems."
        ),
        if (nrow(check_lockIn) > 0) {
          shiny::h3("Locked-In Areas")
        },
        fcustom_checkCategory(check_lockIn),
        if (nrow(check_lockOut) > 0) {
          shiny::h3("Locked-Out Areas")
        },
        fcustom_checkCategory(check_lockOut)
      )
    },
    shiny::br(),
    shiny::br()
  )
}
