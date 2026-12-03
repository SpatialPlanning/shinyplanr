# tests/testthat/test-mod_2scenario.R
#
# Meaningful tests for mod_2scenario_ui() and mod_2scenario_server().
# cfg is built from the stub sysdata.rda objects in the package namespace.

# Build a cfg list from the stub namespace for use across all tests.
cfg <- shinyplanr:::get_pkg_config()

# ---------------------------------------------------------------------------
# UI structure tests
# ---------------------------------------------------------------------------

test_that("mod_2scenario_ui() returns a shiny tag (sidebarLayout)", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  golem::expect_shinytag(ui)
})

test_that("mod_2scenario_ui() formals contain 'id' and 'cfg'", {
  fmls <- formals(mod_2scenario_ui)
  expect_true("id" %in% names(fmls))
  expect_true("cfg" %in% names(fmls))
})

test_that("mod_2scenario_ui() renders without error using stub cfg", {
  expect_no_error(mod_2scenario_ui(id = "test", cfg = cfg))
})

test_that("mod_2scenario_ui() contains the 'Run Analysis' button", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  html <- as.character(ui)
  expect_match(html, "Run Analysis", fixed = TRUE)
})

test_that("mod_2scenario_ui() contains the cost layer select input", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  html <- as.character(ui)
  expect_match(html, "costid", fixed = TRUE)
})

test_that("mod_2scenario_ui() has expected main-panel tabs", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  html <- as.character(ui)

  # Core tabs that should always be present
  expect_match(html, "Scenario", fixed = TRUE)
  expect_match(html, "Explore", fixed = TRUE)
  expect_match(html, "Targets", fixed = TRUE)
  expect_match(html, "Cost", fixed = TRUE)
  expect_match(html, "Details", fixed = TRUE)
  expect_match(html, "Log", fixed = TRUE)
})

test_that("mod_2scenario_ui() has download buttons for Scenario and Targets tabs", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  html <- as.character(ui)
  expect_match(html, "dlPlot1", fixed = TRUE)
  expect_match(html, "dlPlot2", fixed = TRUE)
})

test_that("mod_2scenario_ui() contains the 'Download Report' button (dlReport)", {
  ui <- mod_2scenario_ui(id = "test", cfg = cfg)
  html <- as.character(ui)
  expect_match(html, "dlReport", fixed = TRUE)
  expect_match(html, "Download Report", fixed = TRUE)
})

test_that("mod_2scenario_ui() Report tab is always present in HTML regardless of include_report", {
  # The Report tab is always rendered in the HTML; server-side hideTab() controls
  # visibility at runtime based on options$include_report.
  cfg_no_report <- cfg
  cfg_no_report$options <- modifyList(cfg$options, list(include_report = FALSE))
  ui_no_report <- mod_2scenario_ui(id = "test_no_report", cfg = cfg_no_report)
  html_no_report <- as.character(ui_no_report)
  expect_match(html_no_report, "dlReport", fixed = TRUE)

  cfg_with_report <- cfg
  cfg_with_report$options <- modifyList(
    cfg$options,
    list(include_report = TRUE)
  )
  ui_with_report <- mod_2scenario_ui(
    id = "test_with_report",
    cfg = cfg_with_report
  )
  html_with_report <- as.character(ui_with_report)
  expect_match(html_with_report, "dlReport", fixed = TRUE)
})

test_that("mod_2scenario_ui() shows climate panel when include_climateChange is TRUE", {
  cfg_clim <- cfg
  cfg_clim$options <- modifyList(
    cfg$options,
    list(include_climateChange = TRUE)
  )

  ui <- mod_2scenario_ui(id = "test_clim", cfg = cfg_clim)
  html <- as.character(ui)
  expect_match(html, "Climate-smart", fixed = TRUE)
  expect_match(html, "climateid", fixed = TRUE)
})

test_that("mod_2scenario_ui() does not render climate-options controls when visible_climateOptions is FALSE", {
  cfg_clim <- cfg
  cfg_clim$options <- modifyList(
    cfg$options,
    list(include_climateChange = TRUE, visible_climateOptions = FALSE)
  )

  ui <- mod_2scenario_ui(id = "test_clim_hidden", cfg = cfg_clim)
  html <- as.character(ui)
  expect_false(grepl("climate_change", html, fixed = TRUE))
  expect_false(grepl("refugiaTarget", html, fixed = TRUE))
})

