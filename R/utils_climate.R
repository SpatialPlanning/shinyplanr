#' Keep only the best x\% of cells in a climate raster layer
#'
#' Used by the Climate Information tab (\code{mod_7climate}) to build the solid
#' colour "refugia" overlay. The percentile threshold is computed over ALL
#' non-NA cells of the supplied raster (the whole regional raster), not just the
#' planning area.
#'
#' Ties at the threshold are all kept, so slightly more than \code{pct}\% of
#' cells can be returned (e.g. for a raster with many identical values).
#'
#' @param r A single-layer \code{terra::SpatRaster}.
#' @param pct Numeric, 0-100. Percentage of non-NA cells to keep.
#' @param direction Numeric. \code{1} = high values are refugia (keep the
#'   highest \code{pct}\%); \code{-1} = low values are refugia (keep the lowest
#'   \code{pct}\%). Normally \code{options$direction}.
#'
#' @return A single-layer \code{terra::SpatRaster}: kept cells are \code{1},
#'   all other cells are \code{NA}. When \code{pct <= 0}, every cell is
#'   \code{NA}.
#'
#' @noRd
fclimate_percentile_mask <- function(r, pct, direction) {
  if (pct <= 0) {
    return(terra::ifel(is.na(r), NA, NA))
  }

  # stats::quantile() on the in-memory values is used rather than
  # terra::global(..., "quantile") to avoid terra-version-specific syntax.
  # shortcut: assumes the raster fits in memory (it is already unwrapped in
  # memory by the app); revisit if regional rasters ever become huge.
  vals <- terra::values(r, mat = FALSE)
  p <- if (direction >= 0) 1 - pct / 100 else pct / 100
  thr <- stats::quantile(vals, probs = p, na.rm = TRUE, names = FALSE)

  keep <- if (direction >= 0) r >= thr else r <= thr
  terra::ifel(keep, 1, NA)
}


#' Label for the Climate Information percentile slider
#'
#' The label adapts to \code{options$direction} so users see whether the
#' highlighted cells are the lowest or the highest values.
#'
#' @inheritParams fclimate_percentile_mask
#'
#' @return A length-1 character string, e.g. \code{"Lowest 10\% of values"}.
#'
#' @noRd
fclimate_slider_label <- function(pct, direction) {
  paste0(if (direction >= 0) "Highest " else "Lowest ", pct, "% of values")
}
