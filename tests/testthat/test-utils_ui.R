# tests/testthat/test-utils_ui.R
#
# Tests for utils_ui.R:
#   fcreate_vars()            — pure data wrangling, no Shiny session needed
#   fcreate_check()           — pure data wrangling, no Shiny session needed
#   fcustom_sliderCategory()  — returns Shiny tag lists; testable without a
#                               running Shiny session because tag construction
#                               is pure R
#
# Design rationale
# ----------------
# All three functions build UI metadata or Shiny tag objects from plain data
# frames. They have no reactive dependencies and no side-effects, so they can
# be called directly in tests.
#
# fcustom_slider() and fcustom_checkCategory() are also pure but are already
# exercised indirectly through fcustom_sliderCategory() and
# fcustom_checkCategory() respectively.
#
# Coverage gap (94.3%): the byCategory = TRUE branch of
# fcustom_sliderCategory() (lines ~191-201) has 0 hits. The fcreate_vars()
# byCategory path (lines ~52-62) is also uncovered. These tests close both
# gaps.

# ---------------------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------------------

make_dict_ui <- function() {
  data.frame(
    nameCommon = c("Feature A", "Feature B", "Feature C"),
    nameVariable = c("feature_A", "feature_B", "feature_C"),
    category = c("Habitat", "Habitat", "Coral"),
    categoryID = c("Hab", "Hab", "Cor"),
    type = c("Feature", "Feature", "Feature"),
    targetInitial = c(30L, 40L, 50L),
    targetMin = c(0L, 0L, 0L),
    targetMax = c(85L, 85L, 85L),
    includeApp = c(TRUE, TRUE, TRUE),
    includeJust = c(TRUE, TRUE, TRUE),
    justification = c("A.", "B.", "C."),
    stringsAsFactors = FALSE
  )
}

make_dict_lock <- function() {
  data.frame(
    nameCommon = c("MPAs", "Reserves"),
    nameVariable = c("mpas", "reserves"),
    category = c("Protected", "Protected"),
    categoryID = c("Prot", "Prot"),
    type = c("LockIn", "LockIn"),
    targetInitial = c(NA_real_, NA_real_),
    targetMin = c(NA_real_, NA_real_),
    targetMax = c(NA_real_, NA_real_),
    includeApp = c(TRUE, TRUE),
    includeJust = c(FALSE, FALSE),
    justification = c(NA_character_, NA_character_),
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------------
# fcreate_vars() — basic structure
# ---------------------------------------------------------------------------

test_that("fcreate_vars() returns a data frame with expected columns (no category)", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_"
  )

  expect_s3_class(result, "data.frame")
  expect_true("id" %in% names(result))
  expect_true("id_in" %in% names(result))
  expect_true("nameCommon" %in% names(result))
  expect_true("targetMin" %in% names(result))
  expect_true("targetMax" %in% names(result))
  expect_true("targetInitial" %in% names(result))
  # category columns should NOT be present when categoryOut = FALSE
  expect_false("category" %in% names(result))
  expect_false("categoryID" %in% names(result))
})

test_that("fcreate_vars() builds correct id_in values", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_"
  )

  expect_true("sli_feature_A" %in% result$id_in)
  expect_true("sli_feature_B" %in% result$id_in)
  expect_true("sli_feature_C" %in% result$id_in)
})

test_that("fcreate_vars() filters to the requested dataType", {
  Dict <- make_dict_ui()
  # Add a Cost row that should be excluded when dataType = "Feature"
  Dict <- rbind(
    Dict,
    data.frame(
      nameCommon = "Cost",
      nameVariable = "Cost_Area",
      category = "Cost",
      categoryID = "Cost",
      type = "Cost",
      targetInitial = NA_real_,
      targetMin = NA_real_,
      targetMax = NA_real_,
      includeApp = TRUE,
      includeJust = FALSE,
      justification = NA_character_,
      stringsAsFactors = FALSE
    )
  )

  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = Dict,
    name_check = "sli_",
    dataType = "Feature"
  )

  expect_false("sli_Cost_Area" %in% result$id_in)
  expect_equal(nrow(result), 3L)
})