test_that("mod_2scenario_ui() renders climate-options controls when visible_climateOptions is TRUE", {
  cfg_clim <- cfg
  cfg_clim$options <- modifyList(
    cfg$options,
    list(include_climateChange = TRUE, visible_climateOptions = TRUE)
  )

  ui <- mod_2scenario_ui(id = "test_clim_visible", cfg = cfg_clim)
  html <- as.character(ui)
  expect_match(html, "climate_change", fixed = TRUE)
  expect_match(html, "percentile", fixed = TRUE)
  expect_match(html, "direction", fixed = TRUE)
  expect_match(html, "refugiaTarget", fixed = TRUE)
})

test_that("mod_2scenario_ui() renders the static budget div and no objective dropdown when visible_objectiveOptions is FALSE", {
  cfg_obj <- cfg
  cfg_obj$options <- modifyList(
    cfg$options,
    list(visible_objectiveOptions = FALSE)
  )

  html <- as.character(mod_2scenario_ui(id = "test_obj_hidden", cfg = cfg_obj))
  expect_match(html, "switchMinShortfall", fixed = TRUE)
  expect_false(grepl("obj_func", html, fixed = TRUE))
  expect_false(grepl("objectiveBudgetPanel", html, fixed = TRUE))
})

test_that("mod_2scenario_ui() renders the objective dropdown and a single budget input when visible_objectiveOptions is TRUE", {
  cfg_obj <- cfg
  cfg_obj$options <- modifyList(
    cfg$options,
    list(visible_objectiveOptions = TRUE)
  )

  html <- as.character(mod_2scenario_ui(id = "test_obj_visible", cfg = cfg_obj))
  expect_match(html, "test_obj_visible-obj_func", fixed = TRUE)
  expect_match(html, "objectiveBudgetPanel", fixed = TRUE)
  expect_match(html, "Minimum shortfall", fixed = TRUE)
  # The static budget div is skipped so there is only ever one budget input.
  expect_false(grepl("switchMinShortfall", html, fixed = TRUE))
  expect_equal(
    lengths(regmatches(
      html,
      gregexpr('id="test_obj_visible-budget"', html, fixed = TRUE)
    )),
    1L
  )
})

test_that("mod_2scenario_ui() numbers the objective section after Constraints (and skips Constraints when off)", {
  obj_heading <- function(climate, locked) {
    cfg_obj <- cfg
    cfg_obj$options <- modifyList(
      cfg$options,
      list(
        visible_objectiveOptions = TRUE,
        include_climateChange = climate,
        include_lockedArea = locked
      )
    )
    as.character(mod_2scenario_ui(id = "test_obj_num", cfg = cfg_obj))
  }

  expect_match(obj_heading(TRUE, TRUE), ">5. Objective Function<", fixed = TRUE)
  expect_match(
    obj_heading(TRUE, FALSE),
    ">4. Objective Function<",
    fixed = TRUE
  )
  expect_match(
    obj_heading(FALSE, TRUE),
    ">4. Objective Function<",
    fixed = TRUE
  )
  expect_match(
    obj_heading(FALSE, FALSE),
    ">3. Objective Function<",
    fixed = TRUE
  )
})

# ---------------------------------------------------------------------------
# Multi-objective (include_moo) UI
# ---------------------------------------------------------------------------

# A Dict with every row type the MOO tabs render: Feature, SilentFeature,
# Bioregion, Cost, Climate, LockIn and LockOut.
make_moo_dict <- function() {
  row <- function(nameCommon, nameVariable, category, categoryID, type) {
    data.frame(
      nameCommon = nameCommon,
      nameVariable = nameVariable,
      category = category,
      categoryID = categoryID,
      type = type,
      targetInitial = 30,
      targetMin = 0,
      targetMax = 85,
      includeApp = TRUE,
      includeJust = TRUE,
      units = "",
      justification = ".",
      stringsAsFactors = FALSE
    )
  }
  rbind(
    row("Feature A", "feature_A", "Habitat", "Hab", "Feature"),
    row("Feature B", "feature_B", "Habitat", "Hab", "Feature"),
    row("Silent 1", "silent_1", "Sea", "Sea", "SilentFeature"),
    row("Bio 1", "bio_1", "Bioreg", "Bioreg", "Bioregion"),
    row("Area cost", "cost_area", "Cost", "Cost", "Cost"),
    row("SST trend", "sst", "Climate", "Climate", "Climate"),
    row("MPAs", "mpas", "Protected", "Prot", "LockIn"),
    row("MPAs", "mpas", "Protected", "Prot", "LockOut")
  )
}

make_moo_cfg <- function(n = 2, ...) {
  cfg_moo <- cfg
  cfg_moo$Dict <- make_moo_dict()
  defaults <- list(
    include_moo = TRUE,
    moo_n_problems = n,
    include_climateChange = TRUE,
    include_lockedArea = TRUE
  )
  # Caller overrides win over the defaults.
  cfg_moo$options <- modifyList(cfg$options, modifyList(defaults, list(...)))
  cfg_moo
}

