# Tests for fclimate_percentile_mask() and fclimate_slider_label().
# Each test builds its own tiny in-memory raster (values 1..10 in a 2 x 5 grid).

make_test_rast <- function(vals = 1:10) {
  r <- terra::rast(nrows = 2, ncols = 5, vals = vals)
  names(r) <- "layer"
  r
}

kept_values <- function(mask, r) {
  terra::values(r, mat = FALSE)[!is.na(terra::values(mask, mat = FALSE))]
}

test_that("fclimate_percentile_mask() keeps the LOWEST cells when direction = -1", {
  r <- make_test_rast()
  m <- fclimate_percentile_mask(r, pct = 30, direction = -1)
  expect_equal(sort(kept_values(m, r)), 1:3)
})

test_that("fclimate_percentile_mask() keeps the HIGHEST cells when direction = 1", {
  r <- make_test_rast()
  m <- fclimate_percentile_mask(r, pct = 30, direction = 1)
  expect_equal(sort(kept_values(m, r)), 8:10)
})

test_that("fclimate_percentile_mask() returns all NA when pct is 0", {
  r <- make_test_rast()
  m <- fclimate_percentile_mask(r, pct = 0, direction = -1)
  expect_true(all(is.na(terra::values(m, mat = FALSE))))
})

test_that("fclimate_percentile_mask() keeps every non-NA cell when pct is 100", {
  r <- make_test_rast(c(NA, 2:10))
  m <- fclimate_percentile_mask(r, pct = 100, direction = -1)
  m_vals <- terra::values(m, mat = FALSE)
  expect_true(is.na(m_vals[1])) # NA cell stays NA
  expect_true(all(m_vals[-1] == 1))
})

test_that("fclimate_percentile_mask() ignores NA cells when computing the threshold", {
  # 4 NA cells + values 1..6: the lowest 50% of the 6 real values is 1..3
  r <- make_test_rast(c(NA, NA, NA, NA, 1:6))
  m <- fclimate_percentile_mask(r, pct = 50, direction = -1)
  expect_equal(sort(kept_values(m, r)), 1:3)
})

test_that("fclimate_percentile_mask() keeps all cells of a constant raster", {
  r <- make_test_rast(rep(5, 10))
  m <- fclimate_percentile_mask(r, pct = 10, direction = -1)
  expect_true(all(terra::values(m, mat = FALSE) == 1))
})

test_that("fclimate_slider_label() adapts to direction", {
  expect_equal(
    fclimate_slider_label(10, -1),
    "Lowest 10% of climate refugia areas"
  )
  expect_equal(
    fclimate_slider_label(25, 1),
    "Highest 25% of climate refugia areas"
  )
})

# --- area-restricted percentile ---------------------------------------------

# 10 x 10 raster over 0..10 lon / 0..10 lat; cell value = column index (1..10).
make_area_rast <- function() {
  r <- terra::rast(
    nrows = 10,
    ncols = 10,
    xmin = 0,
    xmax = 10,
    ymin = 0,
    ymax = 10,
    crs = "EPSG:4326"
  )
  terra::values(r) <- rep(1:10, times = 10)
  names(r) <- "layer"
  r
}

make_box <- function(xmin, ymin, xmax, ymax) {
  sf::st_as_sfc(sf::st_bbox(
    c(xmin = xmin, ymin = ymin, xmax = xmax, ymax = ymax),
    crs = sf::st_crs(4326)
  ))
}

test_that("fclimate_percentile_mask() with area uses only in-area cells for the threshold", {
  r <- make_area_rast()
  # Right half of the raster: columns 6..10 -> values 6..10.
  area <- make_box(5, 0, 10, 10)
  m <- fclimate_percentile_mask(r, pct = 20, direction = -1, area = area)
  vals <- terra::values(r, mat = FALSE)
  kept <- vals[!is.na(terra::values(m, mat = FALSE))]
  # Lowest 20% of the in-area values (6..10) is column 6 only; whole-raster
  # lowest 20% would instead be columns 1-2 (outside the area, so absent).
  expect_true(all(kept == 6))
  expect_equal(length(kept), 10)
})

test_that("fclimate_percentile_mask() with area leaves cells outside the area NA", {
  r <- make_area_rast()
  area <- make_box(0, 0, 5, 10)
  m <- fclimate_percentile_mask(r, pct = 100, direction = -1, area = area)
  vals <- terra::values(r, mat = FALSE)
  kept <- vals[!is.na(terra::values(m, mat = FALSE))]
  expect_true(all(kept <= 5))
})

test_that("fclimate_percentile_mask() with area = NULL is unchanged", {
  r <- make_area_rast()
  expect_equal(
    terra::values(fclimate_percentile_mask(r, 30, -1, area = NULL)),
    terra::values(fclimate_percentile_mask(r, 30, -1))
  )
})

test_that("fclimate_percentile_mask() returns all NA when the area misses the raster", {
  r <- make_area_rast()
  m <- fclimate_percentile_mask(r, 50, -1, area = make_box(50, 50, 60, 60))
  expect_true(all(is.na(terra::values(m, mat = FALSE))))
})