test_that("fcreate_vars() returns category columns when categoryOut = TRUE", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  expect_true("category" %in% names(result))
  expect_true("categoryID" %in% names(result))
})

# ---------------------------------------------------------------------------
# fcreate_vars() — byCategory = TRUE path (the coverage gap)
# ---------------------------------------------------------------------------

test_that("fcreate_vars() with byCategory = TRUE returns one row per category", {
  # Dict has 2 Habitat features and 1 Coral feature → 2 categories
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  expect_equal(nrow(result), 2L)
  expect_setequal(result$nameCommon, c("Habitat", "Coral"))
})

test_that("fcreate_vars() byCategory id_in uses name_check prefix directly (no master_ prepend)", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  # id_in should be "sli_<categoryID>" — fcreate_vars() uses name_check directly
  expect_true(all(grepl("^sli_", result$id_in)))
  expect_false(any(grepl("^master_", result$id_in)))
})

test_that("fcreate_vars() byCategory targetMin is min across category features", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  hab_row <- result[result$nameCommon == "Habitat", ]
  # Both Habitat features have targetMin = 0
  expect_equal(hab_row$targetMin, 0L)
})

test_that("fcreate_vars() byCategory targetMax is max across category features", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  hab_row <- result[result$nameCommon == "Habitat", ]
  # Both Habitat features have targetMax = 85
  expect_equal(hab_row$targetMax, 85L)
})

test_that("fcreate_vars() byCategory targetInitial is rounded mean across category", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  hab_row <- result[result$nameCommon == "Habitat", ]
  # Habitat features: targetInitial = 30, 40 → mean = 35
  expect_equal(hab_row$targetInitial, 35L)
})

# ---------------------------------------------------------------------------
# fcreate_vars() — SilentFeature label includes (n = XX) count
# ---------------------------------------------------------------------------

test_that("fcreate_vars() SilentFeature byCategory labels include (n = XX) count", {
  dict_silent <- data.frame(
    nameCommon = c(
      "Wahoo",
      "Mahi Mahi",
      "Swordfish",
      "Black Noddy",
      "Brown Noddy"
    ),
    nameVariable = c("wahoo", "mahi", "sword", "b_noddy", "br_noddy"),
    category = c("Fish", "Fish", "Fish", "Birds", "Birds"),
    categoryID = c("Fish", "Fish", "Fish", "Birds", "Birds"),
    type = rep("SilentFeature", 5),
    targetInitial = rep(30L, 5),
    targetMin = rep(0L, 5),
    targetMax = rep(85L, 5),
    includeApp = rep(TRUE, 5),
    includeJust = rep(TRUE, 5),
    justification = rep("", 5),
    stringsAsFactors = FALSE
  )

  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = dict_silent,
    name_check = "silent_sli_",
    categoryOut = TRUE,
    byCategory = TRUE,
    dataType = "SilentFeature"
  )

  # Fish has 3 features, Birds has 2 features
  expect_equal(nrow(result), 2L)
  expect_true("Fish (n = 3)" %in% result$nameCommon)
  expect_true("Birds (n = 2)" %in% result$nameCommon)
})

test_that("fcreate_vars() Feature byCategory labels do NOT include (n = XX) count", {
  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE,
    dataType = "Feature"
  )

  # Regular Feature labels should be plain category names, no count suffix
  expect_false(any(grepl("\\(n = ", result$nameCommon)))
  expect_setequal(result$nameCommon, c("Habitat", "Coral"))
})

# ---------------------------------------------------------------------------
# fcreate_check() — basic structure
# ---------------------------------------------------------------------------

test_that("fcreate_check() returns a data frame with expected columns (no category)", {
  result <- shinyplanr:::fcreate_check(
    id = "mod1",
    Dict = make_dict_lock(),
    idType = "LockIn",
    name_check = "checkLI_"
  )

  expect_s3_class(result, "data.frame")
  expect_named(result, c("id", "id_in", "nameCommon"))
})

