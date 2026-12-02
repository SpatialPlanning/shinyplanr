# tests/testthat/test-solvers.R
#
# Tests for fsolve_problem(), fsolve_with_log(), and fdefine_problem().
# All three are internal (@noRd) functions accessed via :::.
#
# Key constraint: fsolve_problem() and fdefine_problem() call
#   shinyalert::shinyalert(callbackR = shinyjs::runjs(...))
# R evaluates callbackR eagerly (before shinyalert is called), so
# shinyjs::runjs fires immediately and crashes outside a Shiny session.
# We mock both shinyjs::runjs and shinyalert::shinyalert for the entire
# file using local_mocked_bindings() at the top level of each test.
# A helper wraps this so every test gets the mocks automatically.

# ---------------------------------------------------------------------------
# Skip entire file if no solver backend is available.
# prioritizr::add_default_solver() requires at least one of: highs, gurobi,
# rcbc, cplexAPI, lpsymphony, Rsymphony.  Without any solver the tests cannot
# run and would produce misleading failures.
# ---------------------------------------------------------------------------
solver_available <- any(vapply(
  c("highs", "gurobi", "rcbc", "cplexAPI", "lpsymphony", "Rsymphony"),
  requireNamespace,
  logical(1L),
  quietly = TRUE
))
if (!solver_available) {
  skip("No solver backend available (need highs, gurobi, rcbc, or similar)")
}

# ---------------------------------------------------------------------------
# Shared test fixtures
# ---------------------------------------------------------------------------

# 4-cell square grid in ESRI:54009 with binary features and a cost column
make_test_sf <- function() {
  sf::st_sf(
    feature_A = c(1, 0, 1, 0),
    feature_B = c(0, 1, 1, 0),
    Cost_Area = c(1, 1, 2, 1),
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      sf::st_polygon(list(cbind(c(1, 2, 2, 1, 1), c(0, 0, 1, 1, 0)))),
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(1, 1, 2, 2, 1)))),
      sf::st_polygon(list(cbind(c(1, 2, 2, 1, 1), c(1, 1, 2, 2, 1)))),
      crs = "ESRI:54009"
    )
  )
}

# Minimal prioritizr min_set problem (2 features, 4 PUs).
# Two features are required: prioritizr::presolve_check() rejects single-feature
# problems as ecologically meaningless, causing fsolve_problem() to return NULL.
# Uses add_default_solver() so the tests run with whatever solver is installed
# (highs, gurobi, rcbc, etc.) without requiring a specific backend.
make_test_problem <- function(raw_sf = make_test_sf()) {
  prioritizr::problem(
    x = raw_sf,
    features = c("feature_A", "feature_B"),
    cost_column = "Cost_Area"
  ) |>
    prioritizr::add_min_set_objective() |>
    prioritizr::add_relative_targets(0.5) |>
    prioritizr::add_binary_decisions() |>
    prioritizr::add_default_solver(verbose = FALSE)
}

# Helper: run expr with shinyjs::runjs and shinyalert::shinyalert mocked.
# Returns a list(result = ..., alert_called = logical).
with_shiny_mocks <- function(expr, capture_alert = FALSE) {
  alert_called <- FALSE
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) {
      alert_called <<- TRUE
      invisible(NULL)
    },
    .package = "shinyalert"
  )
  result <- force(expr)
  list(result = result, alert_called = alert_called)
}

# ---------------------------------------------------------------------------
# fsolve_problem() — happy path
# ---------------------------------------------------------------------------

test_that("fsolve_problem() returns an sf object for a feasible problem", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  sol <- shinyplanr:::fsolve_problem(prob)

  expect_s3_class(sol, "sf")
  expect_true("solution_1" %in% names(sol))
  expect_true(all(sol$solution_1 %in% c(0, 1)))
})

test_that("fsolve_problem() solution selects at least one planning unit", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  sol <- shinyplanr:::fsolve_problem(prob)

  expect_gt(sum(sol$solution_1), 0)
})