# shiny generates random tabsetPanel ids on every call; strip them so two
# renders of the same UI can be compared.
strip_tab_ids <- function(html) {
  html <- gsub("tab-[0-9]+-[0-9]+", "tab-X", html)
  gsub('data-tabsetid="[0-9]+"', 'data-tabsetid="X"', html)
}

count_matches <- function(pattern, x) {
  lengths(regmatches(x, gregexpr(pattern, x, fixed = TRUE)))
}

test_that("mod_2scenario_ui() renders one suffixed tab per problem plus MOO Settings", {
  for (n in c(2, 3)) {
    html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(n)))

    expect_match(html, "m-moo_tabs", fixed = TRUE)
    expect_match(html, "MOO Settings", fixed = TRUE)
    for (i in seq_len(n)) {
      expect_match(html, paste0("Problem ", i), fixed = TRUE)
      # Per-problem inputs, all suffixed with the problem index.
      for (stem in c(
        "costid",
        "climateid",
        "obj_func",
        "budget",
        "resetSlider"
      )) {
        expect_match(html, paste0('id="m-', stem, i, '"'), fixed = TRUE)
      }
      expect_match(html, paste0("m-sli", i, "_feature_A"), fixed = TRUE)
      expect_match(html, paste0("m-silent_sli", i, "_Sea"), fixed = TRUE)
      expect_match(html, paste0("m-bioregion_sli", i, "_Bioreg"), fixed = TRUE)
      expect_match(html, paste0("m-lock", i, "_Hab"), fixed = TRUE)
      expect_match(html, paste0("m-lock_silent", i), fixed = TRUE)
      expect_match(html, paste0("m-lock_bioregion", i), fixed = TRUE)
    }
    # No problem N+1.
    expect_false(grepl(paste0("Problem ", n + 1), html, fixed = TRUE))
  }
})

test_that("mod_2scenario_ui() renders the Single / Multiple toggle only when include_moo is TRUE", {
  html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(2)))
  expect_match(html, "Optimisation Type", fixed = TRUE)
  expect_equal(count_matches('id="m-moo_mode"', html), 1L)
  expect_match(html, "Single-objective", fixed = TRUE)
  expect_match(html, "Multiple-objective", fixed = TRUE)
  # Single is the default selection
  expect_match(html, 'value="single" checked', fixed = TRUE)

  # No toggle when MOO is disabled (or absent)
  expect_false(grepl(
    "moo_mode",
    as.character(mod_2scenario_ui(id = "m", cfg = cfg)),
    fixed = TRUE
  ))
  html_false <- as.character(mod_2scenario_ui(
    id = "m",
    cfg = make_moo_cfg(2, include_moo = FALSE)
  ))
  expect_false(grepl("moo_mode", html_false, fixed = TRUE))
  expect_false(grepl("Optimisation Type", html_false, fixed = TRUE))
})

test_that("mod_2scenario_ui() puts the toggle first, then the single sidebar, then the hidden MOO sidebar", {
  html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(2)))
  pos_toggle <- regexpr('id="m-moo_mode"', html, fixed = TRUE)[[1]]
  pos_single <- regexpr('id="m-sidebarSingle"', html, fixed = TRUE)[[1]]
  pos_moo <- regexpr('id="m-sidebarMoo"', html, fixed = TRUE)[[1]]
  expect_true(pos_toggle > 0 && pos_toggle < pos_single)
  expect_true(pos_single < pos_moo)

  # The single sidebar is the normal non-MOO one (unsuffixed ids)...
  expect_match(html, 'id="m-costid"', fixed = TRUE)
  expect_match(html, 'id="m-resetSlider"', fixed = TRUE)
  # ...and the MOO sidebar starts hidden.
  expect_match(
    html,
    '<div id="m-sidebarMoo" class="shinyjs-hide"',
    fixed = TRUE
  )
})

test_that("mod_2scenario_ui() renders no duplicate input ids across the single and MOO sidebars", {
  html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(3)))
  ids <- unlist(regmatches(html, gregexpr('id="m-[^"]+"', html)))
  ids <- ids[!grepl("^id=\"m-tab-", ids)]
  dups <- unique(ids[duplicated(ids)])
  expect_length(dups, 0L)
})

