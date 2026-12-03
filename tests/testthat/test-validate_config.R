# tests/testthat/test-validate_config.R
#
# Tests for validate_shinyplanr_data() — exported public function.
# Uses a minimal valid config (schema v2, no `vars` key) and mutates it
# to trigger each of the 11 internal checks individually.

# ---------------------------------------------------------------------------
# Helper: build a minimal valid config matching schema v2
# ---------------------------------------------------------------------------

make_valid_config_v2 <- function() {
  Dict <- data.frame(
    nameCommon = c("Feature A", "Feature B"),
    nameVariable = c("feature_A", "feature_B"),
    category = c("Habitat", "Habitat"),
    categoryID = c("Hab", "Hab"),
    type = c("Feature", "Feature"),
    targetInitial = c(30, 30),
    targetMin = c(0, 0),
    targetMax = c(85, 85),
    includeApp = c(TRUE, TRUE),
    includeJust = c(TRUE, TRUE),
    units = c("", ""),
    justification = c("Stub A.", "Stub B."),
    stringsAsFactors = FALSE
  )
  sidebar <- list(
    scenario = list(
      slider_vars = fcreate_vars(
        "2scenario_ui_1",
        Dict,
        "sli_",
        categoryOut = TRUE,
        byCategory = FALSE
      ),
      slider_varsBioR = fcreate_vars(
        "2scenario_ui_1",
        Dict,
        "sli_",
        categoryOut = TRUE,
        byCategory = TRUE,
        dataType = "Bioregion"
      ),
      slider_varsCat = fcreate_vars(
        "2scenario_ui_1",
        Dict,
        "sli_",
        categoryOut = TRUE,
        byCategory = TRUE
      ),
      check_lockIn = fcreate_check(
        "2scenario_ui_1",
        Dict,
        "LockIn",
        "checkLI_",
        categoryOut = TRUE
      ),
      check_lockOut = fcreate_check(
        "2scenario_ui_1",
        Dict,
        "LockOut",
        "checkLO_",
        categoryOut = TRUE
      )
    ),
    compare = list(
      Vars1 = fcreate_vars("3compare_ui_1", Dict, "sli_", categoryOut = TRUE),
      Vars2 = fcreate_vars("3compare_ui_1", Dict, "sli2_", categoryOut = TRUE),
      check_lockIn1 = fcreate_check(
        "3compare_ui_1",
        Dict,
        "LockIn",
        "check1LI_",
        categoryOut = TRUE
      ),
      check_lockIn2 = fcreate_check(
        "3compare_ui_1",
        Dict,
        "LockIn",
        "check2LI_",
        categoryOut = TRUE
      ),
      check_lockOut1 = fcreate_check(
        "3compare_ui_1",
        Dict,
        "LockOut",
        "check1LO_",
        categoryOut = TRUE
      ),
      check_lockOut2 = fcreate_check(
        "3compare_ui_1",
        Dict,
        "LockOut",
        "check2LO_",
        categoryOut = TRUE
      )
    )
  )
  list(
    schema_version = 2L,
    options = list(
      app_title = "Test App",
      nav_title = "Test Region",
      funder_url = "https://example.com",
      mod_1welcome = TRUE,
      mod_2scenario = TRUE,
      mod_3compare = FALSE,
      mod_4features = FALSE,
      mod_5coverage = FALSE,
      mod_6help = TRUE,
      mod_7credit = FALSE,
      include_report = FALSE,
      include_ess = FALSE,
      include_explore = FALSE,
      include_log = FALSE,
      include_bioregion = FALSE,
      show_logo_funder2 = FALSE,
      funder2_url = "https://spatialplanning.github.io",
      include_climateChange = FALSE,
      climate_change = 0L,
      include_lockedArea = FALSE,
      targetsBy = "individual",
      obj_func = "min_set",
      cCRS = "ESRI:54009"
    ),
    map_theme = ggplot2::theme_bw(),
    bar_theme = ggplot2::theme_bw(),
    Dict = Dict,
    raw_sf = sf::st_sf(
      feature_A = c(0.8, 0.2),
      feature_B = c(0.3, 0.7),
      geometry = sf::st_sfc(
        sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
        sf::st_polygon(list(cbind(c(1, 2, 2, 1, 1), c(0, 0, 1, 1, 0)))),
        crs = "ESRI:54009"
      )
    ),
    bndry = sf::st_sf(
      geometry = sf::st_sfc(
        sf::st_polygon(list(cbind(c(0, 2, 2, 0, 0), c(0, 0, 1, 1, 0)))),
        crs = "ESRI:54009"
      )
    ),
    overlay = sf::st_sf(geometry = sf::st_sfc(crs = "ESRI:54009")),
    sidebar = sidebar,
    tx = list(
      welcome = list(list(title = "Welcome", text = "# Hello"))
    ),
    tx_1footer = "Footer text",
    tx_2solution = "",
    tx_2targets = "",
    tx_2cost = "",
    tx_2climate = "",
    tx_2ess = "",
    tx_6faq = "",
    tx_6technical = "",
    tx_6changelog = ""
  )
}

# ---------------------------------------------------------------------------
# Happy path
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() passes for a fully valid config (strict)", {
  cfg <- make_valid_config_v2()
  expect_message(
    result <- validate_shinyplanr_data(cfg, strict = TRUE),
    regexp = "all.*checks passed"
  )
  expect_true(result)
})