# ---------------------------------------------------------------------------
# fsolve_problem() — zero-feature path
# ---------------------------------------------------------------------------

test_that("fsolve_problem() returns a solution with 0 PUs selected for all-zero features", {
  # All-zero feature columns — prioritizr presolve_check passes (the problem is
  # technically feasible: select nothing and meet 0% of a 0-amount target).
  # The solver returns a valid sf with all solution_1 == 0.
  raw_sf <- make_test_sf()
  raw_sf$feature_A <- 0
  raw_sf$feature_B <- 0

  # Build problem — prioritizr warns about zero columns but still constructs it
  prob <- suppressWarnings(
    prioritizr::problem(
      x = raw_sf,
      features = c("feature_A", "feature_B"),
      cost_column = "Cost_Area"
    ) |>
      prioritizr::add_min_set_objective() |>
      prioritizr::add_relative_targets(0.5) |>
      prioritizr::add_binary_decisions() |>
      prioritizr::add_default_solver(verbose = FALSE)
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- suppressWarnings(shinyplanr:::fsolve_problem(prob))

  expect_s3_class(result, "sf")
  expect_true("solution_1" %in% names(result))
  expect_equal(sum(result$solution_1), 0)
})

# ---------------------------------------------------------------------------
# fsolve_with_log() — happy path
# ---------------------------------------------------------------------------

test_that("fsolve_with_log() returns a list with 'solution' and 'log' elements", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- shinyplanr:::fsolve_with_log(prob, cost_id = "Cost_Area")

  expect_type(result, "list")
  expect_named(result, c("solution", "log"))
})

test_that("fsolve_with_log() solution element is an sf object", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- shinyplanr:::fsolve_with_log(prob, cost_id = "Cost_Area")

  expect_s3_class(result$solution, "sf")
})

test_that("fsolve_with_log() log contains expected sections", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- shinyplanr:::fsolve_with_log(prob, cost_id = "Cost_Area")

  expect_match(result$log, "PRIORITIZR PROBLEM SETUP")
  expect_match(result$log, "SOLVE SUMMARY")
  expect_match(result$log, "Runtime:")
  expect_match(result$log, "Planning units selected:")
})

test_that("fsolve_with_log() log includes cost summary when cost_id is provided", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- shinyplanr:::fsolve_with_log(prob, cost_id = "Cost_Area")

  expect_match(result$log, "Cost selected \\(Cost_Area\\)")
})

test_that("fsolve_with_log() log omits cost summary when cost_id is NULL", {
  prob <- make_test_problem()
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- shinyplanr:::fsolve_with_log(prob, cost_id = NULL)

  expect_false(grepl("Cost selected", result$log))
})

test_that("fsolve_with_log() returns sf solution with 0 PUs selected for all-zero features", {
  # Zero out both features — prioritizr presolve_check() passes (the problem is
  # feasible: select nothing and meet 0% of a 0-amount target).
  # The solver returns a valid sf with all solution_1 == 0.
  raw_sf <- make_test_sf()
  raw_sf$feature_A <- 0
  raw_sf$feature_B <- 0

  prob <- suppressWarnings(
    prioritizr::problem(
      x = raw_sf,
      features = c("feature_A", "feature_B"),
      cost_column = "Cost_Area"
    ) |>
      prioritizr::add_min_set_objective() |>
      prioritizr::add_relative_targets(0.5) |>
      prioritizr::add_binary_decisions() |>
      prioritizr::add_default_solver(verbose = FALSE)
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  result <- suppressWarnings(shinyplanr:::fsolve_with_log(
    prob,
    cost_id = "Cost_Area"
  ))

  expect_s3_class(result$solution, "sf")
  expect_equal(sum(result$solution$solution_1), 0)
  expect_match(result$log, "Solution found")
})

# ---------------------------------------------------------------------------
# fdefine_problem() — min_set, no climate, no locks
# ---------------------------------------------------------------------------

test_that("fdefine_problem() returns a prioritizr problem for min_set", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  # Plain list acts as a Shiny input — input[[key]] works on lists
  input <- list(
    costid = "Cost_Area",
    climateid = "NA"
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")
})

# ---------------------------------------------------------------------------
# fdefine_problem() — min_shortfall with budget
# ---------------------------------------------------------------------------

test_that("fdefine_problem() returns a prioritizr problem for min_shortfall", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(
    obj_func = "min_shortfall",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = "NA",
    budget = 50 # 50% of total cost
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")
})

# ---------------------------------------------------------------------------
# fdefine_problem() — compare_id suffix (Compare module)
# ---------------------------------------------------------------------------

test_that("fdefine_problem() works with compare_id = '1' (Compare module suffix)", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  # Compare module uses costid1, climateid1
  input <- list(
    costid1 = "Cost_Area",
    climateid1 = "NA"
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = "1"
  )

  expect_s3_class(prob, "ConservationProblem")
})