test_that("fcreate_check() builds correct id_in values", {
  result <- shinyplanr:::fcreate_check(
    id = "mod1",
    Dict = make_dict_lock(),
    idType = "LockIn",
    name_check = "checkLI_"
  )

  expect_true("checkLI_mpas" %in% result$id_in)
  expect_true("checkLI_reserves" %in% result$id_in)
})

test_that("fcreate_check() includes category column when categoryOut = TRUE", {
  result <- shinyplanr:::fcreate_check(
    id = "mod1",
    Dict = make_dict_lock(),
    idType = "LockIn",
    name_check = "checkLI_",
    categoryOut = TRUE
  )

  expect_named(result, c("id", "id_in", "nameCommon", "category"))
  expect_true("Protected" %in% result$category)
})

test_that("fcreate_check() filters to the requested idType", {
  Dict <- rbind(
    make_dict_lock(),
    data.frame(
      nameCommon = "Exclude Zone",
      nameVariable = "excl_zone",
      category = "Exclusion",
      categoryID = "Excl",
      type = "LockOut",
      targetInitial = NA_real_,
      targetMin = NA_real_,
      targetMax = NA_real_,
      includeApp = TRUE,
      includeJust = FALSE,
      justification = NA_character_,
      stringsAsFactors = FALSE
    )
  )

  result <- shinyplanr:::fcreate_check(
    id = "mod1",
    Dict = Dict,
    idType = "LockIn",
    name_check = "checkLI_"
  )

  # LockOut row should not appear
  expect_false("checkLI_excl_zone" %in% result$id_in)
  expect_equal(nrow(result), 2L)
})

# ---------------------------------------------------------------------------
# fcustom_sliderCategory() — NULL / empty guard
# ---------------------------------------------------------------------------

test_that("fcustom_sliderCategory() returns NULL when varsIn is NULL", {
  result <- shinyplanr:::fcustom_sliderCategory(NULL, labelNum = 1)
  expect_null(result)
})

test_that("fcustom_sliderCategory() returns NULL when varsIn has 0 rows", {
  empty <- make_dict_ui()[0, ] # 0-row data frame with correct columns
  result <- shinyplanr:::fcustom_sliderCategory(empty, labelNum = 1)
  expect_null(result)
})

# ---------------------------------------------------------------------------
# fcustom_sliderCategory() — byCategory = FALSE (default path)
# ---------------------------------------------------------------------------

test_that("fcustom_sliderCategory() returns a list when byCategory = FALSE", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE
  )

  expect_type(result, "list")
  # 2 categories × 2 entries (header + sliders) = 4 list elements
  expect_length(result, 4L)
})

test_that("fcustom_sliderCategory() labelCategory = FALSE renders spacer heading and lock toggle", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = FALSE,
    lock_prefix = "lock_"
  )

  # After the change, the header element is a shiny.tag div (not raw html)
  # containing both the invisible spacer and the lock toggle.
  header_el <- result[[1]]
  expect_true(inherits(header_el, "shiny.tag"))
  html_str <- as.character(header_el)
  # Should contain the invisible spacer
  expect_match(html_str, "&nbsp;", fixed = TRUE)
  # shinyWidgets::materialSwitch() renders with class "sw-material-switch-input"
  # (not the literal string "materialSwitch" which is only the R function name)
  expect_match(html_str, "sw-material-switch-input", fixed = TRUE)
})

test_that("fcustom_sliderCategory() labelCategory = TRUE renders a lock toggle with lock_prefix", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = TRUE,
    lock_prefix = "lock_"
  )

  # The header element (odd index) should be a div containing the lock toggle.
  # materialSwitch renders with an input id containing the lock_prefix + categoryID.
  header_el <- result[[1]]
  html_str <- as.character(header_el)
  # Should contain the lock toggle input id: lock_<categoryID>
  expect_match(html_str, "lock_", fixed = TRUE)
})