test_that("mod_2scenario_ui() renders shared MOO constraints once with their own 'm' ids, separate from the single sidebar's", {
  cfg_moo <- make_moo_cfg(3)
  # The single sidebar renders constraints from the pre-computed config
  # sidebar metadata (checkLI_*/checkLO_* ids).
  cfg_moo$sidebar$scenario$check_lockIn <- fcreate_check(
    "m",
    cfg_moo$Dict,
    "LockIn",
    "checkLI_",
    categoryOut = TRUE
  )
  cfg_moo$sidebar$scenario$check_lockOut <- fcreate_check(
    "m",
    cfg_moo$Dict,
    "LockOut",
    "checkLO_",
    categoryOut = TRUE
  )
  html <- as.character(mod_2scenario_ui(id = "m", cfg = cfg_moo))

  # MOO Settings constraints (get_lockIn(num = "m"))
  expect_equal(count_matches('id="m-checkmLI_mpas"', html), 1L)
  expect_equal(count_matches('id="m-checkmLO_mpas"', html), 1L)
  # Single sidebar constraints keep the unsuffixed ids
  expect_equal(count_matches('id="m-checkLI_mpas"', html), 1L)
  expect_equal(count_matches('id="m-checkLO_mpas"', html), 1L)
  expect_false(grepl("check1LI_", html, fixed = TRUE))
  # Each problem tab points users at the MOO Settings tab for constraints.
  expect_equal(count_matches("set in the MOO Settings tab", html), 3L)
})

test_that("mod_2scenario_ui() always renders per-problem objective controls under MOO, independent of visible_objectiveOptions", {
  html <- as.character(mod_2scenario_ui(
    id = "m",
    cfg = make_moo_cfg(2, visible_objectiveOptions = FALSE)
  ))
  expect_match(html, 'id="m-obj_func1"', fixed = TRUE)
  expect_match(html, 'id="m-obj_func2"', fixed = TRUE)
  expect_match(html, "objectiveBudgetPanel1", fixed = TRUE)
  # The single sidebar keeps its static budget div (same as non-MOO)
  expect_match(html, "switchMinShortfall", fixed = TRUE)
})

test_that("mod_2scenario_ui() numbers the MOO problem-tab objective section without gaps", {
  with_climate <- as.character(mod_2scenario_ui(
    id = "m",
    cfg = make_moo_cfg(2, include_climateChange = TRUE)
  ))
  without_climate <- as.character(mod_2scenario_ui(
    id = "m",
    cfg = make_moo_cfg(2, include_climateChange = FALSE)
  ))
  expect_match(with_climate, ">4. Objective Function<", fixed = TRUE)
  expect_false(grepl(">3. Climate-smart<", without_climate, fixed = TRUE))
  expect_match(without_climate, ">3. Objective Function<", fixed = TRUE)
})

test_that("mod_2scenario_ui() omits optional MOO sections that are not configured", {
  cfg_moo <- make_moo_cfg(2, include_lockedArea = FALSE)
  cfg_moo$Dict <- cfg_moo$Dict[
    !cfg_moo$Dict$type %in% c("SilentFeature", "Bioregion"),
  ]
  html <- as.character(mod_2scenario_ui(id = "m", cfg = cfg_moo))

  # Check the multi-objective sidebar only: the single sidebar (rendered from
  # pre-computed config sidebar metadata) always carries its own hidden
  # sections.
  moo_html <- sub(".*id=\"m-sidebarMoo\"", "", html)
  expect_false(grepl("Grouped Features", moo_html, fixed = TRUE))
  expect_false(grepl("lock_silent", moo_html, fixed = TRUE))
  expect_false(grepl("lock_bioregion", moo_html, fixed = TRUE))
  expect_false(grepl("checkmLI_", moo_html, fixed = TRUE))
  expect_false(grepl("set in the MOO Settings tab", html, fixed = TRUE))
})

test_that("mod_2scenario_ui() renders the approach dropdown and N-1 tolerance inputs in MOO Settings", {
  for (n in c(2, 3)) {
    html <- as.character(mod_2scenario_ui(
      id = "m",
      cfg = make_moo_cfg(n, moo_default_rel_tol = 0.1, moo_approach = "hier")
    ))

    expect_match(html, 'id="m-moo_approach"', fixed = TRUE)
    # N - 1 tolerance inputs: moo_rel_tol1 .. moo_rel_tol<N-1>, none beyond
    for (i in seq_len(n - 1)) {
      expect_match(html, paste0("m-moo_rel_tol", i), fixed = TRUE)
      expect_match(
        html,
        paste0("Tolerance after solving the priority ", i, " problem"),
        fixed = TRUE
      )
    }
    expect_false(grepl(paste0("m-moo_rel_tol", n), html, fixed = TRUE))
    # Limited to 0-1 client-side and initialised from moo_default_rel_tol
    expect_match(html, '"minimumValue":"0"|"minimumValue":0', perl = TRUE)
    expect_match(html, '"maximumValue":"1"|"maximumValue":1', perl = TRUE)
    expect_match(html, "0.1", fixed = TRUE)
  }
})