test_that("validate_shinyplanr_data() returns named list of TRUEs in non-strict mode", {
  cfg <- make_valid_config_v2()
  result <- suppressMessages(validate_shinyplanr_data(cfg, strict = FALSE))
  expect_type(result, "list")
  expect_true(all(unlist(result)))
})

# ---------------------------------------------------------------------------
# Check 1a: Dict is not a data frame
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 1 when Dict is not a data frame", {
  cfg <- make_valid_config_v2()
  cfg$Dict <- "not_a_dataframe"
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "Dict_is_dataframe"
  )
})

# ---------------------------------------------------------------------------
# Check 1b: Dict missing required columns
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 1 when Dict is missing required columns", {
  cfg <- make_valid_config_v2()
  cfg$Dict <- cfg$Dict[, c("nameCommon", "nameVariable")] # strip most columns
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "Dict_required_columns"
  )
})

# ---------------------------------------------------------------------------
# Check 2a: raw_sf is not an sf object
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 2 when raw_sf is not sf", {
  cfg <- make_valid_config_v2()
  cfg$raw_sf <- as.data.frame(sf::st_drop_geometry(cfg$raw_sf))
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "raw_sf_is_sf"
  )
})

# ---------------------------------------------------------------------------
# Check 2b: Dict variable missing from raw_sf columns
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 2 when Dict variable absent from raw_sf", {
  cfg <- make_valid_config_v2()
  # Add a Dict row whose nameVariable doesn't exist in raw_sf
  extra_row <- data.frame(
    nameCommon = "Missing Feature",
    nameVariable = "feature_missing",
    category = "Habitat",
    categoryID = "Hab",
    type = "Feature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Not in raw_sf.",
    stringsAsFactors = FALSE
  )
  cfg$Dict <- rbind(cfg$Dict, extra_row)
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "raw_sf_columns_match_Dict"
  )
})

# ---------------------------------------------------------------------------
# Check 3: CRS mismatch between raw_sf and options$cCRS
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 3 when raw_sf CRS mismatches options$cCRS", {
  cfg <- make_valid_config_v2()
  # raw_sf is ESRI:54009 but options says EPSG:4326
  cfg$options$cCRS <- "EPSG:4326"
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "raw_sf_CRS_matches_options_cCRS"
  )
})

# ---------------------------------------------------------------------------
# Check 4: bndry is not a valid sf object
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 4 when bndry is not sf", {
  cfg <- make_valid_config_v2()
  cfg$bndry <- data.frame(x = 1)
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "bndry_is_sf"
  )
})

test_that("validate_shinyplanr_data() fails check 4 when bndry is empty sf", {
  cfg <- make_valid_config_v2()
  cfg$bndry <- sf::st_sf(geometry = sf::st_sfc(crs = "ESRI:54009")) # 0 rows
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "bndry_is_sf"
  )
})

# ---------------------------------------------------------------------------
# Check 5: overlay is not an sf object
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 5 when overlay is not sf", {
  cfg <- make_valid_config_v2()
  cfg$overlay <- list()
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "overlay_is_sf"
  )
})

# ---------------------------------------------------------------------------
# Check 6: bndry CRS does not match raw_sf CRS
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 6 when bndry CRS mismatches raw_sf", {
  cfg <- make_valid_config_v2()
  # Re-project bndry to WGS84 while raw_sf stays in ESRI:54009
  cfg$bndry <- sf::st_transform(cfg$bndry, "EPSG:4326")
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "bndry_CRS_matches_raw_sf"
  )
})

# ---------------------------------------------------------------------------
# Check 7: Feature column is all-zero
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 7 when a Feature column is all-zero", {
  cfg <- make_valid_config_v2()
  cfg$raw_sf$feature_A <- 0 # all zeros
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "no_feature_columns_all_zero_or_NA"
  )
})

test_that("validate_shinyplanr_data() fails check 7 when a Feature column is all-NA", {
  cfg <- make_valid_config_v2()
  cfg$raw_sf$feature_B <- NA_real_
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "no_feature_columns_all_zero_or_NA"
  )
})

# ---------------------------------------------------------------------------
# Check 8: tx structure invalid
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 8 when tx$welcome is missing", {
  cfg <- make_valid_config_v2()
  cfg$tx <- list() # no 'welcome' element
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "tx_welcome_structure"
  )
})

test_that("validate_shinyplanr_data() fails check 8 when tx$welcome entry lacks 'title'", {
  cfg <- make_valid_config_v2()
  cfg$tx$welcome <- list(list(text = "# Hello")) # missing 'title'
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "tx_welcome_structure"
  )
})

# ---------------------------------------------------------------------------
# Check 9: tx_* text fields
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 9 when tx_2solution is NULL", {
  cfg <- make_valid_config_v2()
  cfg$tx_2solution <- NULL
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "tx_2solution_is_character"
  )
})

test_that("validate_shinyplanr_data() fails check 9 when tx_1footer is numeric", {
  cfg <- make_valid_config_v2()
  cfg$tx_1footer <- 42L
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "tx_1footer_is_character"
  )
})

# ---------------------------------------------------------------------------
# Check 10: Feature target values out of 0-100 range
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() fails check 10 when targetMin is negative", {
  cfg <- make_valid_config_v2()
  cfg$Dict$targetMin[1] <- -5
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "feature_targets_in_range_0_100"
  )
})

test_that("validate_shinyplanr_data() fails check 10 when targetMax exceeds 100", {
  cfg <- make_valid_config_v2()
  cfg$Dict$targetMax[2] <- 110
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "feature_targets_in_range_0_100"
  )
})

