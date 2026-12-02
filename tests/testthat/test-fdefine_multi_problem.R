# tests/testthat/test-fdefine_multi_problem.R
#
# Tests for fbuild_moo_approach() and fdefine_multi_problem() (internal,
# accessed via :::). Mirrors the fixtures/mocks in test-solvers.R.

solver_available <- any(vapply(
  c("highs", "gurobi", "rcbc", "cplexAPI", "lpsymphony", "Rsymphony"),
  requireNamespace,
  logical(1L),
  quietly = TRUE
))
if (!solver_available) {
  skip("No solver backend available (need highs, gurobi, rcbc, or similar)")
}

# 6-cell grid with three binary features, two cost columns and a lock column.
make_moo_sf <- function() {
  sf::st_sf(
    feature_A = c(1, 0, 1, 0, 1, 1),
    feature_B = c(0, 1, 1, 0, 1, 0),
    feature_C = c(1, 1, 0, 1, 0, 1),
    Cost_Area = c(1, 1, 2, 1, 3, 1),
    Cost_Other = c(5, 1, 1, 4, 1, 2),
    mpas = c(TRUE, FALSE, FALSE, FALSE, FALSE, FALSE),
    geometry = sf::st_sfc(
      lapply(0:5, function(i) {
        x <- i %% 3
        y <- i %/% 3
        sf::st_polygon(list(cbind(
          c(x, x + 1, x + 1, x, x),
          c(y, y, y + 1, y + 1, y)
        )))
      }),
      crs = "ESRI:54009"
    )
  )
}

make_moo_dict_min <- function() {
  tibble::tibble(
    nameVariable = c(
      "feature_A",
      "feature_B",
      "feature_C",
      "Cost_Area",
      "Cost_Other"
    ),
    type = c("Feature", "Feature", "Feature", "Cost", "Cost"),
    categoryID = c("a", "a", "a", NA, NA)
  )
}

moo_options <- function(...) {
  utils::modifyList(
    list(
      obj_func = "min_set",
      climate_change = 0L,
      percentile = 10,
      direction = -1,
      refugiaTarget = 0.1
    ),
    list(...)
  )
}

# Two problems with different targets, cost columns and objectives.
moo_input <- function(...) {
  utils::modifyList(
    list(
      sli1_feature_A = 50,
      sli1_feature_B = 50,
      sli1_feature_C = 0,
      sli2_feature_A = 0,
      sli2_feature_B = 50,
      sli2_feature_C = 50,
      costid1 = "Cost_Area",
      costid2 = "Cost_Other",
      obj_func1 = "min_set",
      obj_func2 = "min_shortfall",
      budget2 = 50,
      climateid1 = "NA",
      climateid2 = "NA"
    ),
    list(...)
  )
}

# Mock shinyjs::runjs and count shinyalert calls.
with_moo_mocks <- function(code) {
  n_alerts <- 0L
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  local_mocked_bindings(
    shinyalert = function(...) {
      n_alerts <<- n_alerts + 1L
      invisible(NULL)
    },
    .package = "shinyalert"
  )
  res <- force(code)
  list(result = res, n_alerts = n_alerts)
}

test_that("fbuild_moo_approach() adds the hierarchical approach", {
  p <- function(f) {
    prioritizr::problem(make_moo_sf(), c(f, "feature_B"), "Cost_Area") %>%
      prioritizr::add_min_set_objective() %>%
      prioritizr::add_relative_targets(0.5) %>%
      prioritizr::add_binary_decisions()
  }
  mp <- prioritizr::multi_problem(p("feature_A"), p("feature_C"))

  out <- shinyplanr:::fbuild_moo_approach(mp, "hier", rel_tol = 0.2)

  expect_s3_class(out, "MultiConservationProblem")
  expect_s3_class(out$approach, "HierarchicalApproach")
})

