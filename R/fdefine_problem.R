#' Define conservation problem for shinyplanr
#'
#' Constructs a \code{prioritizr} problem object from user-selected targets,
#' spatial data, and options. Handles minimum-set and minimum-shortfall
#' objective functions, optional climate-smart approaches, and locked-in /
#' locked-out constraints.
#'
#' @param targets Data frame. Feature-target pairs with columns \code{feature}
#'   (character, matching column names in \code{raw_sf}) and \code{target}
#'   (numeric, 0–1 scale). Typically the output of
#'   \code{fget_targets_expanded()}.
#' @param raw_sf An \code{sf} object containing all feature and cost columns
#'   as well as planning unit geometries.
#' @param options List. App-level options (from the deployment config), including
#'   \code{obj_func} (\code{"min_set"} or \code{"min_shortfall"}),
#'   \code{climate_change} (integer, 0–3), \code{percentile},
#'   \code{direction}, and \code{refugiaTarget}. \code{obj_func} and the four
#'   climate-smart parameters are used as the fallback whenever the
#'   corresponding Shiny input is \code{NULL} -- see \code{input} below.
#' @param input Shiny input object. Used to read cost, climate, budget, and
#'   lock-in/lock-out input values. When \code{options$visible_objectiveOptions}
#'   is \code{TRUE}, the objective function (\code{obj_func<compare_id>}) and
#'   budget (\code{budget<compare_id>}) are rendered as live sidebar controls
#'   (see \code{fobjective_options_ui()}) and \code{input$obj_func<compare_id>}
#'   takes precedence over \code{options$obj_func} (via the \code{\%||\%}
#'   fallback operator). When \code{options$visible_climateOptions}
#'   is \code{TRUE}, the climate-smart parameters (\code{climate_change},
#'   \code{percentile}, \code{direction}, \code{refugiaTarget}, each suffixed
#'   with \code{compare_id}) are rendered as live sidebar controls (see
#'   \code{fclimate_options_ui()}) and take precedence over \code{options}
#'   (via the \code{\%||\%} fallback operator); otherwise they fall back to
#'   the fixed \code{options} values. Note: \code{input$refugiaTarget} is on
#'   a 0-100 scale (matching the slider shown to users), while
#'   \code{options$refugiaTarget} and the value ultimately passed to
#'   \code{spatialplanr} are on a 0-1 scale -- the 0-100 -> 0-1 conversion
#'   happens internally.
#' @param name_check Character. Prefix for slider input IDs. Default
#'   \code{"sli_"} (Scenario module). Compare module passes \code{"sli1_"} or
#'   \code{"sli2_"} explicitly.
#' @param clim_input Character. Value of the climate dropdown input. Pass
#'   \code{"NA"} (as a string) when climate-smart planning is not selected.
#' @param compare_id Character. Suffix appended to input IDs when called from
#'   the Comparison module (e.g. \code{""} for Scenario, \code{"1"} or
#'   \code{"2"} for the two Compare panels). Under multi-objective
#'   optimisation (MOO) it is the problem index (\code{"1"}..\code{"N"}).
#'   Default \code{""}.
#' @param lock_id Character. Suffix used to look up the lock-in / lock-out
#'   inputs (\code{check<lock_id>LI_*} / \code{check<lock_id>LO_*}). Defaults
#'   to \code{compare_id}. Under MOO the constraints are shared by all
#'   problems and are unsuffixed, so MOO callers pass \code{lock_id = ""}.
#' @param add_solver Logical. If \code{TRUE} (default) the default solver is
#'   attached to the problem. MOO sub-problems pass \code{FALSE} because the
#'   solver must be attached to the \code{multi_problem()} wrapper instead
#'   (prioritizr ignores, with a warning, solvers on individual sub-problems).
#'
#' @return A \code{prioritizr} problem object ready for solving.
#'
#' @noRd
#'