# ---------------------------------------------------------------------------
# Check 11: No active Cost columns contain zero values
# ---------------------------------------------------------------------------

# Helper: extend the valid config with a Cost row in Dict and a cost column
# in raw_sf so that check 11 has something to exercise.
make_config_with_cost <- function(cost_values = c(10, 20)) {
  cfg <- make_valid_config_v2()

  cost_row <- data.frame(
    nameCommon = "Fishing effort",
    nameVariable = "cost_fishing",
    category = "Cost",
    categoryID = "Cost",
    type = "Cost",
    targetInitial = NA_real_,
    targetMin = NA_real_,
    targetMax = NA_real_,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "hours",
    justification = "Fishing effort.",
    stringsAsFactors = FALSE
  )
  cfg$Dict <- rbind(cfg$Dict, cost_row)

  # Add the cost column to raw_sf (geometry is sticky — just mutate)
  cfg$raw_sf$cost_fishing <- cost_values

  cfg
}

test_that("validate_shinyplanr_data() passes check 11 when Cost column has no zeros", {
  cfg <- make_config_with_cost(cost_values = c(10, 20))
  expect_message(
    result <- validate_shinyplanr_data(cfg, strict = TRUE),
    regexp = "all.*checks passed"
  )
  expect_true(result)
})

test_that("validate_shinyplanr_data() fails check 11 when a Cost column contains a zero", {
  cfg <- make_config_with_cost(cost_values = c(0, 20))
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "no_cost_columns_contain_zeros"
  )
})

test_that("validate_shinyplanr_data() fails check 11 when all Cost values are zero", {
  cfg <- make_config_with_cost(cost_values = c(0, 0))
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "no_cost_columns_contain_zeros"
  )
})

test_that("validate_shinyplanr_data() passes check 11 when no Cost rows exist in Dict", {
  # make_valid_config_v2() has no Cost rows — check 11 should be skipped entirely
  cfg <- make_valid_config_v2()
  expect_false(any(cfg$Dict$type == "Cost"))
  expect_message(
    result <- validate_shinyplanr_data(cfg, strict = TRUE),
    regexp = "all.*checks passed"
  )
  expect_true(result)
})

test_that("validate_shinyplanr_data() passes check 11 for Cost_None regardless of values", {
  # Cost_None is a synthetic equal-area layer — it is excluded from check 11
  # because it is not a real data column and may legitimately contain zeros.
  # We add it to raw_sf with a zero value to confirm check 11 ignores it.
  cfg <- make_valid_config_v2()
  cost_none_row <- data.frame(
    nameCommon = "Equal area",
    nameVariable = "Cost_None",
    category = "Cost",
    categoryID = "Cost",
    type = "Cost",
    targetInitial = NA_real_,
    targetMin = NA_real_,
    targetMax = NA_real_,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Equal area.",
    stringsAsFactors = FALSE
  )
  cfg$Dict <- rbind(cfg$Dict, cost_none_row)
  # Add Cost_None as a column with zeros — check 11 must not flag it
  cfg$raw_sf$Cost_None <- c(0, 0)
  expect_message(
    result <- validate_shinyplanr_data(cfg, strict = TRUE),
    regexp = "all.*checks passed"
  )
  expect_true(result)
})

test_that("validate_shinyplanr_data() check 11 error message names the offending column", {
  cfg <- make_config_with_cost(cost_values = c(0, 5))
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "cost_fishing"
  )
})

test_that("validate_shinyplanr_data() with strict=FALSE records check 11 failure without stopping", {
  cfg <- make_config_with_cost(cost_values = c(0, 20))
  result <- suppressWarnings(suppressMessages(
    validate_shinyplanr_data(cfg, strict = FALSE)
  ))
  expect_false(isTRUE(result[["no_cost_columns_contain_zeros"]]))
})

# ---------------------------------------------------------------------------
# strict = FALSE: collects all failures, returns named list, warns not errors
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() with strict=FALSE returns list and warns on failure", {
  cfg <- make_valid_config_v2()
  cfg$Dict <- "not_a_dataframe"
  expect_warning(
    result <- suppressMessages(validate_shinyplanr_data(cfg, strict = FALSE)),
    regexp = "Dict_is_dataframe"
  )
  expect_type(result, "list")
  expect_false(isTRUE(result[["Dict_is_dataframe"]]))
})

test_that("validate_shinyplanr_data() with strict=FALSE continues past first failure", {
  cfg <- make_valid_config_v2()
  cfg$Dict$targetMax[1] <- 110 # check 10 failure
  cfg$bndry <- data.frame(x = 1) # check 4 failure
  # Should not stop — both failures should appear in result
  result <- suppressWarnings(suppressMessages(
    validate_shinyplanr_data(cfg, strict = FALSE)
  ))
  expect_false(isTRUE(result[["bndry_is_sf"]]))
  expect_false(isTRUE(result[["feature_targets_in_range_0_100"]]))
})

# ---------------------------------------------------------------------------
# config_list not a list — stopifnot fires before any check
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() stops immediately when config_list is not a list", {
  expect_error(
    validate_shinyplanr_data("not_a_list"),
    regexp = "is.list"
  )
})

# ---------------------------------------------------------------------------
# Check 8e: multi-objective optimisation options (only when include_moo)
# ---------------------------------------------------------------------------