# ---------------------------------------------------------------------------
# fdefine_problem() — NULL clim_input treated as non-climate-smart
# ---------------------------------------------------------------------------

test_that("fdefine_problem() handles NULL clim_input without error", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = NULL
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = NULL,
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")
})

# ---------------------------------------------------------------------------
# fdefine_problem() — no features selected (f_no == 0, not 1)
#
# When targets is empty, out_sf contains only Cost_Area + geometry.
# fCheckFeatureNo drops geometry and Cost_* columns, leaving 0 columns.
# The f_no == 1 guard in fdefine_problem does NOT fire (it checks for == 1,
# not <= 1), so the function falls through to prioritizr::problem() with
# features = character(0), which errors. This is a known latent bug (the
# guard should be f_no <= 1). The test documents the current behaviour.
# ---------------------------------------------------------------------------

test_that("fdefine_problem() errors when no features are selected (known latent bug)", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = character(0), target = numeric(0))
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = "NA"
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  # prioritizr::problem() rejects features = character(0)
  expect_error(
    shinyplanr:::fdefine_problem(
      targets = targets,
      raw_sf = raw_sf,
      options = options,
      input = input,
      name_check = "sli_",
      clim_input = "NA",
      compare_id = ""
    )
  )
})

# ---------------------------------------------------------------------------
# fdefine_problem() — lock-in and lock-out constraints
#
# The purrr::reduce() loops over get_lockIn() / get_lockOut() results and
# calls prioritizr::add_locked_in_constraints() / add_locked_out_constraints()
# for each selected variable. These paths are exercised by adding checkLI_ /
# checkLO_ entries to the input list.
#
# We verify the returned ConservationProblem has the expected constraint type
# by inspecting prioritizr::constraints(prob), which returns a list of
# constraint objects. Each has a $data$locked_in (or $data$locked_out) element.
# ---------------------------------------------------------------------------

# Helper: make a 4-cell sf with a binary lock-in column (mpas) and a binary
# lock-out column (shipping). PU1 is an MPA; PU4 is a shipping lane.
make_test_sf_with_locks <- function() {
  sf::st_sf(
    feature_A = c(1, 0, 1, 0),
    feature_B = c(0, 1, 1, 0),
    Cost_Area = c(1, 1, 2, 1),
    mpas = c(TRUE, FALSE, FALSE, FALSE),
    shipping = c(FALSE, FALSE, FALSE, TRUE),
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      sf::st_polygon(list(cbind(c(1, 2, 2, 1, 1), c(0, 0, 1, 1, 0)))),
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(1, 1, 2, 2, 1)))),
      sf::st_polygon(list(cbind(c(1, 2, 2, 1, 1), c(1, 1, 2, 2, 1)))),
      crs = "ESRI:54009"
    )
  )
}