test_that("fcustom_sliderCategory() lock toggle id uses custom lock_prefix", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result_lock1 <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = TRUE,
    lock_prefix = "lock1_"
  )
  result_lock2 <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = TRUE,
    lock_prefix = "lock2_"
  )

  html1 <- as.character(result_lock1[[1]])
  html2 <- as.character(result_lock2[[1]])

  expect_match(html1, "lock1_", fixed = TRUE)
  expect_match(html2, "lock2_", fixed = TRUE)
  # Ensure the prefixes are distinct
  expect_false(grepl("lock2_", html1, fixed = TRUE))
  expect_false(grepl("lock1_", html2, fixed = TRUE))
})

test_that("fcustom_sliderCategory() byCategory = TRUE does not render lock toggle", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = TRUE,
    lock_prefix = "lock_"
  )

  # byCategory = TRUE: no header elements, just slider lists — no lock toggle.
  # Section-level locks (silent features, bioregions) are added outside
  # fcustom_sliderCategory() in the module UI, not inside this function.
  # result is a list so as.character() returns a vector; collapse before grepl.
  # shinyWidgets::materialSwitch() renders with class "sw-material-switch-input".
  html_str <- paste(as.character(result), collapse = "")
  expect_false(grepl("sw-material-switch-input", html_str, fixed = TRUE))
})

test_that("fcustom_sliderCategory() lock_label parameter controls toggle label text", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result_default <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = TRUE,
    lock_prefix = "lock_"
    # lock_label defaults to "Lock targets"
  )

  result_custom <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = TRUE,
    lock_prefix = "lock_",
    lock_label = "Lock Scenario 1 targets"
  )

  html_default <- as.character(result_default[[1]])
  html_custom <- as.character(result_custom[[1]])

  # Default label
  expect_match(html_default, "Lock targets", fixed = TRUE)
  # Custom label
  expect_match(html_custom, "Lock Scenario 1 targets", fixed = TRUE)
  # Default should NOT contain the custom label text
  expect_false(grepl("Lock Scenario 1 targets", html_default, fixed = TRUE))
})

test_that("fcustom_sliderCategory() lock_label applies to labelCategory = FALSE branch too", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE,
    labelCategory = FALSE,
    lock_prefix = "lock2_",
    lock_label = "Lock Scenario 2 targets"
  )

  html_str <- as.character(result[[1]])
  expect_match(html_str, "Lock Scenario 2 targets", fixed = TRUE)
  expect_match(html_str, "lock2_", fixed = TRUE)
})

test_that("fcustom_sliderCategory() omits the lock toggle for single-feature categories", {
  # make_dict_ui(): Habitat has 2 features, Coral has 1.
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE
  )

  for (label_category in c(TRUE, FALSE)) {
    result <- shinyplanr:::fcustom_sliderCategory(
      vars,
      labelNum = 1,
      byCategory = FALSE,
      labelCategory = label_category,
      lock_prefix = "lock_"
    )

    # Header elements are at odd indices: 1 = Habitat, 3 = Coral.
    habitat_html <- as.character(result[[1]])
    coral_html <- as.character(result[[3]])

    expect_match(habitat_html, "sw-material-switch-input", fixed = TRUE)
    expect_false(grepl("sw-material-switch-input", coral_html, fixed = TRUE))
  }

  # Column alignment spacer is kept even when the toggle is dropped.
  spacer <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    labelCategory = FALSE
  )
  expect_match(as.character(spacer[[3]]), "&nbsp;", fixed = TRUE)
})

# ---------------------------------------------------------------------------
# fcustom_sliderCategory() — byCategory = TRUE (the coverage gap)
# ---------------------------------------------------------------------------

test_that("fcustom_sliderCategory() returns a list when byCategory = TRUE", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = TRUE
  )

  expect_type(result, "list")
})

test_that("fcustom_sliderCategory() byCategory = TRUE returns one entry per category", {
  # Dict has 2 categories (Habitat, Coral) → 2 master sliders
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = TRUE
  )

  # byCategory = TRUE: one list entry per category (no separate header entries)
  expect_length(result, 2L)
})