test_that("validate_shinyplanr_data() ignores moo_n_problems when include_moo is FALSE", {
  cfg <- make_valid_config_v2()
  cfg$options$include_moo <- FALSE
  cfg$options$moo_n_problems <- 99 # would fail if include_moo were TRUE
  expect_message(
    validate_shinyplanr_data(cfg, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_shinyplanr_data() passes for valid MOO options (N = 2 and 3)", {
  for (n in c(2, 3)) {
    cfg <- make_valid_config_v2()
    cfg$options$include_moo <- TRUE
    cfg$options$moo_n_problems <- n
    expect_message(
      validate_shinyplanr_data(cfg, strict = TRUE),
      regexp = "all.*checks passed"
    )
  }
})

test_that("validate_shinyplanr_data() fails when moo_n_problems is outside 2-3, non-integer or missing", {
  for (bad in list(1, 4, 2.5, NULL, "2", c(2, 3), NA_real_)) {
    cfg <- make_valid_config_v2()
    cfg$options$include_moo <- TRUE
    cfg$options["moo_n_problems"] <- list(bad)
    expect_error(
      suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
      regexp = "moo_n_problems_valid"
    )
  }
})

test_that("validate_shinyplanr_data() validates moo_time_limit (NULL or positive whole number)", {
  ok <- list(NULL, 60, 1L)
  for (val in ok) {
    cfg <- make_valid_config_v2()
    cfg$options$include_moo <- TRUE
    cfg$options$moo_n_problems <- 2
    cfg$options["moo_time_limit"] <- list(val)
    expect_message(
      validate_shinyplanr_data(cfg, strict = TRUE),
      regexp = "all.*checks passed"
    )
  }

  for (bad in list(0, -5, 1.5, "60", NA_real_)) {
    cfg <- make_valid_config_v2()
    cfg$options$include_moo <- TRUE
    cfg$options$moo_n_problems <- 2
    cfg$options["moo_time_limit"] <- list(bad)
    expect_error(
      suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
      regexp = "moo_time_limit_valid"
    )
  }
})


# ===========================================================================
# validate_dict() tests
# ===========================================================================

# ---------------------------------------------------------------------------
# Helper: build a minimal valid full (unfiltered) Dict
# ---------------------------------------------------------------------------

make_valid_dict <- function() {
  data.frame(
    nameCommon = c("Feature A", "Feature B (off)", "Equal Area Cost", "MPAs"),
    nameVariable = c("feature_A", "feature_B", "cost_area", "mpas"),
    category = c("Habitat", "Habitat", "Cost", "Protected Areas"),
    categoryID = c("Hab", "Hab", "Cost", "MPAs"),
    type = c("Feature", "Feature", "Cost", "LockIn"),
    targetInitial = c(30, 30, NA, NA),
    targetMin = c(0, 0, NA, NA),
    targetMax = c(85, 85, NA, NA),
    includeApp = c(TRUE, FALSE, TRUE, TRUE),
    includeJust = c(TRUE, TRUE, TRUE, TRUE),
    units = c("", "", "", ""),
    justification = c("Stub A.", "Stub B.", "Equal area.", "Existing MPAs."),
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------------
# Happy path
# ---------------------------------------------------------------------------

test_that("validate_dict() passes for a fully valid Dict (strict)", {
  d <- make_valid_dict()
  expect_message(
    result <- validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
  expect_true(result)
})

test_that("validate_dict() returns named list of TRUEs in non-strict mode", {
  d <- make_valid_dict()
  result <- suppressMessages(validate_dict(d, strict = FALSE))
  expect_type(result, "list")
  expect_true(all(unlist(result)))
})

# ---------------------------------------------------------------------------
# stopifnot: Dict is not a data frame
# ---------------------------------------------------------------------------

test_that("validate_dict() stops immediately when Dict is not a data frame", {
  expect_error(
    validate_dict("not_a_dataframe"),
    regexp = "is.data.frame"
  )
})

# ---------------------------------------------------------------------------
# Check 1: Required columns missing
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 1 when a required column is missing", {
  d <- make_valid_dict()
  d$justification <- NULL # remove a required column
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "Dict_required_columns"
  )
})

test_that("validate_dict() skips remaining checks after missing-column failure (non-strict)", {
  d <- make_valid_dict()
  d$includeApp <- NULL
  result <- suppressWarnings(suppressMessages(validate_dict(d, strict = FALSE)))
  # Only the required-columns check should be recorded; others are skipped
  expect_false(isTRUE(result[["Dict_required_columns"]]))
  expect_null(result[["includeApp_is_logical"]])
})

# ---------------------------------------------------------------------------
# Check 2: includeApp / includeJust are logical
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 2 when includeApp is integer (Excel 1/0)", {
  d <- make_valid_dict()
  d$includeApp <- as.integer(d$includeApp) # 1L / 0L, as Excel would produce
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "includeApp_is_logical"
  )
})

test_that("validate_dict() fails check 2 when includeApp is character", {
  d <- make_valid_dict()
  d$includeApp <- as.character(d$includeApp) # "TRUE" / "FALSE"
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "includeApp_is_logical"
  )
})

test_that("validate_dict() fails check 2 when includeJust is integer", {
  d <- make_valid_dict()
  d$includeJust <- as.integer(d$includeJust)
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "includeJust_is_logical"
  )
})

# ---------------------------------------------------------------------------
# Check 3: type values from known set
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 3 when type contains a lowercase typo", {
  d <- make_valid_dict()
  d$type[1] <- "feature" # lowercase — common typo
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "Dict_type_values_known"
  )
})

test_that("validate_dict() fails check 3 when type contains a completely unknown value", {
  d <- make_valid_dict()
  d$type[2] <- "Habitat" # not a valid type
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "Dict_type_values_known"
  )
})

