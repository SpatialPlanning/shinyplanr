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
  expect_equal(fclimate_slider_label(10, -1), "Lowest 10% of values")
  expect_equal(fclimate_slider_label(25, 1), "Highest 25% of values")
})