# --- fclimate_bounds_to_sf() -------------------------------------------------

test_that("fclimate_bounds_to_sf() builds a box from leaflet bounds", {
  b <- fclimate_bounds_to_sf(list(
    north = -10,
    south = -20,
    east = 160,
    west = 150
  ))
  expect_s3_class(b, "sfc")
  expect_equal(
    as.numeric(sf::st_bbox(b)),
    c(150, -20, 160, -10)
  )
})

test_that("fclimate_bounds_to_sf() returns NULL for missing or invalid bounds", {
  expect_null(fclimate_bounds_to_sf(NULL))
  expect_null(fclimate_bounds_to_sf(list(north = 1, south = 0)))
  expect_null(fclimate_bounds_to_sf(list(
    north = 0,
    south = 1,
    east = 2,
    west = 1
  )))
  expect_null(fclimate_bounds_to_sf(list(
    north = "a",
    south = 0,
    east = 2,
    west = 1
  )))
})

# --- fclimate_draw_to_sf() ---------------------------------------------------

test_that("fclimate_draw_to_sf() converts a drawn polygon", {
  feature <- list(
    type = "Feature",
    geometry = list(
      type = "Polygon",
      coordinates = list(list(
        list(150, -20),
        list(160, -20),
        list(160, -10),
        list(150, -10),
        list(150, -20)
      ))
    )
  )
  p <- fclimate_draw_to_sf(feature)
  expect_s3_class(p, "sfc")
  expect_equal(as.numeric(sf::st_bbox(p)), c(150, -20, 160, -10))
})

test_that("fclimate_draw_to_sf() returns NULL for non-polygons and bad input", {
  expect_null(fclimate_draw_to_sf(NULL))
  expect_null(fclimate_draw_to_sf(list(
    geometry = list(type = "Point", coordinates = list(1, 2))
  )))
  expect_null(fclimate_draw_to_sf(list(
    geometry = list(type = "Polygon", coordinates = list())
  )))
})

# --- fclimate_wrap_lon() -----------------------------------------------------

test_that("fclimate_wrap_lon() shifts world copies back into range", {
  far_east <- make_box(510, -20, 520, -10)
  expect_equal(
    as.numeric(sf::st_bbox(fclimate_wrap_lon(far_east, TRUE))[c(
      "xmin",
      "xmax"
    )]),
    c(150, 160)
  )
  far_west <- make_box(-190, -20, -180, -10)
  expect_equal(
    as.numeric(sf::st_bbox(fclimate_wrap_lon(far_west, TRUE))[c(
      "xmin",
      "xmax"
    )]),
    c(170, 180)
  )
  # Already in range: untouched.
  ok <- make_box(150, -20, 160, -10)
  expect_equal(
    as.numeric(sf::st_bbox(fclimate_wrap_lon(ok, TRUE))[c("xmin", "xmax")]),
    c(150, 160)
  )
})

# --- fclimate_resolve_area() -------------------------------------------------

test_that("fclimate_resolve_area() prefers the drawn shape and clips to the region", {
  region <- make_box(0, 0, 10, 10)
  drawn <- make_box(5, 5, 15, 15)
  bounds <- make_box(0, 0, 2, 2)
  a <- fclimate_resolve_area(drawn, bounds, region, antimeridian = FALSE)
  expect_equal(as.numeric(sf::st_bbox(a)), c(5, 5, 10, 10))
})

test_that("fclimate_resolve_area() falls back to the map bounds", {
  region <- make_box(0, 0, 10, 10)
  bounds <- make_box(-5, 2, 4, 20)
  a <- fclimate_resolve_area(NULL, bounds, region, antimeridian = FALSE)
  expect_equal(as.numeric(sf::st_bbox(a)), c(0, 2, 4, 10))
})

test_that("fclimate_resolve_area() returns NULL with no overlap or no input", {
  region <- make_box(0, 0, 10, 10)
  expect_null(fclimate_resolve_area(make_box(20, 20, 30, 30), NULL, region))
  expect_null(fclimate_resolve_area(NULL, NULL, region))
})

test_that("fclimate_resolve_area() works across the dateline in 0-360 space", {
  region <- make_box(165, -25, 195, -5)
  bounds <- make_box(170, -20, 190, -10)
  a <- fclimate_resolve_area(NULL, bounds, region, antimeridian = TRUE)
  expect_equal(as.numeric(sf::st_bbox(a)), c(170, -20, 190, -10))
})

# --- fclimate_area_to_raster_crs() -------------------------------------------

test_that("fclimate_area_to_raster_crs() is a no-op when antimeridian is FALSE", {
  a <- make_box(150, -20, 160, -10)
  expect_identical(fclimate_area_to_raster_crs(a, FALSE), a)
})

