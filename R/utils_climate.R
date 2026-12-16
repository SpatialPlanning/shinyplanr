#' Keep only the best x\% of cells in a climate raster layer
#'
#' Used by the Climate Information tab (\code{mod_7climate}) to build the solid
#' colour "refugia" overlay. By default the percentile threshold is computed
#' over ALL non-NA cells of the supplied raster (the whole regional raster).
#' When \code{area} is supplied, the threshold is computed only from the cells
#' inside \code{area}, and cells outside it are \code{NA} in the result.
#'
#' Ties at the threshold are all kept, so slightly more than \code{pct}\% of
#' cells can be returned (e.g. for a raster with many identical values).
#'
#' @param r A single-layer \code{terra::SpatRaster}.
#' @param pct Numeric, 0-100. Percentage of non-NA cells to keep.
#' @param direction Numeric. \code{1} = high values are refugia (keep the
#'   highest \code{pct}\%); \code{-1} = low values are refugia (keep the lowest
#'   \code{pct}\%). Normally \code{options$direction}.
#' @param area Optional \code{sf}/\code{sfc} polygon in the same CRS and
#'   longitude convention as \code{r} (see \code{fclimate_area_to_raster_crs()}).
#'   \code{NULL} (default) uses the whole raster.
#'
#' @return A single-layer \code{terra::SpatRaster}: kept cells are \code{1},
#'   all other cells are \code{NA}. When \code{pct <= 0}, every cell is
#'   \code{NA}.
#'
#' @noRd
fclimate_percentile_mask <- function(r, pct, direction, area = NULL) {
  if (!is.null(area)) {
    # touches = TRUE keeps cells the polygon only partly covers, so a small
    # area (e.g. a few cells) is not lost to centre-point sampling.
    area_vect <- terra::vect(sf::st_as_sf(sf::st_geometry(area)))
    r <- terra::mask(r, area_vect, touches = TRUE)
  }

  if (pct <= 0) {
    return(terra::ifel(is.na(r), NA, NA))
  }

  # stats::quantile() on the in-memory values is used rather than
  # terra::global(..., "quantile") to avoid terra-version-specific syntax.
  # shortcut: assumes the raster fits in memory (it is already unwrapped in
  # memory by the app); revisit if regional rasters ever become huge.
  vals <- terra::values(r, mat = FALSE)
  if (all(is.na(vals))) {
    return(terra::ifel(is.na(r), NA, NA))
  }
  p <- if (direction >= 0) 1 - pct / 100 else pct / 100
  thr <- stats::quantile(vals, probs = p, na.rm = TRUE, names = FALSE)

  keep <- if (direction >= 0) r >= thr else r <= thr
  terra::ifel(keep, 1, NA)
}


#' Convert leaflet map bounds to an sf box
#'
#' Turns \code{input$leaflet_map_bounds} (a list with \code{north},
#' \code{south}, \code{east}, \code{west}) into a single-feature \code{sfc}
#' polygon in EPSG:4326. Longitudes are left as reported by leaflet, so they
#' follow the same 0-360 convention as the map when
#' \code{options$antimeridian} is \code{TRUE}.
#'
#' @param bounds List with numeric \code{north}, \code{south}, \code{east},
#'   \code{west}, or \code{NULL}.
#'
#' @return An \code{sfc} polygon (EPSG:4326), or \code{NULL} when \code{bounds}
#'   is missing or invalid.
#'
#' @noRd
fclimate_bounds_to_sf <- function(bounds) {
  keys <- c("north", "south", "east", "west")
  if (is.null(bounds) || !all(keys %in% names(bounds))) {
    return(NULL)
  }
  v <- suppressWarnings(as.numeric(unlist(bounds[keys])))
  if (length(v) != 4 || anyNA(v) || v[1] <= v[2] || v[3] <= v[4]) {
    return(NULL)
  }
  sf::st_as_sfc(
    sf::st_bbox(
      c(xmin = v[4], ymin = v[2], xmax = v[3], ymax = v[1]),
      crs = sf::st_crs(4326)
    )
  )
}