test_that("validate_dict() passes check 3 for all known type values", {
  d <- make_valid_dict()
  # Add rows for every known type to confirm none are rejected.
  # "Climate" rows hold metric columns (SST trend etc.) used in the
  # climate-smart dropdown -- they are not features and have no targets.
  extra <- data.frame(
    nameCommon = c("LO", "Bio", "ESS", "Just", "SST Trend"),
    nameVariable = c(
      "lock_out_var",
      "bio_var",
      "ess_var",
      "just_var",
      "sst_trend"
    ),
    category = c("C", "C", "C", "C", "Climate"),
    categoryID = c("C", "C", "C", "C", "Climate"),
    type = c(
      "LockOut",
      "Bioregion",
      "EcosystemServices",
      "Justification",
      "Climate"
    ),
    targetInitial = c(NA, NA, NA, NA, NA),
    targetMin = c(NA, NA, NA, NA, NA),
    targetMax = c(NA, NA, NA, NA, NA),
    includeApp = c(TRUE, TRUE, TRUE, FALSE, TRUE),
    includeJust = c(TRUE, TRUE, TRUE, FALSE, TRUE),
    units = c("", "", "", "", ""),
    justification = c(".", ".", ".", ".", "."),
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, extra)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

# ---------------------------------------------------------------------------
# Check 4: nameVariable unique within type (active rows only)
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 4 when nameVariable is duplicated within a type (both active)", {
  d <- make_valid_dict()
  # Add a second active Feature row with the same nameVariable as the first
  dup_row <- d[1, ] # row 1 has includeApp = TRUE
  d2 <- rbind(d, dup_row)
  expect_error(
    suppressMessages(validate_dict(d2, strict = TRUE)),
    regexp = "nameVariable_unique_within_type"
  )
})

