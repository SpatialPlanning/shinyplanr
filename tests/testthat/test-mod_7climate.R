# tests/testthat/test-mod_7climate.R
#
# Tests for mod_7climate_ui() and mod_7climate_server().
#
# NOTE: render_layer() defers all leafletProxy/output updates via
# shinyjs::delay(0), which needs a real browser round-trip and therefore never
# fires inside shiny::testServer() (same limitation as mod_4afeatures; see the
# note in test-mod_4afeatures.R). These tests exercise the UI structure and the
# reactive wiring (no error on init / input changes), not the delayed output.

# Build a cfg with Climate Dict rows and a tiny synthetic regional raster.
make_climate_cfg <- function(direction = -1) {
  cfg <- shinyplanr:::get_pkg_config()

  cfg$Dict <- data.frame(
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
    units = c("degC", ""),
    justification = c("SST justification.", "Salinity justification."),
    stringsAsFactors = FALSE
  )

  r <- terra::rast(
    nrows = 4,
    ncols = 4,
    xmin = 150,
    xmax = 160,
    ymin = -20,
    ymax = -10,
    crs = "EPSG:4326",
    nlyrs = 2
  )
  terra::values(r) <- cbind(1:16, 16:1)
  names(r) <- c("sst", "sal")

  poly <- sf::st_sf(
    geometry = sf::st_as_sfc(sf::st_bbox(
      c(xmin = 150, ymin = -20, xmax = 160, ymax = -10),
      crs = sf::st_crs(4326)
    ))
  )

  cfg$climate_regional <- list(raster = terra::wrap(r), polygon = poly)
  cfg$options$direction <- direction
  cfg$options$antimeridian <- FALSE
  cfg$options$show_coast_overlay <- FALSE
  # bndry in the stub is ESRI:54009; fprep_wgs84() transforms it for leaflet.
  cfg
}

test_that("mod_7climate_ui() returns a shiny.tag.list", {
  ui <- mod_7climate_ui(id = "test", cfg = make_climate_cfg())
  expect_s3_class(ui, "shiny.tag.list")
})

test_that("mod_7climate_ui() formals contain 'id' and 'cfg'", {
  fmls <- formals(mod_7climate_ui)
  expect_true("id" %in% names(fmls))
  expect_true("cfg" %in% names(fmls))
})

test_that("mod_7climate_ui() contains the map, layer selector and percentile slider", {
  html <- as.character(mod_7climate_ui(id = "test", cfg = make_climate_cfg()))
  expect_match(html, "leaflet_map", fixed = TRUE)
  expect_match(html, "selectedLayer", fixed = TRUE)
  expect_match(html, "percentile", fixed = TRUE)
})

test_that("mod_7climate_ui() has the Recalculate and Reset buttons", {
  html <- as.character(mod_7climate_ui(id = "test", cfg = make_climate_cfg()))
  expect_match(html, "test-recalc", fixed = TRUE)
  expect_match(html, "test-reset_area", fixed = TRUE)
})

test_that("mod_7climate_ui() dropdown lists only Climate Dict rows", {
  cfg <- make_climate_cfg()
  # Add a non-Climate row that must NOT appear in the dropdown.
  cfg$Dict <- rbind(
    cfg$Dict,
    data.frame(
      nameCommon = "A feature",
      nameVariable = "feat_x",
      category = "Habitat",
      categoryID = "Hab",
      type = "Feature",
      targetInitial = 30,
      targetMin = 0,
      targetMax = 85,
      includeApp = TRUE,
      includeJust = TRUE,
      units = "",
      justification = "x",
      stringsAsFactors = FALSE
    )
  )
  html <- as.character(mod_7climate_ui(id = "test", cfg = cfg))
  expect_match(html, "SST trend", fixed = TRUE)
  expect_match(html, "Salinity trend", fixed = TRUE)
  expect_false(grepl("A feature", html, fixed = TRUE))
})

test_that("mod_7climate_ui() slider label reflects direction", {
  html_low <- as.character(mod_7climate_ui(
    id = "test",
    cfg = make_climate_cfg(direction = -1)
  ))
  html_high <- as.character(mod_7climate_ui(
    id = "test",
    cfg = make_climate_cfg(direction = 1)
  ))
  expect_match(html_low, "Lowest", fixed = TRUE)
  expect_match(html_high, "Highest", fixed = TRUE)
})

test_that("regional polygon is shifted to 0-360 when antimeridian is TRUE (and only then)", {
  # A polygon split at the dateline, as stored in the config (-180..180).
  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(
        c(170, 180, 180, 170, 170),
        c(-20, -20, -10, -10, -20)
      ))),
      sf::st_polygon(list(cbind(
        c(-180, -170, -170, -180, -180),
        c(-20, -20, -10, -10, -20)
      ))),
      crs = 4326
    )
  )

  # FALSE: left untouched (still spans the world in lon).
  bb_off <- sf::st_bbox(fprep_wgs84(poly, antimeridian = FALSE))
  expect_equal(as.numeric(bb_off[c("xmin", "xmax")]), c(-180, 180))

  # TRUE: one contiguous region either side of 180, in 0-360.
  bb_on <- sf::st_bbox(fprep_wgs84(poly, antimeridian = TRUE))
  expect_equal(as.numeric(bb_on[c("xmin", "xmax")]), c(170, 190))

  # The input is not mutated.
  expect_equal(as.numeric(sf::st_bbox(poly)[c("xmin", "xmax")]), c(-180, 180))
})

