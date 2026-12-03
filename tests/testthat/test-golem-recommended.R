# tests/testthat/test-golem-recommended.R
#
# Golem-recommended app-level tests, with meaningful assertions added.

# ---------------------------------------------------------------------------
# app_ui()
# ---------------------------------------------------------------------------

test_that("app_ui() returns a valid shiny tag list", {
  ui <- app_ui()
  golem::expect_shinytaglist(ui)
})

test_that("app_ui() formals contain 'request'", {
  fmls <- formals(app_ui)
  expect_true("request" %in% names(fmls))
})

test_that("app_ui() always includes the Scenario tab", {
  ui <- app_ui()
  html <- as.character(ui)
  expect_match(html, "Scenario", fixed = TRUE)
})

# Helper: temporarily override shinyplanr_config$options and restore on exit.
# No unlockBinding() needed — shinyplanr_config is an unlocked environment.
.cfg_set_options <- function(overrides) {
  cfg_env <- shinyplanr:::shinyplanr_config
  original <- cfg_env$options
  cfg_env$options <- modifyList(original, overrides)
  withr::defer(cfg_env$options <- original, envir = parent.frame())
}

test_that("app_ui() includes Welcome tab when options$mod_1welcome is TRUE", {
  .cfg_set_options(list(mod_1welcome = TRUE))
  ui <- app_ui()
  html <- as.character(ui)
  expect_match(html, "Welcome", fixed = TRUE)
})

test_that("app_ui() omits Welcome tab when options$mod_1welcome is FALSE", {
  .cfg_set_options(list(mod_1welcome = FALSE))
  ui <- app_ui()
  html <- as.character(ui)
  # Welcome tab panel should not be present when disabled
  expect_false(
    grepl("<a.*>Welcome</a>", html, perl = TRUE) &&
      grepl("mod_1welcome_ui", html, fixed = TRUE)
  )
})

test_that("app_ui() includes Comparison tab when options$mod_3compare is TRUE", {
  .cfg_set_options(list(mod_3compare = TRUE))
  ui <- app_ui()
  html <- as.character(ui)
  expect_match(html, "Comparison", fixed = TRUE)
})

test_that("app_ui() omits the Climate Information tab when options$mod_7climate is FALSE", {
  .cfg_set_options(list(mod_7climate = FALSE))
  html <- as.character(app_ui())
  expect_false(grepl("Climate Information", html, fixed = TRUE))
})

test_that("app_ui() places Climate Information immediately before Layer Information", {
  cfg_env <- shinyplanr:::shinyplanr_config
  original_cr <- cfg_env$climate_regional
  withr::defer(cfg_env$climate_regional <- original_cr)

  # Minimal valid regional config: one Climate layer in Dict + tiny raster.
  r <- terra::rast(nrows = 2, ncols = 2, vals = 1:4, crs = "EPSG:4326")
  names(r) <- "sst"
  cfg_env$climate_regional <- list(
    raster = terra::wrap(r),
    polygon = sf::st_sf(
      geometry = sf::st_as_sfc(sf::st_bbox(r))
    )
  )
  .cfg_set_options(list(mod_7climate = TRUE, mod_4features = TRUE))

  html <- as.character(app_ui())
  pos_climate <- regexpr("Climate Information", html, fixed = TRUE)[1]
  pos_layer <- regexpr("Layer Information", html, fixed = TRUE)[1]
  expect_gt(pos_climate, 0)
  expect_gt(pos_layer, 0)
  expect_lt(pos_climate, pos_layer)
})

test_that("get_pkg_config() returns climate_regional only when present", {
  cfg_env <- shinyplanr:::shinyplanr_config
  original_cr <- cfg_env$climate_regional
  withr::defer({
    if (is.null(original_cr)) {
      if (exists("climate_regional", envir = cfg_env, inherits = FALSE)) {
        rm("climate_regional", envir = cfg_env)
      }
    } else {
      cfg_env$climate_regional <- original_cr
    }
  })

  if (exists("climate_regional", envir = cfg_env, inherits = FALSE)) {
    rm("climate_regional", envir = cfg_env)
  }
  expect_false("climate_regional" %in% names(shinyplanr:::get_pkg_config()))

  cfg_env$climate_regional <- list(raster = NULL, polygon = NULL)
  expect_true("climate_regional" %in% names(shinyplanr:::get_pkg_config()))
})

test_that("mod_7climate_server() errors clearly when climate_regional is missing", {
  cfg <- shinyplanr:::get_pkg_config()
  cfg$climate_regional <- NULL
  expect_error(
    shiny::testServer(
      mod_7climate_server,
      args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
      NULL
    ),
    "climate_regional"
  )
})

test_that("app_ui() includes Help tab when options$mod_6help is TRUE", {
  .cfg_set_options(list(mod_6help = TRUE))
  ui <- app_ui()
  html <- as.character(ui)
  expect_match(html, "Help", fixed = TRUE)
})

# ---------------------------------------------------------------------------
# app_server()
# ---------------------------------------------------------------------------

test_that("app_server() is a function (closure)", {
  expect_type(app_server, "closure")
})

test_that("app_server() formals contain 'input', 'output', 'session'", {
  fmls <- formals(app_server)
  for (i in c("input", "output", "session")) {
    expect_true(i %in% names(fmls))
  }
})

# ---------------------------------------------------------------------------
# golem infrastructure
# ---------------------------------------------------------------------------

test_that("app_sys() returns a non-empty path for golem-config.yml", {
  expect_true(app_sys("golem-config.yml") != "")
})

test_that("golem-config.yml is valid and has expected keys", {
  config_file <- app_sys("golem-config.yml")
  skip_if(config_file == "")

  expect_true(
    get_golem_config("app_prod", config = "production", file = config_file)
  )
  expect_false(
    get_golem_config("app_prod", config = "dev", file = config_file)
  )
})

# ---------------------------------------------------------------------------
# App launch (integration)
# ---------------------------------------------------------------------------

test_that("app launches and stays running for 5 seconds", {
  golem::expect_running(sleep = 5)
})