test_that("validate_dict() passes check 4 when duplicate nameVariable has includeApp = FALSE", {
  # The Kiribati scenario: same nameVariable appears twice in the same type,
  # but one row is excluded (includeApp = FALSE). The excluded row cannot
  # cause duplicate slider IDs or prioritizr errors, so this must pass.
  d <- make_valid_dict()
  inactive_dup <- d[1, ]
  inactive_dup$includeApp <- FALSE # excluded — should not trigger check 4
  d2 <- rbind(d, inactive_dup)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() passes check 4 when same nameVariable appears in LockIn AND LockOut", {
  d <- make_valid_dict()
  # MPAs legitimately appear as both LockIn and LockOut
  lockout_row <- data.frame(
    nameCommon = "MPAs",
    nameVariable = "mpas", # same nameVariable as the LockIn row
    category = "Protected Areas",
    categoryID = "MPAs",
    type = "LockOut", # different type — should NOT trigger duplicate check
    targetInitial = NA_real_,
    targetMin = NA_real_,
    targetMax = NA_real_,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Existing MPAs.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, lockout_row)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

# ---------------------------------------------------------------------------
# Check 5: categoryID consistent (and non-blank) within type+category
# ---------------------------------------------------------------------------

test_that("validate_dict() fails when categoryID differs within the same type+category (active rows)", {
  d <- make_valid_dict()
  # Add a second active Habitat/Feature row with a different categoryID than the
  # existing Habitat rows ("Hab") -- same category, inconsistent categoryID.
  bad_row <- data.frame(
    nameCommon = "Feature C",
    nameVariable = "feature_C",
    category = "Habitat",
    categoryID = "Hab2",
    type = "Feature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Stub C.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, bad_row)
  expect_error(
    suppressMessages(validate_dict(d2, strict = TRUE)),
    regexp = "categoryID_consistent_within_category"
  )
})

test_that("validate_dict() fails when categoryID is blank on some active rows of a category", {
  d <- make_valid_dict()
  bad_row <- data.frame(
    nameCommon = "Feature C",
    nameVariable = "feature_C",
    category = "Habitat",
    categoryID = "",
    type = "Feature", # blank categoryID
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Stub C.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, bad_row)
  expect_error(
    suppressMessages(validate_dict(d2, strict = TRUE)),
    regexp = "categoryID_consistent_within_category"
  )
})

test_that("validate_dict() passes check 5 when inconsistent categoryID is on an inactive row", {
  # An inactive row with a wrong categoryID cannot affect sliders or bioregion
  # display at runtime, so check 5 must not fire for it.
  d <- make_valid_dict()
  inactive_bad <- data.frame(
    nameCommon = "Feature C",
    nameVariable = "feature_C",
    category = "Habitat",
    categoryID = "WrongID",
    type = "Feature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = FALSE,
    includeJust = FALSE, # inactive
    units = "",
    justification = "Stub C.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, inactive_bad)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() passes when the same category label is reused across different types with different categoryIDs", {
  # "Protected Areas" legitimately appears as both LockIn and LockOut for
  # MPAs; the check is scoped to (type, category), so this must NOT fail
  # even though a naive category-only check would flag it as inconsistent
  # if the LockIn/LockOut categoryIDs ever differed.
  d <- make_valid_dict()
  lockout_row <- data.frame(
    nameCommon = "MPAs",
    nameVariable = "mpas",
    category = "Protected Areas",
    categoryID = "MPAs", # same categoryID here, but different type
    type = "LockOut",
    targetInitial = NA_real_,
    targetMin = NA_real_,
    targetMax = NA_real_,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Existing MPAs.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, lockout_row)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

# ---------------------------------------------------------------------------
# Check 6: categoryOrder (optional) numeric and consistent within type+category
# ---------------------------------------------------------------------------

test_that("validate_dict() passes when categoryOrder column is absent entirely", {
  d <- make_valid_dict()
  expect_false("categoryOrder" %in% names(d))
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() passes when categoryOrder is numeric and consistent per category", {
  d <- make_valid_dict()
  d$categoryOrder <- c(1, 1, 2, 3) # one value per category, consistent
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() fails when categoryOrder differs within the same type+category (active rows)", {
  d <- make_valid_dict()
  # Add a second active Habitat/Feature row so both rows in the category are
  # active, then give them different categoryOrder values.
  extra <- data.frame(
    nameCommon = "Feature C",
    nameVariable = "feature_C",
    category = "Habitat",
    categoryID = "Hab",
    type = "Feature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Stub C.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, extra)
  # Rows 1 and 5 are both active Habitat/Feature — give them different orders
  d2$categoryOrder <- c(1, NA, 2, 3, 2)
  expect_error(
    suppressMessages(validate_dict(d2, strict = TRUE)),
    regexp = "categoryOrder_valid"
  )
})

test_that("validate_dict() passes check 6 when inconsistent categoryOrder is on an inactive row", {
  # An inactive row with a wrong categoryOrder cannot affect display order at
  # runtime, so check 6 must not fire for it.
  d <- make_valid_dict()
  # Row 2 (feature_B) is already inactive (includeApp = FALSE) in make_valid_dict().
  # Give the two Habitat rows different categoryOrder values: the inactive one
  # disagrees with the active one.
  d$categoryOrder <- c(1, 99, 2, 3) # row 2 (inactive) has 99, row 1 (active) has 1
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() fails when categoryOrder contains a non-numeric value on an active row", {
  d <- make_valid_dict()
  # Row 1 is active — give it a non-numeric categoryOrder
  d$categoryOrder <- c("first", NA, "2", "3")
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "categoryOrder_valid"
  )
})

# ---------------------------------------------------------------------------
# Check 7: At least one active Feature row
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 5 when no Feature rows have includeApp == TRUE", {
  d <- make_valid_dict()
  d$includeApp[d$type == "Feature"] <- FALSE # disable all features
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "at_least_one_active_feature"
  )
})

# ---------------------------------------------------------------------------
# Check 6: Active Feature target values in 0-100 range
# ---------------------------------------------------------------------------

test_that("validate_dict() fails check 6 when an active Feature has targetMin < 0", {
  d <- make_valid_dict()
  d$targetMin[d$type == "Feature" & d$includeApp][1] <- -5
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "active_feature_targets_in_range"
  )
})

test_that("validate_dict() fails check 6 when an active Feature has targetMax > 100", {
  d <- make_valid_dict()
  d$targetMax[d$type == "Feature" & d$includeApp][1] <- 110
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "active_feature_targets_in_range"
  )
})

test_that("validate_dict() passes check 6 when an inactive Feature has out-of-range targets", {
  # includeApp == FALSE rows are not checked for target range — they are not
  # used in the app and the deployer may have left them with placeholder values.
  d <- make_valid_dict()
  d$targetMax[d$type == "Feature" & !d$includeApp][1] <- 999
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

# ---------------------------------------------------------------------------
# Check 9: SilentFeature targets identical within each active category
# ---------------------------------------------------------------------------

make_dict_with_silent <- function() {
  # Two active SilentFeature rows in the same category ("Sea"), plus one
  # regular Feature row so Check 7 (at_least_one_active_feature) passes.
  data.frame(
    nameCommon = c("Feature A", "Silent 1", "Silent 2"),
    nameVariable = c("feature_A", "silent_1", "silent_2"),
    category = c("Habitat", "Sea", "Sea"),
    categoryID = c("Hab", "Sea", "Sea"),
    type = c("Feature", "SilentFeature", "SilentFeature"),
    targetInitial = c(30, 25, 25),
    targetMin = c(0, 0, 0),
    targetMax = c(85, 50, 50),
    includeApp = c(TRUE, TRUE, TRUE),
    includeJust = c(TRUE, TRUE, TRUE),
    units = c("", "", ""),
    justification = c("Stub A.", "Stub S1.", "Stub S2."),
    stringsAsFactors = FALSE
  )
}

test_that("validate_dict() passes check 9 when SilentFeature targets are identical within a category", {
  d <- make_dict_with_silent()
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() fails check 9 when SilentFeature targetMin differs within a category", {
  d <- make_dict_with_silent()
  d$targetMin[d$nameVariable == "silent_2"] <- 10 # differs from silent_1 (0)
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "silentfeature_targets_identical_within_category"
  )
})

test_that("validate_dict() fails check 9 when SilentFeature targetMax differs within a category", {
  d <- make_dict_with_silent()
  d$targetMax[d$nameVariable == "silent_2"] <- 60 # differs from silent_1 (50)
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "silentfeature_targets_identical_within_category"
  )
})

test_that("validate_dict() fails check 9 when SilentFeature targetInitial differs within a category", {
  d <- make_dict_with_silent()
  d$targetInitial[d$nameVariable == "silent_2"] <- 40 # differs from silent_1 (25)
  expect_error(
    suppressMessages(validate_dict(d, strict = TRUE)),
    regexp = "silentfeature_targets_identical_within_category"
  )
})

test_that("validate_dict() passes check 9 when inconsistent SilentFeature rows are inactive", {
  # Inactive rows (includeApp == FALSE) are not checked — they may carry
  # placeholder values and are never used by the slider system.
  d <- make_dict_with_silent()
  d$targetMin[d$nameVariable == "silent_2"] <- 99 # would fail if active
  d$includeApp[d$nameVariable == "silent_2"] <- FALSE
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() passes check 9 when there are no SilentFeature rows at all", {
  d <- make_valid_dict() # no SilentFeature rows
  expect_false(any(d$type == "SilentFeature"))
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() passes check 9 when two SilentFeature categories each have consistent (but different) targets", {
  # "Sea" and "Land" are separate categories — they are allowed to have
  # different target values from each other; only within-category consistency
  # is required.
  d <- make_dict_with_silent()
  # Add a second SilentFeature category "Land" with different (but internally
  # consistent) targets.
  land_rows <- data.frame(
    nameCommon = c("Land 1", "Land 2"),
    nameVariable = c("land_1", "land_2"),
    category = c("Land", "Land"),
    categoryID = c("Land", "Land"),
    type = c("SilentFeature", "SilentFeature"),
    targetInitial = c(10, 10),
    targetMin = c(5, 5),
    targetMax = c(40, 40),
    includeApp = c(TRUE, TRUE),
    includeJust = c(TRUE, TRUE),
    units = c("", ""),
    justification = c("L1.", "L2."),
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, land_rows)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

# ---------------------------------------------------------------------------
# Check 4b: nameVariable unique across active Feature + SilentFeature + Bioregion
# ---------------------------------------------------------------------------

test_that("validate_dict() passes check 4b when no nameVariable is shared across feature types", {
  # make_valid_dict() has only Feature rows — no cross-type duplicates possible
  d <- make_valid_dict()
  expect_message(
    validate_dict(d, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() fails check 4b when same nameVariable is active in Feature and SilentFeature", {
  d <- make_valid_dict()
  # Add an active SilentFeature row with the same nameVariable as an existing Feature row
  dup_row <- data.frame(
    nameCommon = "Feature A (silent)",
    nameVariable = "feature_A", # same as the Feature row
    category = "Sea",
    categoryID = "Sea",
    type = "SilentFeature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Dup.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, dup_row)
  expect_error(
    validate_dict(d2, strict = TRUE),
    regexp = "nameVariable_unique_across_feature_types"
  )
})

test_that("validate_dict() fails check 4b when same nameVariable is active in Feature and Bioregion", {
  d <- make_valid_dict()
  bio_row <- data.frame(
    nameCommon = "Feature A (bioregion)",
    nameVariable = "feature_A", # same as the Feature row
    category = "Bioregion A",
    categoryID = "BioA",
    type = "Bioregion",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Bio.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, bio_row)
  expect_error(
    validate_dict(d2, strict = TRUE),
    regexp = "nameVariable_unique_across_feature_types"
  )
})

test_that("validate_dict() passes check 4b when duplicate nameVariable is inactive in one type", {
  d <- make_valid_dict()
  # Same nameVariable as Feature row, but includeApp = FALSE → not active → no conflict
  inactive_dup <- data.frame(
    nameCommon = "Feature A (silent, inactive)",
    nameVariable = "feature_A",
    category = "Sea",
    categoryID = "Sea",
    type = "SilentFeature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = FALSE, # inactive — should not trigger check 4b
    includeJust = FALSE,
    units = "",
    justification = "",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, inactive_dup)
  expect_message(
    validate_dict(d2, strict = TRUE),
    regexp = "all.*checks passed"
  )
})

test_that("validate_dict() error message for check 4b names the offending nameVariable and types", {
  d <- make_valid_dict()
  dup_row <- data.frame(
    nameCommon = "Feature A (silent)",
    nameVariable = "feature_A",
    category = "Sea",
    categoryID = "Sea",
    type = "SilentFeature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Dup.",
    stringsAsFactors = FALSE
  )
  d2 <- rbind(d, dup_row)
  expect_error(
    validate_dict(d2, strict = TRUE),
    regexp = "feature_A"
  )
})

# ---------------------------------------------------------------------------
# strict = FALSE: collects all failures, returns named list, warns not errors
# ---------------------------------------------------------------------------

test_that("validate_dict() with strict=FALSE returns list and warns on failure", {
  d <- make_valid_dict()
  # Add a second active Feature so that corrupting type[1] does not also
  # trigger the at_least_one_active_feature check (which would produce a
  # second, unexpected warning and cause the test to fail).
  extra_feature <- data.frame(
    nameCommon = "Feature C",
    nameVariable = "feature_C",
    category = "Habitat",
    categoryID = "Hab",
    type = "Feature",
    targetInitial = 30,
    targetMin = 0,
    targetMax = 85,
    includeApp = TRUE,
    includeJust = TRUE,
    units = "",
    justification = "Stub C.",
    stringsAsFactors = FALSE
  )
  d <- rbind(d, extra_feature)
  d$type[1] <- "feature" # unknown type — feature_C keeps Check 5 passing
  expect_warning(
    result <- suppressMessages(validate_dict(d, strict = FALSE)),
    regexp = "Dict_type_values_known"
  )
  expect_type(result, "list")
  expect_false(isTRUE(result[["Dict_type_values_known"]]))
})

test_that("validate_dict() with strict=FALSE continues past first failure", {
  d <- make_valid_dict()
  d$type[1] <- "feature" # check 3 failure
  d$includeApp <- as.integer(d$includeApp) # check 2 failure
  result <- suppressWarnings(suppressMessages(validate_dict(d, strict = FALSE)))
  expect_false(isTRUE(result[["includeApp_is_logical"]]))
  expect_false(isTRUE(result[["Dict_type_values_known"]]))
})

# ---------------------------------------------------------------------------
# Check 8f: regional climate data (options$mod_7climate)
# ---------------------------------------------------------------------------

# Build a valid config with mod_7climate = TRUE: two Climate Dict rows, a
# matching packed regional raster, and an EPSG:4326 regional polygon.
make_valid_config_climate <- function(
  layer_names = c("sst", "sal"),
  raster_crs = "EPSG:4326",
  polygon_crs = 4326
) {
  cfg <- make_valid_config_v2()
  cfg$options$mod_7climate <- TRUE

  cfg$Dict <- rbind(
    cfg$Dict,
    data.frame(
      nameCommon = c("SST trend", "Salinity trend"),
      nameVariable = c("sst", "sal"),
      category = c("Climate", "Climate"),
      categoryID = c("Clim", "Clim"),
      type = c("Climate", "Climate"),
      targetInitial = c(NA, NA),
      targetMin = c(NA, NA),
      targetMax = c(NA, NA),
      includeApp = c(TRUE, TRUE),
      includeJust = c(TRUE, TRUE),
      units = c("", ""),
      justification = c("SST.", "Salinity."),
      stringsAsFactors = FALSE
    )
  )
  # raw_sf must contain the Climate columns (check 2).
  cfg$raw_sf$sst <- c(0.1, 0.2)
  cfg$raw_sf$sal <- c(0.3, 0.4)

  r <- terra::rast(
    nrows = 2,
    ncols = 2,
    xmin = 0,
    xmax = 4,
    ymin = 0,
    ymax = 2,
    crs = raster_crs,
    nlyrs = length(layer_names),
    vals = seq_len(4 * length(layer_names))
  )
  names(r) <- layer_names

  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 4, 4, 0, 0), c(0, 0, 2, 2, 0)))),
      crs = polygon_crs
    )
  )

  cfg$climate_regional <- list(raster = terra::wrap(r), polygon = poly)
  cfg
}

test_that("validate_shinyplanr_data() passes for valid mod_7climate config", {
  cfg <- make_valid_config_climate()
  expect_true(suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)))
})