test_that("fcustom_sliderCategory() byCategory = TRUE entries are lists of slider tags", {
  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = make_dict_ui(),
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = TRUE
  )

  # Each element is a list produced by purrr::pmap → list of shiny.tag objects
  expect_type(result[[1]], "list")
  expect_type(result[[2]], "list")
})

test_that("fcustom_sliderCategory() byCategory = TRUE slider ids use name_check prefix directly", {
  # Pass an explicit prefix so the test is self-documenting about the convention:
  # fcreate_vars() now uses name_check directly (no "master_" prepend), so
  # Bioregion callers pass "bioregion_sli_" and SilentFeature callers pass
  # "silent_sli_". Here we use "bioregion_sli_" to mirror the Bioregion case.
  dict_bio <- data.frame(
    nameCommon = c("Zone 1", "Zone 2"),
    nameVariable = c("zone_1", "zone_2"),
    category = c("EnviroZone", "EnviroZone"),
    categoryID = c("EnviroZone", "EnviroZone"),
    type = rep("Bioregion", 2),
    targetInitial = rep(30L, 2),
    targetMin = rep(0L, 2),
    targetMax = rep(85L, 2),
    includeApp = rep(TRUE, 2),
    includeJust = rep(TRUE, 2),
    justification = rep("", 2),
    stringsAsFactors = FALSE
  )

  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = dict_bio,
    name_check = "bioregion_sli_",
    categoryOut = TRUE,
    byCategory = TRUE,
    dataType = "Bioregion"
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = TRUE
  )

  # Each element of result is a list (from purrr::pmap) of sliderInput div tags.
  # sliderInput wraps everything in a div; the label child has
  # attribs$id = "<namespace>-<id_in>-label".  We extract those label ids to
  # confirm the bioregion_sli_ prefix is present.
  all_slider_divs <- unlist(result, recursive = FALSE)
  label_ids <- vapply(
    all_slider_divs,
    function(tag) {
      tag$children[[1]]$attribs$id
    },
    character(1)
  )
  expect_true(all(grepl("bioregion_sli_", label_ids)))
  expect_false(any(grepl("^master_", label_ids)))
})

# ---------------------------------------------------------------------------
# Integration: forder_dict_categories() ordering propagates through
# fcreate_vars() / fcustom_sliderCategory() (row-order consumers) AND
# create_fancy_dropdown() (factor-level / group_by() consumer).
#
# This is a regression test for the category-ordering fix: it deliberately
# builds a Dict where alphabetical-by-category-label order would DISAGREE
# with the intended order, so a passing test can only be explained by
# forder_dict_categories() actually being respected end-to-end.
# ---------------------------------------------------------------------------

make_ordering_dict <- function() {
  # Categories deliberately named so alphabetical-by-category-label order
  # ("Aardvark Zone" < "Zebra Zone") is the OPPOSITE of the intended order
  # (Zebra Zone first, via categoryOrder = 1).
  data.frame(
    nameCommon = c("Feature Z", "Feature A", "Cost X"),
    nameVariable = c("feature_z", "feature_a", "cost_x"),
    category = c("Zebra Zone", "Aardvark Zone", "Cost"),
    categoryID = c("Zebra", "Aardvark", "Cost"),
    categoryOrder = c(1, 2, NA),
    type = c("Feature", "Feature", "Cost"),
    targetInitial = c(30, 30, NA),
    targetMin = c(0, 0, NA),
    targetMax = c(85, 85, NA),
    includeApp = TRUE,
    includeJust = TRUE,
    justification = "Stub.",
    stringsAsFactors = FALSE
  )
}

test_that("fcustom_sliderCategory() (byCategory = FALSE) respects forder_dict_categories() order, not alphabetical", {
  Dict <- shinyplanr:::forder_dict_categories(make_ordering_dict())

  vars <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = Dict,
    name_check = "sli_",
    categoryOut = TRUE,
    dataType = "Feature"
  )

  result <- shinyplanr:::fcustom_sliderCategory(
    vars,
    labelNum = 1,
    byCategory = FALSE
  )

  # 2 categories x 2 entries (header, sliders) = 4. Header at index 1 should
  # be "Zebra Zone" (categoryOrder = 1), NOT "Aardvark Zone" (alphabetical).
  header_1 <- result[[1]]
  expect_true(grepl("Zebra Zone", as.character(header_1)))
})

