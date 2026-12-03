# Extracted from test-mod_2scenario.R:327

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "shinyplanr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
cfg <- shinyplanr:::get_pkg_config()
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
strip_tab_ids <- function(html) {
  html <- gsub("tab-[0-9]+-[0-9]+", "tab-X", html)
  gsub('data-tabsetid="[0-9]+"', 'data-tabsetid="X"', html)
}
count_matches <- function(pattern, x) {
  lengths(regmatches(x, gregexpr(pattern, x, fixed = TRUE)))
}

# test -------------------------------------------------------------------------
html <- as.character(mod_2scenario_ui(id = "m", cfg = make_moo_cfg(2)))
pos_toggle <- regexpr('id="m-moo_mode"', html, fixed = TRUE)[[1]]
pos_single <- regexpr('id="m-sidebarSingle"', html, fixed = TRUE)[[1]]
pos_moo <- regexpr('id="m-sidebarMoo"', html, fixed = TRUE)[[1]]
expect_true(pos_toggle > 0 && pos_toggle < pos_single)
expect_true(pos_single < pos_moo)
expect_match(html, 'id="m-costid"', fixed = TRUE)
expect_match(html, 'id="m-resetSlider"', fixed = TRUE)
expect_match(
    html,
    '<div id="m-sidebarMoo" class="shinyjs-hidden"',
    fixed = TRUE
  )