test_that("validate_shinyplanr_data() ignores climate_regional when mod_7climate is FALSE", {
  cfg <- make_valid_config_climate()
  cfg$options$mod_7climate <- FALSE
  cfg$climate_regional <- NULL
  expect_true(suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)))
})

test_that("validate_shinyplanr_data() fails when mod_7climate is TRUE but climate_regional is missing", {
  cfg <- make_valid_config_climate()
  cfg$climate_regional <- NULL
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_present"
  )
})

test_that("validate_shinyplanr_data() accepts an sfc (st_union) regional polygon", {
  cfg <- make_valid_config_climate()
  # sf::st_union() returns a bare geometry set (sfc), not an sf data frame.
  cfg$climate_regional$polygon <- sf::st_geometry(cfg$climate_regional$polygon)
  expect_s3_class(cfg$climate_regional$polygon, "sfc")
  expect_true(suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)))
})

test_that("validate_shinyplanr_data() still checks the CRS of an sfc regional polygon", {
  cfg <- make_valid_config_climate(polygon_crs = 3857)
  cfg$climate_regional$polygon <- sf::st_geometry(cfg$climate_regional$polygon)
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_polygon_CRS_4326"
  )
})

test_that("validate_shinyplanr_data() rejects a regional polygon that is neither sf nor sfc, with a fix", {
  cfg <- make_valid_config_climate()
  cfg$climate_regional$polygon <- "not a polygon"
  err <- tryCatch(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    error = function(e) conditionMessage(e)
  )
  expect_match(err, "climate_regional_polygon_is_sf", fixed = TRUE)
  expect_match(err, "character", fixed = TRUE)
  expect_match(err, "sf::st_sf()", fixed = TRUE)
})