test_that("mod_7climate_server() frames the map on the shifted polygon when antimeridian is TRUE", {
  cfg <- make_climate_cfg()
  cfg$options$antimeridian <- TRUE
  # Replace the regional polygon with one split at the dateline.
  cfg$climate_regional$polygon <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(
        c(170, 180, 180, 170, 170),
        c(-20, -20, -10, -10, -20)
      ))),
      sf::st_polygon(list(cbind(
        c(-180, -170, -170, -180, -180),
        c(-20, -20, -10, -10, -20)
      ))),
      crs = 4326
    )
  )
  # A world-wide fit would span -180..180; the shifted region spans 170..190.
  expect_no_error(
    shiny::testServer(
      mod_7climate_server,
      args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
      {
        expect_equal(as.numeric(bbox[c("xmin", "xmax")]), c(170, 190))
      }
    )
  )
})

test_that("mod_7climate_server() accepts a bare sfc regional polygon (e.g. from sf::st_union())", {
  cfg <- make_climate_cfg()
  cfg$options$antimeridian <- TRUE
  cfg$climate_regional$polygon <- sf::st_geometry(cfg$climate_regional$polygon)
  expect_s3_class(cfg$climate_regional$polygon, "sfc")
  expect_no_error(
    shiny::testServer(
      mod_7climate_server,
      args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
      {
        session$setInputs(selectedLayer = "sst", percentile = 10)
        expect_true(all(is.finite(as.numeric(bbox))))
      }
    )
  )
})

test_that("mod_7climate_server() stores a drawn shape and applies it only on Recalculate", {
  cfg <- make_climate_cfg()
  feature <- list(
    type = "Feature",
    geometry = list(
      type = "Polygon",
      coordinates = list(list(
        list(152, -18),
        list(156, -18),
        list(156, -14),
        list(152, -14),
        list(152, -18)
      ))
    )
  )
  shiny::testServer(
    mod_7climate_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
    {
      session$setInputs(selectedLayer = "sst", percentile = 10)

      # Drawing stores the shape but does not change the applied area.
      session$setInputs(leaflet_map_draw_new_feature = feature)
      expect_false(is.null(local_rv$drawn_sf))
      expect_null(local_rv$area_sf)

      # Recalculate applies it, clipped to the regional polygon.
      session$setInputs(recalc = 1)
      expect_false(is.null(local_rv$area_sf))
      expect_equal(
        as.numeric(sf::st_bbox(local_rv$area_sf)),
        c(152, -18, 156, -14)
      )

      # Reset clears both.
      session$setInputs(reset_area = 1)
      expect_null(local_rv$drawn_sf)
      expect_null(local_rv$area_sf)
    }
  )
})

test_that("mod_7climate_server() Recalculate uses the map bounds when nothing is drawn", {
  cfg <- make_climate_cfg()
  shiny::testServer(
    mod_7climate_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
    {
      session$setInputs(selectedLayer = "sst", percentile = 10)
      session$setInputs(
        leaflet_map_bounds = list(
          north = -12,
          south = -18,
          east = 158,
          west = 152
        )
      )
      session$setInputs(recalc = 1)
      expect_equal(
        as.numeric(sf::st_bbox(local_rv$area_sf)),
        c(152, -18, 158, -12)
      )
    }
  )
})

test_that("mod_7climate_server() Recalculate keeps the previous area when there is no overlap", {
  cfg <- make_climate_cfg()
  shiny::testServer(
    mod_7climate_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
    {
      session$setInputs(selectedLayer = "sst", percentile = 10)
      # No bounds yet and nothing drawn -> nothing to apply.
      session$setInputs(recalc = 1)
      expect_null(local_rv$area_sf)

      # Bounds entirely outside the region.
      session$setInputs(
        leaflet_map_bounds = list(
          north = 50,
          south = 40,
          east = 10,
          west = 0
        )
      )
      session$setInputs(recalc = 2)
      expect_null(local_rv$area_sf)
    }
  )
})

test_that("mod_7climate_server() deleting the drawn shape clears it", {
  cfg <- make_climate_cfg()
  feature <- list(
    geometry = list(
      type = "Polygon",
      coordinates = list(list(
        list(152, -18),
        list(156, -18),
        list(156, -14),
        list(152, -14),
        list(152, -18)
      ))
    )
  )
  shiny::testServer(
    mod_7climate_server,
    args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
    {
      session$setInputs(leaflet_map_draw_new_feature = feature)
      expect_false(is.null(local_rv$drawn_sf))
      session$setInputs(leaflet_map_draw_deleted_features = list(1))
      expect_null(local_rv$drawn_sf)
    }
  )
})

test_that("mod_7climate_server() initialises and handles input changes without error", {
  cfg <- make_climate_cfg()
  expect_no_error(
    shiny::testServer(
      mod_7climate_server,
      args = list(cfg = cfg, tab_visible = shiny::reactive(FALSE)),
      {
        session$setInputs(selectedLayer = "sst", percentile = 10)
        session$setInputs(percentile = 40)
        session$setInputs(selectedLayer = "sal")
      }
    )
  )
})