test_that("mod_2scenario_ui() renders a summary and a priority dropdown per problem in MOO Settings", {
  for (n in c(2, 3)) {
    html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(n)))
    for (i in seq_len(n)) {
      expect_equal(
        count_matches(paste0('id="m-moo_summary', i, '"'), html),
        1L
      )
      expect_equal(
        count_matches(paste0('id="m-moo_priority', i, '"'), html),
        1L
      )
    }
    expect_false(grepl(paste0("moo_priority", n + 1), html, fixed = TRUE))
    expect_match(html, "jointly feasible", fixed = TRUE)
  }
})

test_that("mod_2scenario_ui() labels the priority dropdowns 'Set Priority'", {
  html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(3)))
  expect_equal(count_matches("Set Priority", html), 3L)
})

test_that("fmoo_problem_summary() shows bold Objective and Cost labels on their own lines", {
  dict <- data.frame(
    nameVariable = c("cost_area", "cost_other"),
    nameCommon = c("Area cost", "Other cost")
  )
  # The tags are pretty-printed over several lines, so collapse whitespace
  as_html <- function(x) {
    gsub("\\s+", " ", paste(as.character(x), collapse = " "))
  }

  html <- as_html(fmoo_problem_summary("min_set", 30, "cost_area", dict))
  expect_match(html, "<strong>Objective:</strong> Minimum set", fixed = TRUE)
  expect_match(html, "<strong>Cost:</strong> Area cost", fixed = TRUE)
  # Each label is in its own div
  expect_equal(count_matches("<div>", html), 2L)

  html <- as_html(fmoo_problem_summary("min_shortfall", 30, "cost_other", dict))
  expect_match(
    html,
    "<strong>Objective:</strong> Minimum shortfall (budget 30%)",
    fixed = TRUE
  )
  expect_match(html, "<strong>Cost:</strong> Other cost", fixed = TRUE)

  # Unknown cost falls back to the raw id; missing inputs are tolerated
  expect_match(
    as_html(fmoo_problem_summary("min_set", NULL, "zzz", dict)),
    "<strong>Cost:</strong> zzz",
    fixed = TRUE
  )
  html <- as_html(fmoo_problem_summary(NULL, NULL, NULL, dict))
  expect_match(html, "Minimum set", fixed = TRUE)
  expect_false(grepl("Cost:", html, fixed = TRUE))
})

test_that("fswap_moo_priorities() keeps priorities a permutation for 2 and 3 problems", {
  swap <- fswap_moo_priorities
  # N = 2: setting problem 2 to 1 sends problem 1 to 2 (and vice versa)
  expect_equal(swap(c(1L, 2L), 2, 1), c(2L, 1L))
  expect_equal(swap(c(1L, 2L), 1, 2), c(2L, 1L))
  # N = 3: the holder of the chosen value takes the value given up
  expect_equal(swap(c(1L, 2L, 3L), 3, 1), c(3L, 2L, 1L))
  expect_equal(swap(c(1L, 2L, 3L), 1, 3), c(3L, 2L, 1L))
  expect_equal(swap(c(2L, 3L, 1L), 1, 1), c(1L, 3L, 2L))
  # Selecting the current value, NA or an out-of-range value changes nothing
  expect_equal(swap(c(1L, 2L, 3L), 2, 2), c(1L, 2L, 3L))
  expect_equal(swap(c(1L, 2L, 3L), 2, NA), c(1L, 2L, 3L))
  expect_equal(swap(c(1L, 2L), 1, 3), c(1L, 2L))
  # Strings from selectInput are accepted; result is always a permutation
  expect_setequal(swap(c(3L, 1L, 2L), 2, "3"), 1:3)
})

test_that("mod_2scenario_server() under MOO links the priority dropdowns (N = 2 and 3)", {
  for (n in c(2, 3)) {
    cfg_moo <- make_moo_cfg(n, include_climateChange = FALSE)
    updates <- list()
    local_mocked_bindings(
      updateSelectInput = function(session, inputId, ..., selected = NULL) {
        updates[[inputId]] <<- selected
        invisible(NULL)
      },
      .package = "shiny"
    )

    testServer(
      mod_2scenario_server,
      args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
      {
        # Problem n is set to priority 1: the problem holding 1 (problem 1)
        # takes the priority problem n gave up (n); others are untouched.
        do.call(
          session$setInputs,
          c(
            list(tabs = "1"),
            stats::setNames(
              as.list(as.character(seq_len(n))),
              paste0("moo_priority", seq_len(n))
            )
          )
        )
        do.call(
          session$setInputs,
          stats::setNames(list("1"), paste0("moo_priority", n))
        )
      }
    )

    expect_equal(as.integer(updates[["moo_priority1"]]), n)
    if (n == 3) {
      expect_null(updates[["moo_priority2"]])
    }
  }
})