test_that("fcreate_vars(byCategory = TRUE) master sliders respect forder_dict_categories() order", {
  Dict <- shinyplanr:::forder_dict_categories(make_ordering_dict())

  result <- shinyplanr:::fcreate_vars(
    id = "mod1",
    Dict = Dict,
    name_check = "sli_",
    categoryOut = TRUE,
    byCategory = TRUE,
    dataType = "Feature"
  )

  # dplyr::summarise(.by = "category") on an ordered factor preserves the
  # factor's level order in its output, so row 1 should be Zebra Zone.
  expect_equal(as.character(result$nameCommon[1]), "Zebra Zone")
  expect_equal(as.character(result$nameCommon[2]), "Aardvark Zone")
})

test_that("create_fancy_dropdown() respects forder_dict_categories() order via group_by() on the ordered factor", {
  Dict <- shinyplanr:::forder_dict_categories(make_ordering_dict())

  # create_fancy_dropdown() is defined in R/utils_ui.R and used by mod_2scenario /
  # mod_3compare / mod_4features. It filters internally, so pass the full Dict.
  widget <- shinyplanr:::create_fancy_dropdown(
    id = "mod1",
    id_in = "testdrop",
    Dict = Dict
  )

  # shiny::selectInput() renders its <optgroup> choices as a single raw HTML
  # string (an "html"-classed child), not as separate tag objects, so the
  # group order must be recovered by parsing that HTML text rather than by
  # walking the tag tree. The order of <optgroup label="..."> matches
  # dplyr::group_split() emission order, which follows factor level order
  # for an ordered-factor grouping key (not alphabetical).
  html_str <- as.character(widget)
  optgroup_labels <- regmatches(
    html_str,
    gregexpr('(?<=<optgroup label=")[^"]+', html_str, perl = TRUE)
  )[[1]]

  expect_equal(optgroup_labels[1], "Zebra Zone")
  expect_equal(optgroup_labels[2], "Aardvark Zone")
  expect_equal(optgroup_labels[3], "Cost")
})

test_that("create_fancy_dropdown() does not error when Dict$category is an ordered factor (map_chr/as.character fix)", {
  # Regression test for the purrr::map_chr() + factor incompatibility:
  # map_chr() requires a character result and does NOT coerce factors, so
  # without the as.character() fix in create_fancy_dropdown() this would
  # error with "Result must be a single string, not a factor object".
  Dict <- shinyplanr:::forder_dict_categories(make_ordering_dict())

  expect_no_error(
    shinyplanr:::create_fancy_dropdown(
      id = "mod1",
      id_in = "testdrop",
      Dict = Dict
    )
  )
})

# ---------------------------------------------------------------------------
# fobjective_options_ui()
# ---------------------------------------------------------------------------

test_that("fobjective_options_ui() names inputs with the suffix and preselects options$obj_func", {
  ui <- shinyplanr:::fobjective_options_ui(
    id = "mod1",
    options = list(obj_func = "min_shortfall"),
    suffix = "2"
  )
  html <- as.character(ui)

  expect_match(html, 'id="mod1-obj_func2"', fixed = TRUE)
  expect_match(html, 'id="mod1-budget2"', fixed = TRUE)
  expect_match(html, 'id="mod1-objectiveBudgetPanel2"', fixed = TRUE)
  expect_match(html, '<option value="min_shortfall" selected>', fixed = TRUE)
  # budget panel starts hidden (shown by the server for min_shortfall)
  expect_match(
    html,
    'id="mod1-objectiveBudgetPanel2" class="shinyjs-hide"',
    fixed = TRUE
  )
})