#' Convert a leaflet.extras draw event to an sf polygon
#'
#' Turns the payload of \code{input$<map>_draw_new_feature} (a GeoJSON-like
#' list) into a single-feature \code{sfc} polygon in EPSG:4326. Only
#' \code{Polygon} features are supported (rectangles are reported as polygons).
#'
#' @param feature The draw event list, or \code{NULL}.
#'
#' @return An \code{sfc} polygon (EPSG:4326), or \code{NULL} when
#'   \code{feature} is not a usable polygon.
#'
#' @noRd
fclimate_draw_to_sf <- function(feature) {
  if (
    is.null(feature) ||
      !identical(feature$geometry$type, "Polygon") ||
      length(feature$geometry$coordinates) == 0
  ) {
    return(NULL)
  }
  ring <- feature$geometry$coordinates[[1]]
  coords <- tryCatch(
    do.call(rbind, lapply(ring, function(p) as.numeric(unlist(p))[1:2])),
    error = function(e) NULL
  )
  if (is.null(coords) || nrow(coords) < 4 || anyNA(coords)) {
    return(NULL)
  }
  poly <- sf::st_polygon(list(coords))
  sf::st_sfc(poly, crs = 4326)
}


#' Remove interior rings (holes) from polygons
#'
#' A regional polygon built from an EEZ has holes where islands sit. Those
#' holes would otherwise be carried into the recalculation area and drawn as
#' nested outlines around the islands. Each polygon is rebuilt from its
#' exterior ring only. Geometry with no holes is returned unchanged.
#'
#' @param x An \code{sf} or \code{sfc} of \code{POLYGON}/\code{MULTIPOLYGON}
#'   geometries.
#'
#' @return Same class and CRS as \code{x}, without interior rings.
#'
#' @noRd
fclimate_drop_holes <- function(x) {
  geom <- sf::st_geometry(x)
  out <- sf::st_sfc(
    lapply(geom, function(g) {
      if (inherits(g, "POLYGON")) {
        sf::st_polygon(g[1])
      } else if (inherits(g, "MULTIPOLYGON")) {
        sf::st_multipolygon(lapply(g, function(p) p[1]))
      } else {
        g
      }
    }),
    crs = sf::st_crs(geom),
    precision = sf::st_precision(geom)
  )
  # A bare sfc has no data frame to update; an sf needs its geometry replaced.
  if (inherits(x, "sf")) {
    sf::st_geometry(x) <- out
    x
  } else {
    out
  }
}


#' Work out the area of interest for a climate recalculation
#'
#' Uses the drawn shape when there is one, otherwise the visible map bounds,
#' and always clips the result to the regional polygon (the outer limit set at
#' setup time). Inputs and output share the map's longitude convention (0-360
#' when \code{options$antimeridian} is \code{TRUE}).
#'
#' @param drawn_sf \code{sfc} polygon from \code{fclimate_draw_to_sf()}, or
#'   \code{NULL}.
#' @param bounds_sf \code{sfc} polygon from \code{fclimate_bounds_to_sf()}, or
#'   \code{NULL}.
#' @param regional_poly \code{sf}/\code{sfc} regional polygon in map space.
#' @param antimeridian Logical. Whether the map is in 0-360 space. Drawn
#'   shapes and bounds are wrapped into 0-360 (or -180..180) first, because
#'   leaflet reports longitudes beyond that range when the map is panned across
#'   world copies.
#'
#' @return An \code{sfc} polygon (EPSG:4326, map space), or \code{NULL} when
#'   there is no usable area or it does not overlap the region.
#'
#' @noRd
fclimate_resolve_area <- function(
  drawn_sf,
  bounds_sf,
  regional_poly,
  antimeridian = FALSE
) {
  area <- if (!is.null(drawn_sf)) drawn_sf else bounds_sf
  if (is.null(area)) {
    return(NULL)
  }

  # Planar maths (s2 off): the area and region are plain lon/lat shapes that
  # may extend past +/-180 (0-360 space), which s2 rejects.
  old <- sf::sf_use_s2(FALSE)
  on.exit(sf::sf_use_s2(old), add = TRUE)

  area <- fclimate_wrap_lon(area, antimeridian)
  out <- tryCatch(
    suppressWarnings(suppressMessages({
      region <- sf::st_union(sf::st_make_valid(sf::st_geometry(regional_poly)))
      sf::st_intersection(sf::st_make_valid(area), region)
    })),
    error = function(e) NULL
  )
  if (is.null(out) || length(out) == 0 || all(sf::st_is_empty(out))) {
    return(NULL)
  }
  if (any(sf::st_geometry_type(out) == "GEOMETRYCOLLECTION")) {
    out <- suppressWarnings(sf::st_collection_extract(out, "POLYGON"))
  }
  if (length(out) == 0 || !any(grepl("POLYGON", sf::st_geometry_type(out)))) {
    return(NULL)
  }
  suppressWarnings(sf::st_union(out))
}