test_that("mod_2scenario_ui() tolerance inputs default to 0.05 when moo_default_rel_tol is absent", {
  cfg_moo <- make_moo_cfg(2)
  cfg_moo$options$moo_default_rel_tol <- NULL
  html <- as.character(mod_2scenario_ui(id = "m", cfg = cfg_moo))
  expect_match(html, "0.05", fixed = TRUE)
})

test_that("mod_2scenario_ui() keeps a single Run Analysis button under MOO", {
  html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(2)))
  expect_equal(count_matches('id="m-analyse"', html), 1L)
})

test_that("mod_2scenario_ui() errors clearly for invalid moo_n_problems", {
  for (bad in list(1, 4, 2.5, NULL, "2", NA_real_)) {
    cfg_bad <- make_moo_cfg(2)
    cfg_bad$options["moo_n_problems"] <- list(bad)
    expect_error(
      mod_2scenario_ui(id = "m", cfg = cfg_bad),
      regexp = "moo_n_problems"
    )
  }
})

test_that("mod_2scenario_ui() is unchanged when include_moo is absent or FALSE", {
  baseline <- strip_tab_ids(as.character(mod_2scenario_ui(id = "m", cfg = cfg)))

  cfg_false <- cfg
  cfg_false$options$include_moo <- FALSE
  cfg_false$options$moo_n_problems <- 3 # ignored when include_moo is FALSE
  expect_identical(
    strip_tab_ids(as.character(mod_2scenario_ui(id = "m", cfg = cfg_false))),
    baseline
  )

  expect_false(grepl("moo_tabs", baseline, fixed = TRUE))
  expect_match(baseline, 'id="m-costid"', fixed = TRUE)
})

# ---------------------------------------------------------------------------
# Server tests
# ---------------------------------------------------------------------------

test_that("mod_2scenario_server() has correct formals including 'cfg'", {
  fmls <- formals(mod_2scenario_server)
  expect_true("id" %in% names(fmls))
  expect_true("cfg" %in% names(fmls))
})

testServer(
  mod_2scenario_server,
  args = list(cfg = cfg, tab_visible = shiny::reactive(TRUE)),
  {
    ns <- session$ns
    expect_true(inherits(ns, "function"))
    expect_true(grepl(id, ns("")))
    expect_true(grepl("test", ns("test")))
  }
)

test_that("mod_2scenario_server() registers dlReport as a download handler", {
  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(TRUE)),
    {
      # downloadHandler outputs are registered in the MockShinySession's private
      # $outs list (keyed as "proxy1-<name>"). We check this without triggering
      # a reactive flush (reading output$x directly flushes all pending observers,
      # which errors when slider inputs are NULL in the test context).
      mock_session <- .subset2(session$output, "impl")
      registered <- names(mock_session$.__enclos_env__$private$outs)
      expect_true(
        any(grepl("dlReport", registered)),
        info = paste("Registered outputs:", paste(registered, collapse = ", "))
      )
    }
  )
})

# ---------------------------------------------------------------------------
# Multi-objective (include_moo) server
# ---------------------------------------------------------------------------

test_that("mod_2scenario_server() under MOO reads targets from the active (last) problem's sliders", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  # Keep the solve path inert: only targetData()/active_id() are under test
  local_mocked_bindings(fdefine_multi_problem = function(...) NULL)

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      # Problem 1 and problem 2 have different targets. Run in multi mode with
      # the default priorities: problem 2 is solved last, so only sli2_* drives
      # targetData().
      session$setInputs(
        tabs = "1",
        moo_mode = "multi",
        costid1 = "cost_area",
        costid2 = "cost_area",
        climateid1 = "NA",
        climateid2 = "NA",
        sli1_feature_A = 10,
        sli1_feature_B = 10,
        sli2_feature_A = 55,
        sli2_feature_B = 65,
        silent_sli2_Sea = 25,
        bioregion_sli2_Bioreg = 25,
        analyse = 1
      )
      expect_equal(active_id(), "2")
      targets <- targetData()
      expect_equal(
        targets$target[targets$feature == "feature_A"],
        0.55
      )
      expect_equal(
        targets$target[targets$feature == "feature_B"],
        0.65
      )
    }
  )
})

