# tests/testthat/test-utils_leaflet.R
#
# Tests for fprep_wgs84() — prepares sf objects for Leaflet rendering,
# optionally shifting longitudes to 0-360 for antimeridian-crossing regions.
#
# Also tests fadd_coast_overlay() — shared helper for drawing the coastline
# overlay on top of a WebGL planning-unit layer in a leafletProxy chain.

test_that("fprep_wgs84() transforms to EPSG:4326", {
  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      crs = "ESRI:54009"
    )
  )

  out <- shinyplanr:::fprep_wgs84(poly, antimeridian = FALSE)

  expect_s3_class(out, "sf")
  expect_true(sf::st_crs(out) == sf::st_crs("EPSG:4326"))
})

test_that("fprep_wgs84() leaves longitudes untouched when antimeridian = FALSE", {
  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(
        c(170, 175, 175, 170, 170),
        c(-10, -10, -5, -5, -10)
      ))),
      crs = "EPSG:4326"
    )
  )

  out <- shinyplanr:::fprep_wgs84(poly, antimeridian = FALSE)
  bbox <- sf::st_bbox(out)

  expect_equal(unname(bbox["xmin"]), 170)
  expect_equal(unname(bbox["xmax"]), 175)
})

test_that("fprep_wgs84() shifts a dateline-crossing polygon to 0-360 when antimeridian = TRUE", {
  # A polygon crossing the antimeridian (e.g. 179 to 181 equivalent -- here
  # built directly in EPSG:4326 as -179 to 179, which spans the full width
  # when drawn naively).
  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(
        c(179, -179, -179, 179, 179),
        c(-5, -5, 5, 5, -5)
      ))),
      crs = "EPSG:4326"
    )
  )

  out <- shinyplanr:::fprep_wgs84(poly, antimeridian = TRUE)
  bbox <- sf::st_bbox(out)

  # After shifting to 0-360, the polygon should be a compact sliver near
  # the dateline (longitude 179) rather than spanning nearly the full globe.
  expect_true(unname(bbox["xmin"]) >= 0)
  expect_true(unname(bbox["xmax"]) <= 360)
  expect_lt(unname(bbox["xmax"]) - unname(bbox["xmin"]), 10)
})

test_that("fprep_wgs84() defaults antimeridian to FALSE when not supplied", {
  poly <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      crs = "EPSG:4326"
    )
  )

  out <- shinyplanr:::fprep_wgs84(poly)
  bbox <- sf::st_bbox(out)

  expect_equal(unname(bbox["xmin"]), 0)
  expect_equal(unname(bbox["xmax"]), 1)
})

test_that("fadd_coast_overlay() returns proxy unchanged when coast_overlay_wgs84 is NULL", {
  proxy <- leaflet::leaflet()
  out <- shinyplanr:::fadd_coast_overlay(proxy, NULL, options = list())
  expect_identical(out, proxy)
})

test_that("fadd_coast_overlay() adds a coast_overlay group when coast_overlay_wgs84 is supplied", {
  coast <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      crs = "EPSG:4326"
    )
  )
  proxy <- leaflet::leaflet()
  out <- shinyplanr:::fadd_coast_overlay(
    proxy,
    coast,
    options = list(coast_overlay_colour = "red", coast_overlay_fill = "blue")
  )
  expect_s3_class(out, "leaflet")
  call <- out$x$calls[[length(out$x$calls)]]
  expect_equal(call$method, "addPolygons")
})

test_that("fadd_coast_overlay() clears any existing coast_overlay group before adding", {
  coast <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      crs = "EPSG:4326"
    )
  )
  out <- shinyplanr:::fadd_coast_overlay(
    leaflet::leaflet(),
    coast,
    options = list()
  )
  methods <- vapply(out$x$calls, function(x) x$method, character(1))
  expect_equal(tail(methods, 2), c("clearGroup", "addPolygons"))
  clear_call <- out$x$calls[[length(out$x$calls) - 1]]
  expect_equal(clear_call$args[[1]], "coast_overlay")
})

test_that("fadd_coast_overlay() falls back to default colours when options are missing", {
  coast <- sf::st_sf(
    geometry = sf::st_sfc(
      sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
      crs = "EPSG:4326"
    )
  )
  proxy <- leaflet::leaflet()
  expect_no_error(
    shinyplanr:::fadd_coast_overlay(proxy, coast, options = list())
  )
})

test_that("fadd_colourbar_side_title() adds one control with the title", {
  pal <- leaflet::colorNumeric("RdBu", domain = c(-2, 2), reverse = TRUE)
  m <- fadd_colourbar_side_title(
    leaflet::leaflet(),
    pal = pal,
    domain = c(-2, 2),
    title = "SST trend"
  )
  calls <- vapply(m$x$calls, function(x) x$method, character(1))
  expect_equal(sum(calls == "addControl"), 1)
  html <- m$x$calls[[which(calls == "addControl")]]$args[[1]]
  expect_match(html, "SST trend", fixed = TRUE)
  expect_match(html, "writing-mode: vertical-rl", fixed = TRUE)
})

test_that("symmetric diverging palette is white at zero", {
  pal <- leaflet::colorNumeric("RdBu", domain = c(-3, 3), reverse = TRUE)
  expect_equal(toupper(pal(0)), "#F7F7F7")
  # reverse = TRUE: negative is blue, positive is red.
  expect_gt(
    grDevices::col2rgb(pal(-3))["blue", ],
    grDevices::col2rgb(pal(-3))["red", ]
  )
  expect_gt(
    grDevices::col2rgb(pal(3))["red", ],
    grDevices::col2rgb(pal(3))["blue", ]
  )
})

test_that("fadd_colourbar_side_title() honours newlines and caps the title height", {
  pal <- leaflet::colorNumeric("RdBu", domain = c(-1, 1), reverse = TRUE)
  get_html <- function(title, ...) {
    m <- fadd_colourbar_side_title(
      leaflet::leaflet(),
      pal = pal,
      domain = c(-1, 1),
      title = title,
      ...
    )
    as.character(m$x$calls[[1]]$args[[1]])
  }

  html <- get_html("Trend under High Emissions\n(SSP-585; 1995-2020)")
  expect_match(html, "white-space: pre-line", fixed = TRUE)
  expect_match(html, "max-height: 200px", fixed = TRUE)
  expect_match(
    html,
    "Trend under High Emissions\n(SSP-585; 1995-2020)",
    fixed = TRUE
  )

  # A literal backslash-n (as typed in a CSV cell) becomes a real newline.
  html_csv <- get_html("Line one\\nLine two")
  expect_match(html_csv, "Line one\nLine two", fixed = TRUE)

  # Height follows the longest line, not the whole title.
  long_line <- paste(rep("x", 60), collapse = "")
  html_long <- get_html(paste0(long_line, "\nshort"))
  expect_match(html_long, "max-height: 450px", fixed = TRUE)

  # An explicit bar_height is used for the cap as well.
  expect_match(
    get_html("A title", bar_height = "300px"),
    "max-height: 300px",
    fixed = TRUE
  )
})