test_that("fbuild_moo_approach() passes priority through to add_hier_approach()", {
  p <- function(f) {
    prioritizr::problem(make_moo_sf(), c(f, "feature_B"), "Cost_Area") %>%
      prioritizr::add_min_set_objective() %>%
      prioritizr::add_relative_targets(0.5) %>%
      prioritizr::add_binary_decisions()
  }
  mp <- prioritizr::multi_problem(p("feature_A"), p("feature_C"))

  default <- shinyplanr:::fbuild_moo_approach(mp, "hier", rel_tol = 0.2)
  flipped <- shinyplanr:::fbuild_moo_approach(
    mp,
    "hier",
    rel_tol = 0.2,
    priority = c(1, 2)
  )

  # Default (NULL) = problem order; explicit priority is recorded as given
  expect_equal(as.numeric(default$approach$get_data("priority")), c(2, 1))
  expect_equal(as.numeric(flipped$approach$get_data("priority")), c(1, 2))
})

test_that("fbuild_moo_approach() errors on an unknown approach", {
  expect_error(
    shinyplanr:::fbuild_moo_approach(list(), "nope", rel_tol = 0.1),
    "Unknown MOO approach"
  )
})

test_that("fdefine_multi_problem() combines problems with different cost columns and objectives, and solves", {
  out <- with_moo_mocks(
    shinyplanr:::fdefine_multi_problem(
      raw_sf = make_moo_sf(),
      options = moo_options(),
      input = moo_input(),
      Dict = make_moo_dict_min(),
      N = 2,
      rel_tol = 0.05
    )
  )
  mp <- out$result

  expect_equal(out$n_alerts, 0L)
  expect_s3_class(mp, "MultiConservationProblem")
  expect_equal(names(mp$problems), c("Problem 1", "Problem 2"))
  expect_s3_class(mp$problems[[1]]$objective, "MinimumSetObjective")
  expect_s3_class(mp$problems[[2]]$objective, "MinimumShortfallObjective")

  # Solver is attached to the multi_problem only; sub-problems have none set
  # (defaults$solver is TRUE until add_default_solver() is called)
  expect_s3_class(mp$solver, "Solver")
  for (p in mp$problems) {
    expect_true(isTRUE(p$defaults$solver))
  }

  # fsolve_with_log() works unchanged on the multi_problem and returns ONE sf.
  # prioritizr returns the planning-unit data of the FIRST sub-problem.
  soln <- with_moo_mocks(shinyplanr:::fsolve_with_log(mp, "Cost_Area"))$result
  expect_s3_class(soln$solution, "sf")
  expect_equal(sum(grepl("^solution_", names(soln$solution))), 1L)
  expect_match(soln$log, "multi-objective", ignore.case = TRUE)
})

test_that("fdefine_multi_problem() supports three problems", {
  inp <- moo_input(
    sli3_feature_A = 40,
    sli3_feature_B = 0,
    sli3_feature_C = 40,
    costid3 = "Cost_Area",
    obj_func3 = "min_set",
    climateid3 = "NA"
  )
  mp <- with_moo_mocks(
    shinyplanr:::fdefine_multi_problem(
      make_moo_sf(),
      moo_options(),
      inp,
      make_moo_dict_min(),
      N = 3,
      rel_tol = c(0.05, 0.1)
    )
  )$result

  expect_length(mp$problems, 3L)
})

test_that("fdefine_multi_problem() rejects priorities that are not a permutation of 1..N with ONE alert", {
  for (bad in list(c(1, 1), c(1, 3), c(0, 1), c(1, NA), 1)) {
    out <- with_moo_mocks(
      shinyplanr:::fdefine_multi_problem(
        make_moo_sf(),
        moo_options(),
        moo_input(),
        make_moo_dict_min(),
        N = 2,
        rel_tol = 0.05,
        priority = bad
      )
    )
    expect_null(out$result)
    expect_equal(out$n_alerts, 1L)
  }
})

test_that("fdefine_multi_problem() inverts the user priority for prioritizr (1 = solved first)", {
  build <- function(priority) {
    with_moo_mocks(
      shinyplanr:::fdefine_multi_problem(
        make_moo_sf(),
        moo_options(),
        moo_input(),
        make_moo_dict_min(),
        N = 2,
        rel_tol = 0.05,
        priority = priority
      )
    )$result
  }
  # Default: problem 1 first -> prioritizr priority c(2, 1)
  expect_equal(
    as.numeric(build(c(1L, 2L))$approach$get_data("priority")),
    c(2, 1)
  )
  # Problem 2 first -> prioritizr priority c(1, 2)
  expect_equal(
    as.numeric(build(c(2L, 1L))$approach$get_data("priority")),
    c(1, 2)
  )
  # Both orders still combine and solve
  soln <- with_moo_mocks(
    shinyplanr:::fsolve_with_log(build(c(2L, 1L)), "Cost_Area")
  )$result
  expect_s3_class(soln$solution, "sf")
})