test_that("mod_2scenario_server() under MOO makes active_id follow the lowest-priority problem on Run", {
  cfg_moo <- make_moo_cfg(3, include_climateChange = FALSE)
  local_mocked_bindings(fdefine_multi_problem = function(...) NULL)

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      # Nothing has been run yet: no multi-objective problem is active
      expect_equal(active_id(), "")

      # Problem 2 is given the lowest priority (3 = solved last)
      session$setInputs(
        tabs = "1",
        moo_mode = "multi",
        moo_priority1 = "1",
        moo_priority2 = "3",
        moo_priority3 = "2",
        sli1_feature_A = 10,
        sli2_feature_A = 55,
        sli3_feature_A = 20,
        analyse = 1
      )
      expect_equal(active_id(), "2")
      expect_equal(
        targetData()$target[targetData()$feature == "feature_A"],
        0.55
      )

      # Invalid (duplicate) priorities abort the solve, so active_id is kept
      session$setInputs(
        moo_priority1 = "1",
        moo_priority2 = "1",
        moo_priority3 = "2",
        analyse = 2
      )
      expect_equal(active_id(), "2")
    }
  )
})

test_that("mod_2scenario_server() under MOO passes the priorities to fdefine_multi_problem(), defaulting to tab order", {
  cfg_moo <- make_moo_cfg(3, include_climateChange = FALSE)
  captured <- NULL
  local_mocked_bindings(
    fdefine_multi_problem = function(..., priority) {
      captured <<- priority
      NULL
    }
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(tabs = "1", moo_mode = "multi", analyse = 1)
      solveObj()
    }
  )
  expect_equal(captured, 1:3)

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(
        tabs = "1",
        moo_mode = "multi",
        moo_priority1 = "3",
        moo_priority2 = "1",
        moo_priority3 = "2",
        analyse = 1
      )
      solveObj()
    }
  )
  expect_equal(captured, c(3L, 1L, 2L))
})

test_that("mod_2scenario_server() under MOO passes the tolerance inputs, N and approach to fdefine_multi_problem()", {
  cfg_moo <- make_moo_cfg(3, include_climateChange = FALSE)
  cfg_moo$options$moo_default_rel_tol <- 0.07
  captured <- NULL
  local_mocked_bindings(
    fdefine_multi_problem = function(
      raw_sf,
      options,
      input,
      Dict,
      N,
      rel_tol,
      approach = "hier",
      priority = seq_len(N)
    ) {
      captured <<- list(N = N, rel_tol = rel_tol, approach = approach)
      NULL
    }
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      # moo_rel_tol2 is cleared (NA): falls back to the default
      session$setInputs(
        tabs = "1",
        moo_mode = "multi",
        moo_approach = "hier",
        moo_rel_tol1 = 0.2,
        moo_rel_tol2 = NA,
        analyse = 1
      )
      expect_null(solveObj())
    }
  )

  expect_equal(captured$N, 3)
  expect_equal(captured$rel_tol, c(0.2, 0.07))
  expect_equal(captured$approach, "hier")
})

test_that("mod_2scenario_server() under MOO falls back to the default tolerance when the inputs are absent", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  cfg_moo$options$moo_default_rel_tol <- NULL
  captured <- NULL
  local_mocked_bindings(
    fdefine_multi_problem = function(
      raw_sf,
      options,
      input,
      Dict,
      N,
      rel_tol,
      approach = "hier",
      priority = seq_len(N)
    ) {
      captured <<- list(rel_tol = rel_tol, approach = approach)
      NULL
    }
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(tabs = "1", moo_mode = "multi", analyse = 1)
      solveObj()
    }
  )

  expect_equal(captured$rel_tol, 0.05)
  expect_equal(captured$approach, "hier")
})

test_that("mod_2scenario_server() under MOO yields no solution (and no display problem) when fdefine_multi_problem() returns NULL", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  local_mocked_bindings(
    fdefine_multi_problem = function(...) NULL
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(tabs = "1", moo_mode = "multi", analyse = 1)
      expect_null(solveObj())
      expect_null(p1Data())
      expect_null(solution())
    }
  )
})

test_that("mod_2scenario_server() under MOO attaches the active problem's cost and feature columns to the solution", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  # Self-contained raw_sf (other test files replace the shared stub): two
  # features and a cost column on a 3-cell grid.
  raw <- sf::st_sf(
    feature_A = c(1, 0, 1),
    feature_B = c(0, 1, 1),
    cost_area = c(1.5, 3, 4.5),
    geometry = sf::st_sfc(
      sf::st_point(c(0, 0)),
      sf::st_point(c(1, 0)),
      sf::st_point(c(2, 0)),
      crs = "EPSG:4326"
    )
  )
  cfg_moo$raw_sf <- raw
  n <- nrow(raw)
  # Mimic prioritizr: solve() returns only the FIRST sub-problem's columns
  fake_solution <- raw[, "feature_A"]
  fake_solution$solution_1 <- c(1, 0, 1)

  local_mocked_bindings(
    fdefine_multi_problem = function(...) structure(list(), class = "fake_mp"),
    fdefine_problem = function(...) structure(list(), class = "fake_p"),
    fsolve_with_log = function(...) list(solution = fake_solution, log = "")
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(
        tabs = "1",
        moo_mode = "multi",
        costid1 = "cost_area",
        costid2 = "cost_area",
        climateid1 = "NA",
        climateid2 = "NA",
        sli2_feature_A = 30,
        sli2_feature_B = 30,
        analyse = 1
      )
      sol <- solution()
      expect_true(all(c("cost_area", "feature_B") %in% names(sol)))
      expect_equal(sol$cost_area, raw$cost_area)
    }
  )
})