#' Wrap longitudes of a polygon into the map's longitude range
#'
#' Leaflet reports bounds/drawn coordinates beyond +/-180 when the user has
#' panned across repeated world copies. This shifts whole-world offsets back
#' into 0-360 (\code{antimeridian = TRUE}) or -180..180 (\code{FALSE}) by
#' translating by a multiple of 360 degrees, based on the polygon centroid
#' longitude, so the shape itself is not distorted.
#'
#' @param x An \code{sfc} polygon in EPSG:4326.
#' @param antimeridian Logical.
#'
#' @return An \code{sfc} in EPSG:4326.
#'
#' @noRd
fclimate_wrap_lon <- function(x, antimeridian = FALSE) {
  bb <- suppressWarnings(sf::st_bbox(x))
  mid <- (bb[["xmin"]] + bb[["xmax"]]) / 2
  lo <- if (isTRUE(antimeridian)) 0 else -180
  shift <- 360 * floor((mid - lo) / 360)
  if (shift == 0) {
    return(x)
  }
  crs <- sf::st_crs(x)
  shifted <- lapply(sf::st_geometry(x), function(g) g - c(shift, 0))
  sf::st_sfc(shifted, crs = crs)
}


#' Convert a map-space area to the raster's standard -180..180 convention
#'
#' The regional raster is stored unshifted (-180..180), but the map, regional
#' polygon and drawn shapes are in 0-360 space when \code{antimeridian} is
#' \code{TRUE}. This splits the area at the dateline and returns it in
#' -180..180 so \code{terra} can mask the raster.
#'
#' @param area_sf \code{sfc} polygon in EPSG:4326 map space.
#' @param antimeridian Logical. Whether \code{area_sf} is in 0-360 space.
#'
#' @return An \code{sfc} (EPSG:4326, -180..180). Unchanged when
#'   \code{antimeridian} is \code{FALSE}.
#'
#' @noRd
fclimate_area_to_raster_crs <- function(area_sf, antimeridian = FALSE) {
  if (!isTRUE(antimeridian)) {
    return(area_sf)
  }

  # Planar maths (s2 off): the polygon edges are plain lon/lat boxes, and s2
  # would treat them as geodesics and bend the latitudes.
  old <- sf::sf_use_s2(FALSE)
  on.exit(sf::sf_use_s2(old), add = TRUE)

  crs <- sf::st_crs(area_sf)
  geom <- sf::st_geometry(area_sf)
  west <- sf::st_sfc(
    sf::st_polygon(list(cbind(c(0, 180, 180, 0, 0), c(-90, -90, 90, 90, -90)))),
    crs = crs
  )
  east <- sf::st_sfc(
    sf::st_polygon(list(cbind(
      c(180, 360, 360, 180, 180),
      c(-90, -90, 90, 90, -90)
    ))),
    crs = crs
  )
  part_w <- suppressWarnings(sf::st_intersection(geom, west))
  part_e <- suppressWarnings(sf::st_intersection(geom, east))
  # The eastern half (180..360) maps onto -180..0.
  part_e <- sf::st_sfc(
    lapply(part_e, function(g) g - c(360, 0)),
    crs = crs
  )
  parts <- c(part_w, part_e)
  parts <- parts[!sf::st_is_empty(parts)]
  sf::st_make_valid(suppressWarnings(sf::st_union(parts)))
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
  paste0(
    if (direction >= 0) "Highest " else "Lowest ",
    pct,
    "% of climate refugia areas"
  )
}


#' Convert a literal backslash-n in a climate name to a real newline
#'
#' A name typed with \code{\\n} in \code{Dict_Feature.csv} reaches the app as
#' two characters (a backslash and an \code{n}). This turns them into a real
#' newline so each place that shows the name can decide how to render it.
#'
#' @param x Character vector.
#' @param newline What to replace the break with. Default \code{"\n"} keeps a
#'   real newline (for the colourbar title); use \code{" "} where a break
#'   cannot be shown (e.g. a dropdown label).
#'
#' @return Character vector, same length as \code{x}.
#'
#' @noRd
fclimate_name_newline <- function(x, newline = "\n") {
  gsub("\\n", newline, x, fixed = TRUE)
}


#' Climate name as HTML, with a line break wherever the name has a newline
#'
#' HTML collapses a plain newline to a space, so each break becomes a
#' \code{<br>} tag.
#'
#' @param x Character, length 1.
#'
#' @return A \code{shiny::tagList} (text pieces separated by \code{<br>}).
#'
#' @noRd
fclimate_name_html <- function(x) {
  lines <- strsplit(fclimate_name_newline(x), "\n", fixed = TRUE)[[1]]
  out <- list()
  for (i in seq_along(lines)) {
    if (i > 1) {
      out <- c(out, list(shiny::tags$br()))
    }
    out <- c(out, list(lines[[i]]))
  }
  shiny::tagList(out)
}