test_that("fclimate_area_to_raster_crs() splits a dateline-crossing area into -180..180", {
  a <- make_box(170, -20, 190, -10)
  out <- fclimate_area_to_raster_crs(a, TRUE)
  bb <- as.numeric(sf::st_bbox(out))
  expect_equal(bb, c(-180, -20, 180, -10))
  # Two pieces: 170..180 and -180..-170.
  parts <- sf::st_cast(out, "POLYGON")
  expect_length(parts, 2)
  xr <- lapply(seq_along(parts), function(i) {
    as.numeric(sf::st_bbox(parts[i])[c("xmin", "xmax")])
  })
  xr <- xr[order(vapply(xr, `[`, numeric(1), 1))]
  expect_equal(xr[[1]], c(-180, -170))
  expect_equal(xr[[2]], c(170, 180))
})

test_that("fclimate_area_to_raster_crs() keeps a one-sided 0-360 area intact", {
  a <- make_box(150, -20, 160, -10)
  expect_equal(
    as.numeric(sf::st_bbox(fclimate_area_to_raster_crs(a, TRUE))),
    c(150, -20, 160, -10)
  )
  # East of the dateline, 0-360 space -> negative longitudes.
  b <- make_box(185, -20, 195, -10)
  expect_equal(
    as.numeric(sf::st_bbox(fclimate_area_to_raster_crs(b, TRUE))),
    c(-175, -20, -165, -10)
  )
})

test_that("fclimate_area_to_raster_crs() restores the s2 setting", {
  before <- sf::sf_use_s2()
  fclimate_area_to_raster_crs(make_box(170, -20, 190, -10), TRUE)
  expect_identical(sf::sf_use_s2(), before)
})

# Area in plain degrees^2 from the ring coordinates (shoelace formula).
# sf::st_area() on lon/lat data is geodesic, which is not what these tests need.
planar_area <- function(x) {
  ring_area <- function(m) {
    n <- nrow(m)
    abs(sum(m[-n, 1] * m[-1, 2] - m[-1, 1] * m[-n, 2])) / 2
  }
  sum(vapply(
    sf::st_geometry(x),
    function(g) {
      polys <- if (inherits(g, "MULTIPOLYGON")) g else list(g)
      sum(vapply(
        polys,
        function(p) ring_area(p[[1]]) - sum(vapply(p[-1], ring_area, 0)),
        0
      ))
    },
    0
  ))
}

test_that("fclimate_drop_holes() removes interior rings from a polygon", {
  outer <- cbind(c(0, 10, 10, 0, 0), c(0, 0, 10, 10, 0))
  hole <- cbind(c(4, 6, 6, 4, 4), c(4, 4, 6, 6, 4))
  x <- sf::st_sfc(sf::st_polygon(list(outer, hole)), crs = 4326)

  out <- fclimate_drop_holes(x)

  expect_s3_class(out, "sfc")
  expect_equal(sf::st_crs(out), sf::st_crs(4326))
  expect_length(out[[1]], 1) # exterior ring only
  expect_equal(planar_area(out), 100)
})

test_that("fclimate_drop_holes() handles multipolygons and sf input", {
  outer <- cbind(c(0, 10, 10, 0, 0), c(0, 0, 10, 10, 0))
  hole <- cbind(c(4, 6, 6, 4, 4), c(4, 4, 6, 6, 4))
  other <- cbind(c(20, 30, 30, 20, 20), c(0, 0, 10, 10, 0))
  x <- sf::st_sf(
    id = 1,
    geometry = sf::st_sfc(
      sf::st_multipolygon(list(list(outer, hole), list(other))),
      crs = 4326
    )
  )

  out <- fclimate_drop_holes(x)

  expect_s3_class(out, "sf")
  expect_equal(out$id, 1) # attributes kept
  expect_true(all(lengths(out$geometry[[1]]) == 1))
  expect_equal(planar_area(out), 200)
})

test_that("fclimate_drop_holes() leaves hole-free geometry unchanged", {
  box <- sf::st_sfc(
    sf::st_polygon(list(cbind(c(0, 1, 1, 0, 0), c(0, 0, 1, 1, 0)))),
    crs = 4326
  )
  expect_equal(fclimate_drop_holes(box), box)
})

test_that("fclimate_resolve_area() has no holes when the region has them", {
  outer <- cbind(c(0, 10, 10, 0, 0), c(0, 0, 10, 10, 0))
  hole <- cbind(c(4, 6, 6, 4, 4), c(4, 4, 6, 6, 4))
  region <- sf::st_sfc(sf::st_polygon(list(outer, hole)), crs = 4326) %>%
    fclimate_drop_holes()
  area <- fclimate_resolve_area(
    drawn_sf = NULL,
    bounds_sf = make_box(2, 2, 8, 8),
    regional_poly = region
  )
  expect_length(area[[1]], 1)
  expect_equal(planar_area(area), 36)
})

test_that("fclimate_name_newline() converts a literal backslash-n", {
  expect_equal(fclimate_name_newline("a\\nb"), "a\nb")
  expect_equal(fclimate_name_newline("a\\nb", " "), "a b")
  expect_equal(fclimate_name_newline("no break"), "no break")
})

test_that("fclimate_name_html() puts a <br> where the name breaks", {
  html <- as.character(fclimate_name_html("Trend\\n(SSP-585)"))
  expect_match(html, "Trend\n<br/>\n(SSP-585)", fixed = TRUE)
  expect_equal(as.character(fclimate_name_html("Plain")), "Plain")
})