test_that("validate_shinyplanr_data() names a missing climate_regional key with what was found", {
  cfg <- make_valid_config_climate()
  cfg$climate_regional <- NULL
  err <- tryCatch(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    error = function(e) conditionMessage(e)
  )
  expect_match(err, "climate_regional_present", fixed = TRUE)
  expect_match(err, "NULL", fixed = TRUE)
  expect_match(err, "RegionalClimate.rda", fixed = TRUE)
})

test_that("validate_shinyplanr_data() reports a missing raster separately from the polygon", {
  cfg <- make_valid_config_climate()
  cfg$climate_regional$raster <- NULL
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_raster_present"
  )
})

test_that("validate_shinyplanr_data() fails when a raster layer has no Dict Climate row", {
  cfg <- make_valid_config_climate(layer_names = c("sst", "typo_layer"))
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_layer_names_match_Dict"
  )
})

test_that("validate_shinyplanr_data() fails when a Dict Climate row has no raster layer", {
  cfg <- make_valid_config_climate(layer_names = "sst")
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_layer_names_match_Dict"
  )
})

test_that("validate_shinyplanr_data() fails when the regional raster is not EPSG:4326", {
  cfg <- make_valid_config_climate(raster_crs = "EPSG:3857")
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_raster_CRS_4326"
  )
})

test_that("validate_shinyplanr_data() fails when the regional polygon is not EPSG:4326", {
  cfg <- make_valid_config_climate(polygon_crs = 3857)
  expect_error(
    suppressMessages(validate_shinyplanr_data(cfg, strict = TRUE)),
    regexp = "climate_regional_polygon_CRS_4326"
  )
})