test_that("fdefine_multi_problem() shows ONE alert naming every empty problem and returns NULL", {
  # Problem 2 has all targets 0; problem 3 has no features at all
  inp <- moo_input(
    sli2_feature_B = 0,
    sli2_feature_C = 0,
    sli3_feature_A = 0,
    sli3_feature_B = 0,
    sli3_feature_C = 0,
    costid3 = "Cost_Area"
  )
  alert_text <- NULL
  local_mocked_bindings(
    runjs = function(...) invisible(NULL),
    .package = "shinyjs"
  )
  n_alerts <- 0L
  local_mocked_bindings(
    shinyalert = function(title, text, ...) {
      n_alerts <<- n_alerts + 1L
      alert_text <<- text
      invisible(NULL)
    },
    .package = "shinyalert"
  )

  out <- shinyplanr:::fdefine_multi_problem(
    make_moo_sf(),
    moo_options(),
    inp,
    make_moo_dict_min(),
    N = 3,
    rel_tol = c(0.05, 0.05)
  )

  expect_null(out)
  expect_equal(n_alerts, 1L)
  expect_match(alert_text, "Problem 2, Problem 3")
  expect_false(grepl("Problem 1", alert_text, fixed = TRUE))
})

test_that("fdefine_multi_problem() applies the shared unsuffixed constraints to every sub-problem", {
  mp <- with_moo_mocks(
    shinyplanr:::fdefine_multi_problem(
      make_moo_sf(),
      moo_options(),
      moo_input(checkLI_mpas = TRUE),
      make_moo_dict_min(),
      N = 2,
      rel_tol = 0.05
    )
  )$result

  for (p in mp$problems) {
    nms <- vapply(p$constraints, function(x) x$name, character(1L))
    expect_true(any(grepl("locked in", nms, ignore.case = TRUE)))
  }
})

test_that("fdefine_multi_problem() passes moo_time_limit to the solver", {
  mp <- with_moo_mocks(
    shinyplanr:::fdefine_multi_problem(
      make_moo_sf(),
      moo_options(moo_time_limit = 30),
      moo_input(),
      make_moo_dict_min(),
      N = 2,
      rel_tol = 0.05
    )
  )$result

  expect_equal(mp$solver$data$time_limit, 30L)
})

test_that("fdefine_multi_problem() fails cleanly when prioritizr is too old", {
  local_mocked_bindings(
    check_installed = function(...) stop("prioritizr too old", call. = FALSE),
    .package = "rlang"
  )
  expect_error(
    shinyplanr:::fdefine_multi_problem(
      make_moo_sf(),
      moo_options(),
      moo_input(),
      make_moo_dict_min(),
      N = 2,
      rel_tol = 0.05
    ),
    "prioritizr too old"
  )
})

test_that("fdefine_problem(add_solver = FALSE) leaves the solver unset", {
  targets <- data.frame(
    feature = c("feature_A", "feature_B"),
    target = c(0.5, 0.5)
  )
  inp <- list(costid = "Cost_Area", climateid = "NA")
  prob_no <- with_moo_mocks(
    shinyplanr:::fdefine_problem(
      targets,
      make_moo_sf(),
      moo_options(),
      inp,
      clim_input = "NA",
      add_solver = FALSE
    )
  )$result
  prob_yes <- with_moo_mocks(
    shinyplanr:::fdefine_problem(
      targets,
      make_moo_sf(),
      moo_options(),
      inp,
      clim_input = "NA"
    )
  )$result

  # defaults$solver stays TRUE until add_default_solver() is called
  expect_true(isTRUE(prob_no$defaults$solver))
  expect_false(isTRUE(prob_yes$defaults$solver))
})