test_that("mod_2scenario_server() without MOO solves the single problem (solveObj is p1Data)", {
  local_mocked_bindings(
    fdefine_multi_problem = function(...) stop("must not be called without MOO")
  )
  sentinel <- structure(list(), class = "sentinel_problem")
  local_mocked_bindings(
    fdefine_problem = function(...) sentinel,
    # observers downstream of solution() run on flush; keep them inert
    fsolve_with_log = function(...) list(solution = NULL, log = "")
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(
        tabs = "1",
        costid = "cost_area",
        climateid = "NA",
        sli_feature_A = 35,
        analyse = 1
      )
      expect_identical(solveObj(), sentinel)
    }
  )
})

test_that("mod_2scenario_server() with include_moo but Single-objective selected solves the single problem", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  local_mocked_bindings(
    fdefine_multi_problem = function(...) {
      stop("must not be called in single mode")
    }
  )
  sentinel <- structure(list(), class = "sentinel_problem")
  local_mocked_bindings(
    fdefine_problem = function(...) sentinel,
    fsolve_with_log = function(...) list(solution = NULL, log = "")
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      # moo_mode is "single" (the toggle default); unsuffixed sidebar inputs
      session$setInputs(
        tabs = "1",
        moo_mode = "single",
        costid = "cost_area",
        climateid = "NA",
        sli_feature_A = 35,
        sli_feature_B = 45,
        analyse = 1
      )
      expect_identical(solveObj(), sentinel)
      expect_equal(active_id(), "")
      expect_equal(lock_num(), "")
      targets <- targetData()
      expect_equal(targets$target[targets$feature == "feature_A"], 0.35)
    }
  )
})

test_that("mod_2scenario_server() with include_moo but no moo_mode input yet defaults to Single-objective", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  local_mocked_bindings(
    fdefine_multi_problem = function(...) {
      stop("must not be called in single mode")
    }
  )
  sentinel <- structure(list(), class = "sentinel_problem")
  local_mocked_bindings(
    fdefine_problem = function(...) sentinel,
    fsolve_with_log = function(...) list(solution = NULL, log = "")
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(
        tabs = "1",
        costid = "cost_area",
        climateid = "NA",
        sli_feature_A = 35,
        analyse = 1
      )
      expect_identical(solveObj(), sentinel)
    }
  )
})

test_that("mod_2scenario_server() uses the shared 'm' constraints in multi mode and the unsuffixed ones in single mode", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  local_mocked_bindings(
    fdefine_multi_problem = function(...) NULL,
    # single-mode analysis: keep the solve path inert
    fdefine_problem = function(...) NULL
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(tabs = "1", moo_mode = "multi", analyse = 1)
      expect_equal(lock_num(), "m")

      # lock_num() follows the analysis that was run, not the live toggle
      session$setInputs(moo_mode = "single")
      expect_equal(lock_num(), "m")

      session$setInputs(analyse = 2)
      expect_equal(lock_num(), "")
      expect_equal(active_id(), "")
    }
  )
})

test_that("mod_2scenario_server() toggles the single / MOO sidebars with moo_mode", {
  cfg_moo <- make_moo_cfg(2, include_climateChange = FALSE)
  toggled <- list()
  local_mocked_bindings(
    toggle = function(id, ..., condition = TRUE) {
      toggled[[id]] <<- c(toggled[[id]], condition)
      invisible(NULL)
    },
    .package = "shinyjs"
  )

  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg_moo, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(tabs = "1", moo_mode = "single")
      session$setInputs(moo_mode = "multi")
      session$setInputs(moo_mode = "single")
    }
  )

  expect_equal(toggled$sidebarSingle, c(FALSE, TRUE))
  expect_equal(toggled$sidebarMoo, c(TRUE, FALSE))
})

test_that("mod_2scenario_server() without MOO still reads the unsuffixed sli_ sliders", {
  testServer(
    mod_2scenario_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(TRUE)),
    {
      session$setInputs(
        tabs = "1",
        costid = "cost_area",
        climateid = "NA",
        sli_feature_A = 35,
        sli_feature_B = 45
      )
      targets <- targetData()
      expect_equal(targets$target[targets$feature == "feature_A"], 0.35)
    }
  )
})