test_that("fdefine_problem() applies lock-in constraint when checkLI_ input is TRUE", {
  raw_sf <- make_test_sf_with_locks()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  # checkLI_mpas = TRUE signals that the "mpas" column should be locked in
  input <- list(
    costid = "Cost_Area",
    climateid = "NA",
    checkLI_mpas = TRUE
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")

  # Confirm a locked-in constraint is present by inspecting the R6 field.
  # prob$constraints is a list of R6 constraint objects; each has a $name
  # field (plain character) and a class vector starting with the constraint
  # type (e.g. "LockedInConstraint").
  constraint_names <- vapply(
    prob$constraints,
    function(x) x$name,
    character(1L)
  )
  expect_true(any(grepl("locked in", constraint_names, ignore.case = TRUE)))
})

test_that("fdefine_problem() applies lock-out constraint when checkLO_ input is TRUE", {
  raw_sf <- make_test_sf_with_locks()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  # checkLO_shipping = TRUE signals that the "shipping" column should be locked out
  input <- list(
    costid = "Cost_Area",
    climateid = "NA",
    checkLO_shipping = TRUE
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")

  constraint_names <- vapply(
    prob$constraints,
    function(x) x$name,
    character(1L)
  )
  expect_true(any(grepl("locked out", constraint_names, ignore.case = TRUE)))
})

test_that("fdefine_problem() applies both lock-in and lock-out when both inputs are TRUE", {
  raw_sf <- make_test_sf_with_locks()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = "NA",
    checkLI_mpas = TRUE,
    checkLO_shipping = TRUE
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob, "ConservationProblem")

  constraint_names <- vapply(
    prob$constraints,
    function(x) x$name,
    character(1L)
  )
  expect_true(any(grepl("locked in", constraint_names, ignore.case = TRUE)))
  expect_true(any(grepl("locked out", constraint_names, ignore.case = TRUE)))
})

test_that("fdefine_problem() with lock-in produces a solvable problem (PU1 always selected)", {
  raw_sf <- make_test_sf_with_locks()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 0L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = "NA",
    checkLI_mpas = TRUE
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  sol <- shinyplanr:::fsolve_problem(prob)

  # PU1 has mpas = TRUE (locked in) so solution_1[1] must be 1
  expect_s3_class(sol, "sf")
  expect_equal(sol$solution_1[1], 1L)
})

# ---------------------------------------------------------------------------
# fdefine_problem() — visible_climateOptions: input overrides options via %||%
# ---------------------------------------------------------------------------
#
# When options$visible_climateOptions is TRUE, climate_change/percentile/
# direction/refugiaTarget are rendered as live Shiny inputs (fclimate_options_ui())
# and fdefine_problem() must prefer those inputs over the fixed options values
# (see the %||% fallback in fdefine_problem.R). These tests use spy mocks on
# the three spatialplanr climate-approach functions to verify which percentile/
# direction/refugiaTarget values are actually passed through, without requiring
# a solver backend.

make_test_sf_with_climate <- function() {
  sf <- make_test_sf()
  sf$sst_trend <- c(0.1, 0.5, 0.3, 0.9)
  sf
}

test_that("fdefine_problem() prefers input$percentile/direction/refugiaTarget over options when both are set (CPA approach)", {
  raw_sf <- make_test_sf_with_climate()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  # options values deliberately differ from the input values below, so the
  # test fails if fdefine_problem() falls back to options instead of input.
  options <- list(
    obj_func = "min_set",
    climate_change = 1L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid = "Cost_Area",
    climateid = "sst_trend",
    climate_change = "1",
    percentile = 42,
    direction = "1",
    # input$refugiaTarget is on a 0-100 scale (matching the live slider);
    # fdefine_problem() converts it back to the 0-1 scale spatialplanr expects.
    refugiaTarget = 77
  )

  captured <- NULL
  local_mocked_bindings(
    splnr_climate_priorityAreaApproach = function(
      features,
      metric,
      targets,
      direction,
      percentile,
      refugiaTarget,
      metric_col
    ) {
      captured <<- list(
        percentile = percentile,
        direction = direction,
        refugiaTarget = refugiaTarget
      )
      list(Targets = targets, Features = features)
    },
    .package = "spatialplanr"
  )

  shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "sst_trend",
    compare_id = ""
  )

  expect_equal(captured$percentile, 42)
  expect_equal(captured$direction, 1)
  expect_equal(captured$refugiaTarget, 0.77)
})