test_that("fobjective_options_ui() uses unsuffixed ids by default and falls back to min_set", {
  html <- as.character(
    shinyplanr:::fobjective_options_ui(id = "mod1", options = list())
  )

  expect_match(html, 'id="mod1-obj_func"', fixed = TRUE)
  expect_match(html, 'id="mod1-budget"', fixed = TRUE)
  expect_match(html, '<option value="min_set" selected>', fixed = TRUE)
})

# ---------------------------------------------------------------------------
# fmoo_sidebar_vars()
# ---------------------------------------------------------------------------

make_dict_moo_vars <- function() {
  rbind(
    make_dict_ui(),
    data.frame(
      nameCommon = c("Silent 1", "Bio 1"),
      nameVariable = c("silent_1", "bio_1"),
      category = c("Sea", "Bioreg"),
      categoryID = c("Sea", "Bioreg"),
      type = c("SilentFeature", "Bioregion"),
      targetInitial = c(25L, 25L),
      targetMin = c(0L, 0L),
      targetMax = c(50L, 50L),
      includeApp = c(TRUE, TRUE),
      includeJust = c(TRUE, TRUE),
      justification = c(".", "."),
      stringsAsFactors = FALSE
    )
  )
}

test_that("fmoo_sidebar_vars() builds consistently suffixed prefixes for problem i", {
  vars <- shinyplanr:::fmoo_sidebar_vars("mod1", make_dict_moo_vars(), 2)

  expect_true(all(startsWith(vars$slider_vars$id_in, "sli2_")))
  expect_true(all(startsWith(vars$slider_varsSilent$id_in, "silent_sli2_")))
  expect_true(all(startsWith(vars$slider_varsBioR$id_in, "bioregion_sli2_")))
  expect_equal(vars$lock_prefix, "lock2_")
  expect_equal(vars$lock_silent_id, "lock_silent2")
  expect_equal(vars$lock_bioregion_id, "lock_bioregion2")
  expect_true(all(vars$slider_vars$id == "mod1"))
})

test_that("fmoo_sidebar_vars() gives different problems disjoint input ids", {
  d <- make_dict_moo_vars()
  v1 <- shinyplanr:::fmoo_sidebar_vars("mod1", d, 1)
  v2 <- shinyplanr:::fmoo_sidebar_vars("mod1", d, 2)

  expect_length(
    intersect(
      c(
        v1$slider_vars$id_in,
        v1$slider_varsSilent$id_in,
        v1$slider_varsBioR$id_in
      ),
      c(
        v2$slider_vars$id_in,
        v2$slider_varsSilent$id_in,
        v2$slider_varsBioR$id_in
      )
    ),
    0L
  )
})

test_that("fmoo_sidebar_vars() prefixes agree with fget_targets_expanded()'s derivation", {
  d <- make_dict_moo_vars()
  vars <- shinyplanr:::fmoo_sidebar_vars("mod1", d, 3)

  # Set every slider of problem 3 to 40; fget_targets_expanded() must then see
  # targets for the regular, silent and bioregion features alike. A prefix
  # mismatch would silently read zeros for the silent/bioregion rows.
  ids <- c(
    vars$slider_vars$id_in,
    vars$slider_varsSilent$id_in,
    vars$slider_varsBioR$id_in
  )
  input <- stats::setNames(as.list(rep(40, length(ids))), ids)

  targets <- shinyplanr:::fget_targets_expanded(
    input,
    name_check = "sli3_",
    Dict = d
  )

  expect_true(all(
    c("feature_A", "feature_B", "silent_1", "bio_1") %in% targets$feature
  ))
  expect_true(all(
    targets$target[targets$feature %in% c("silent_1", "bio_1")] > 0
  ))
})

test_that("fmoo_sidebar_vars() returns empty silent/bioregion data when Dict has none", {
  vars <- shinyplanr:::fmoo_sidebar_vars("mod1", make_dict_ui(), 1)
  expect_equal(nrow(vars$slider_varsSilent), 0L)
  expect_equal(nrow(vars$slider_varsBioR), 0L)
})