fdefine_problem <- function(
  targets,
  raw_sf,
  options,
  input,
  name_check = "sli_",
  clim_input,
  compare_id = "",
  lock_id = compare_id,
  add_solver = TRUE
) {
  # Note on clim_input: this argument is checked with
  # is.null(clim_input) || is.na(clim_input) || clim_input == "NA" below.
  # input$climateid is read separately as clim_col. The two are consistent —
  # clim_input is the sentinel value that signals "no climate-smart planning",
  # while clim_col is the actual column name string used when climate is active.

  # Create sf object with features/cost -------------------------------------
  # Note: geometry is sticky in sf — dplyr::select() always retains it
  # automatically. Explicitly naming "geometry" in all_of() treats it as a
  # regular column, which corrupts the sf_column attribute on plain-data.frame-
  # backed sf objects (e.g. those built via st_set_geometry() in setup scripts).
  out_sf <- raw_sf %>%
    dplyr::select(
      tidyselect::all_of(c(
        targets$feature,
        input[[paste0("costid", compare_id)]]
      ))
    )

  # Create options for climate-smart ----
  if (is.null(clim_input) || is.na(clim_input) || clim_input == "NA") {
    # Not Climate-smart
    p_dat <- out_sf # Create the problem data. Nothing more needed if not climate-smart
  } else {
    # Climate-smart

    # Add climate data and run climate approach --------------------------------------------------------

    # Validate that climate column exists in raw_sf
    clim_col <- input[[paste0("climateid", compare_id)]]

    # Resolve the four climate-smart parameters: prefer live Shiny inputs
    # (rendered only when options$visible_climateOptions is TRUE -- see
    # fclimate_options_ui() / fsetup_climate_option_observers()), falling
    # back to the fixed deploy-time options value otherwise. Inputs are
    # selectInput/sliderInput values, so numeric ones are coerced explicitly.
    climate_change <- as.numeric(
      input[[paste0("climate_change", compare_id)]] %||% options$climate_change
    )
    climate_percentile <- as.numeric(
      input[[paste0("percentile", compare_id)]] %||% options$percentile
    )
    climate_direction <- as.numeric(
      input[[paste0("direction", compare_id)]] %||% options$direction
    )
    # refugiaTarget is stored in options on a 0-1 scale (the scale
    # spatialplanr expects), but the live slider (fclimate_options_ui())
    # displays/accepts a 0-100 percentage for consistency with the
    # percentile control -- convert it back to 0-1 here when it came from
    # the input; the options fallback is already on the 0-1 scale.
    refugiaTarget_input <- input[[paste0("refugiaTarget", compare_id)]]
    climate_refugiaTarget <- if (!is.null(refugiaTarget_input)) {
      as.numeric(refugiaTarget_input) / 100
    } else {
      as.numeric(options$refugiaTarget)
    }

    if (!clim_col %in% names(raw_sf)) {
      warning(paste0(
        "Climate column '",
        clim_col,
        "' not found in spatial data. Proceeding without climate-smart planning."
      ))
      p_dat <- out_sf
    } else {
      # Pass raw_sf directly with metric_col so spatialplanr can select the
      # correct column internally. This avoids creating a throwaway climate_sf
      # object with a hard-coded "metric" column name.
      if (climate_change == 1) {
        # CPA approach
        CS_Approach <- spatialplanr::splnr_climate_priorityAreaApproach(
          features = out_sf %>%
            dplyr::select(-input[[paste0("costid", compare_id)]]), # out_sf without cost
          metric = raw_sf %>% dplyr::select(dplyr::all_of(clim_col)), # geometry is sticky
          metric_col = clim_col,
          percentile = climate_percentile,
          targets = targets,
          direction = climate_direction,
          refugiaTarget = climate_refugiaTarget
        )
      } else if (climate_change == 2) {
        # feature approach
        CS_Approach <- spatialplanr::splnr_climate_featureApproach(
          features = out_sf %>%
            dplyr::select(-input[[paste0("costid", compare_id)]]), # out_sf without cost
          metric = raw_sf %>% dplyr::select(dplyr::all_of(clim_col)), # geometry is sticky
          metric_col = clim_col,
          percentile = climate_percentile,
          targets = targets,
          direction = climate_direction,
          refugiaTarget = climate_refugiaTarget
        )
      } else if (climate_change == 3) {
        # percentile approach
        CS_Approach <- spatialplanr::splnr_climate_percentileApproach(
          features = out_sf %>%
            dplyr::select(-input[[paste0("costid", compare_id)]]), # out_sf without cost
          metric = raw_sf %>% dplyr::select(dplyr::all_of(clim_col)), # geometry is sticky
          metric_col = clim_col,
          percentile = climate_percentile,
          targets = targets,
          direction = climate_direction
        )
      }

      # Get targets
      targets <- CS_Approach$Targets # New targets df with CS targets

      # Create p_dat and add cost column back in.
      cost_col <- input[[paste0("costid", compare_id)]]
      clim_col_j <- input[[paste0("climateid", compare_id)]]

      # Build a plain data frame of the columns to attach, keyed by row position
      join_cols <- raw_sf %>%
        sf::st_drop_geometry() %>%
        dplyr::select(dplyr::all_of(c(cost_col, clim_col_j))) %>%
        dplyr::mutate(.row_id = dplyr::row_number())

      p_dat <- CS_Approach$Features %>%
        dplyr::mutate(.row_id = dplyr::row_number()) %>%
        dplyr::left_join(join_cols, by = ".row_id") %>%
        dplyr::select(-".row_id")

      # Sanity check: row count must not have changed
      n_features <- nrow(CS_Approach$Features)
      if (nrow(p_dat) != n_features) {
        stop(paste0(
          "Row-count mismatch after joining cost/climate columns. ",
          "CS_Approach$Features has ",
          n_features,
          " rows but p_dat has ",
          nrow(p_dat),
          " rows. ",
          "This indicates a bug in the join logic."
        ))
      }
    } # End else block for valid climate column
  } # End climate data analysis

  f_no <- fCheckFeatureNo(p_dat) # Check number of features

  ## Set up problem -------------------------------------------------

  if (f_no == 1) {
    # If geometry is the only column

    shinyalert::shinyalert(
      "Error",
      "No features have been selected. You can't run a spatial prioritization without any features.",
      type = "error",
      callbackR = shinyjs::runjs("window.scrollTo(0, 0)")
    )

    p_dat <- p_dat %>%
      dplyr::mutate(DummyVar = 1)

    p1 <- prioritizr::problem(p_dat, "DummyVar", cost_column = "DummyVar") %>%
      prioritizr::add_min_set_objective() %>%
      prioritizr::add_relative_targets(0) %>%
      prioritizr::add_binary_decisions()
  }

  ## Set Objective Functions -----------------------------------------------------

  # Prefer the live objective dropdown (rendered only when
  # options$visible_objectiveOptions is TRUE -- see fobjective_options_ui()),
  # falling back to the fixed deploy-time value otherwise.
  obj_func <- input[[paste0("obj_func", compare_id)]] %||% options$obj_func

  if (obj_func == "min_set") {
    p1 <- prioritizr::problem(
      x = p_dat,
      features = targets$feature, # targets ensures the features are in the correct order
      cost_column = input[[paste0("costid", compare_id)]]
    ) %>%
      prioritizr::add_min_set_objective() %>%
      prioritizr::add_relative_targets(targets$target) %>%
      prioritizr::add_binary_decisions()
  } else if (obj_func == "min_shortfall") {
    # Calculate total value of current cost layer.
    # Note: fdefine_problem() is called inside solution(), which is bound to
    # input$analyse. total_cost is therefore already only recalculated when the
    # user clicks Analyse. A separate reactive would require passing total_cost
    # as an argument here, adding complexity for negligible performance gain.
    total_cost <- p_dat %>%
      sf::st_drop_geometry() %>%
      dplyr::select(input[[paste0("costid", compare_id)]]) %>%
      dplyr::pull() %>%
      sum()

    # Get budget value - use budget1/budget2 for comparison module, budget for scenario module
    budget_id <- if (compare_id == "") {
      "budget"
    } else {
      paste0("budget", compare_id)
    }
    budget_value <- input[[budget_id]]

    p1 <- prioritizr::problem(
      x = p_dat,
      features = targets$feature, # targets ensures the features are in the correct order
      cost_column = input[[paste0("costid", compare_id)]]
    ) %>%
      prioritizr::add_min_shortfall_objective(
        budget = (budget_value / 100) * total_cost
      ) %>% # Create budget from total_cost and %
      prioritizr::add_relative_targets(targets$target) %>%
      prioritizr::add_binary_decisions()
  } # End objective function selection

  # The solver is attached last (after the objective), and skipped for MOO
  # sub-problems -- see add_solver above.
  if (add_solver) {
    p1 <- p1 %>% prioritizr::add_default_solver(verbose = TRUE)
  }

  ## Do Locked In Regions ----------------------------------------------------

  LI <- get_lockIn(input, num = lock_id)

  if (length(LI) > 0) {
    p1 <- purrr::reduce(
      LI,
      \(prob, li) {
        prob %>% prioritizr::add_locked_in_constraints(as.logical(raw_sf[[li]]))
      },
      .init = p1
    )
  }

  ## Do Locked Out Regions ----------------------------------------------------

  LO <- get_lockOut(input, num = lock_id)

  if (length(LO) > 0) {
    p1 <- purrr::reduce(
      LO,
      \(prob, lo) {
        prob %>%
          prioritizr::add_locked_out_constraints(as.logical(raw_sf[[lo]]))
      },
      .init = p1
    )
  }

  rm(p_dat)

  return(p1)
}