test_that("fdefine_problem() falls back to options when climate inputs are NULL (visible_climateOptions FALSE)", {
  raw_sf <- make_test_sf_with_climate()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 1L,
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  # No climate_change/percentile/direction/refugiaTarget inputs -- mirrors the
  # default visible_climateOptions = FALSE case where that UI is never rendered.
  input <- list(
    costid = "Cost_Area",
    climateid = "sst_trend"
  )

  captured <- NULL
  local_mocked_bindings(
    splnr_climate_priorityAreaApproach = function(
      features,
      metric,
      targets,
      direction,
      percentile,
      refugiaTarget,
      metric_col
    ) {
      captured <<- list(
        percentile = percentile,
        direction = direction,
        refugiaTarget = refugiaTarget
      )
      list(Targets = targets, Features = features)
    },
    .package = "spatialplanr"
  )

  shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "sst_trend",
    compare_id = ""
  )

  expect_equal(captured$percentile, 10)
  expect_equal(captured$direction, -1)
  expect_equal(captured$refugiaTarget, 0.1)
})

test_that("fdefine_problem() uses input$climate_change<compare_id> to pick the approach (Feature approach, suffix '1')", {
  raw_sf <- make_test_sf_with_climate()
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  options <- list(
    obj_func = "min_set",
    climate_change = 1L, # CPA by default in options
    percentile = 10,
    direction = -1,
    refugiaTarget = 0.1
  )
  input <- list(
    costid1 = "Cost_Area",
    climateid1 = "sst_trend",
    climate_change1 = "2" # Feature approach override, suffix "1"
  )

  feature_approach_called <- FALSE
  cpa_approach_called <- FALSE
  local_mocked_bindings(
    splnr_climate_featureApproach = function(
      features,
      metric,
      targets,
      direction,
      percentile,
      refugiaTarget,
      metric_col
    ) {
      feature_approach_called <<- TRUE
      list(Targets = targets, Features = features)
    },
    splnr_climate_priorityAreaApproach = function(...) {
      cpa_approach_called <<- TRUE
      stop("CPA approach should not have been called")
    },
    .package = "spatialplanr"
  )

  shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli1_",
    clim_input = "sst_trend",
    compare_id = "1"
  )

  expect_true(feature_approach_called)
  expect_false(cpa_approach_called)
})

# ---------------------------------------------------------------------------
# fdefine_problem() — visible_objectiveOptions: input overrides options
# ---------------------------------------------------------------------------

test_that("fdefine_problem() prefers input$obj_func<suffix> over options$obj_func", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(obj_func = "min_set", climate_change = 0L)
  input <- list(
    costid1 = "Cost_Area",
    climateid1 = "NA",
    obj_func1 = "min_shortfall",
    budget1 = 50 # read from budget<suffix>
  )

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli1_",
    clim_input = "NA",
    compare_id = "1"
  )

  expect_s3_class(prob$objective, "MinimumShortfallObjective")
})

test_that("fdefine_problem() can override min_shortfall with min_set from input$obj_func", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(obj_func = "min_shortfall", climate_change = 0L)
  input <- list(costid = "Cost_Area", climateid = "NA", obj_func = "min_set")

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob$objective, "MinimumSetObjective")
})

test_that("fdefine_problem() falls back to options$obj_func when input$obj_func is NULL", {
  raw_sf <- make_test_sf()
  targets <- data.frame(feature = "feature_A", target = 0.5)
  options <- list(obj_func = "min_shortfall", climate_change = 0L)
  # No obj_func input -- mirrors the default visible_objectiveOptions = FALSE
  input <- list(costid = "Cost_Area", climateid = "NA", budget = 50)

  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) invisible(NULL),
    .package = "shinyalert"
  )

  prob <- shinyplanr:::fdefine_problem(
    targets = targets,
    raw_sf = raw_sf,
    options = options,
    input = input,
    name_check = "sli_",
    clim_input = "NA",
    compare_id = ""
  )

  expect_s3_class(prob$objective, "MinimumShortfallObjective")
})
