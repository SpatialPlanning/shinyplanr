#' Add a multi-objective approach to a multi_problem
#'
#' Dispatcher on the \code{approach} string so that further approaches (e.g.
#' \code{"ref_point"}, \code{"wtd_sum"}) are a new branch here plus new UI
#' controls, not a rewrite. Only the hierarchical approach is currently
#' supported.
#'
#' @param mp A \code{MultiConservationProblem} from
#'   \code{prioritizr::multi_problem()}.
#' @param approach Character. Approach name. Currently only \code{"hier"}.
#' @param rel_tol Numeric vector of length N - 1 (N = number of problems).
#'   Relative tolerance after solving each problem, in SOLVE (priority) order:
#'   \code{rel_tol[1]} applies after the first-solved problem (0 = no
#'   relaxation, 0.1 = up to 10 percent worse allowed). Used by \code{"hier"}.
#' @param priority \code{NULL} (default; problem order = priority order) or an
#'   integer vector of length N in prioritizr's convention, where a HIGHER
#'   value is solved FIRST. Used by \code{"hier"}.
#'
#' @return \code{mp} with the approach added.
#'
#' @noRd
#'
fbuild_moo_approach <- function(mp, approach, rel_tol, priority = NULL) {
  switch(
    approach,
    hier = prioritizr::add_hier_approach(
      mp,
      rel_tol = rel_tol,
      priority = priority,
      verbose = TRUE
    ),
    stop("Unknown MOO approach: ", approach, call. = FALSE)
  )
}


#' Define a multi-objective problem for shinyplanr
#'
#' Builds one \code{prioritizr} problem per problem tab with
#' \code{fdefine_problem()}, combines them with
#' \code{prioritizr::multi_problem()}, adds the chosen approach and attaches
#' the solver to the combined object. Problem \code{i} reads its inputs with
#' suffix \code{i} (\code{sli<i>_*}, \code{costid<i>}, \code{obj_func<i>},
#' ...). The lock-in / lock-out constraints are shared (ids
#' \code{checkmLI_*} / \code{checkmLO_*}, \code{lock_id = "m"}): they are
#' added to every sub-problem before combining, because constraints cannot be
#' added to a \code{multi_problem()} object.
#'
#' Priority is set by \code{priority}: user priority 1 is solved first (highest
#' priority) and priority N is solved last. The default is tab order. Solving
#' the returned object gives the solution of the lowest-priority (last solved)
#' problem.
#'
#' A problem is "empty" when all of its targets (features, grouped features
#' and bioregions) are zero. If any problem is empty, ONE alert naming the
#' empty problems is shown and \code{NULL} is returned.
#'
#' @param raw_sf An \code{sf} object with all feature, cost and climate
#'   columns plus the planning unit geometries.
#' @param options List. App-level options (deployment config).
#' @param input Shiny input object.
#' @param Dict Data frame. The feature dictionary.
#' @param N Integer. Number of problems (2 or 3).
#' @param rel_tol Numeric vector of length N - 1, indexed by solve position.
#'   See \code{fbuild_moo_approach()}.
#' @param approach Character. Approach name. Default \code{"hier"}.
#' @param priority Integer vector of length N. \code{priority[i]} is the
#'   user priority of problem \code{i} (1 = solved first). Must be a
#'   permutation of \code{1..N}; otherwise ONE alert is shown and \code{NULL}
#'   is returned. Default is tab order.
#'
#' @return A \code{MultiConservationProblem} ready to solve, or \code{NULL}
#'   if a problem is empty or the priorities are invalid.
#'
#' @noRd
#'
fdefine_multi_problem <- function(
  raw_sf,
  options,
  input,
  Dict,
  N,
  rel_tol,
  approach = "hier",
  priority = seq_len(N)
) {
  # Runtime guard: deployed apps may be pinned to an older prioritizr -------
  rlang::check_installed("prioritizr", version = "9.0.1")
  if (!"multi_problem" %in% getNamespaceExports("prioritizr")) {
    stop(
      "Multi-objective optimisation needs a version of prioritizr that ",
      "exports multi_problem() (>= 9.0.1).",
      call. = FALSE
    )
  }

  idx <- seq_len(N)

  # Priorities must be a permutation of 1..N (1 = solved first) ------------
  priority <- suppressWarnings(as.integer(priority))
  if (length(priority) != N || !setequal(priority, idx)) {
    shinyalert::shinyalert(
      "Error",
      paste0(
        "Each problem needs a unique priority from 1 to ",
        N,
        ". Please check the priorities in the MOO Settings tab."
      ),
      type = "error",
      callbackR = shinyjs::runjs("window.scrollTo(0, 0)")
    )
    return(NULL)
  }

  # Targets for every problem, read from the suffixed sliders ---------------
  targets_list <- purrr::map(
    idx,
    \(i) fget_targets_expanded(input, name_check = paste0("sli", i, "_"), Dict)
  )

  # Empty-problem validation: a problem with no feature above 0 -------------
  empty <- idx[purrr::map_lgl(
    targets_list,
    \(x) !any(x$target > 0, na.rm = TRUE)
  )]
  if (length(empty) > 0) {
    shinyalert::shinyalert(
      "Error",
      paste0(
        paste0("Problem ", empty, collapse = ", "),
        if (length(empty) == 1) " has " else " have ",
        "no features selected. Each problem needs at least one feature ",
        "with a target above 0."
      ),
      type = "error",
      callbackR = shinyjs::runjs("window.scrollTo(0, 0)")
    )
    return(NULL)
  }

  # One problem per tab. Solver is attached to the multi_problem, not here;
  # constraints are the shared MOO ones (lock_id = "m") --------------------
  problems <- purrr::map(idx, \(i) {
    clim_val <- input[[paste0("climateid", i)]]
    if (is.null(clim_val) || length(clim_val) == 0 || clim_val == "") {
      clim_val <- "NA"
    }
    fdefine_problem(
      targets = targets_list[[i]],
      raw_sf = raw_sf,
      options = options,
      input = input,
      name_check = paste0("sli", i, "_"),
      clim_input = clim_val,
      compare_id = as.character(i),
      lock_id = "m",
      add_solver = FALSE
    )
  })

  # multi_problem() takes base `...` (no tidy dots), so splice with do.call().
  # prioritizr solves the HIGHEST priority value first, so invert the user's
  # priority (1 = first) ---------------------------------------------------
  mp <- do.call(
    prioritizr::multi_problem,
    c(unname(problems), list(problem_names = paste("Problem", idx)))
  ) %>%
    fbuild_moo_approach(approach, rel_tol, priority = N + 1L - priority)

  # moo_time_limit must be a positive whole number of seconds (or NULL)
  time_limit <- options$moo_time_limit
  if (is.null(time_limit)) {
    mp %>% prioritizr::add_default_solver(verbose = TRUE)
  } else {
    mp %>%
      prioritizr::add_default_solver(
        verbose = TRUE,
        time_limit = as.integer(time_limit)
      )
  }
}
