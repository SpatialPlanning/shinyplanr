# setup/2_setup_data.R
# Step 2: Prepare spatial data for shinyplanr: {country}
# Generated: {date}
#
# Run this script once to prepare the raw spatial data.
# Output: setup/data/{country}_RawData.rda
#
# HOW TO RUN: Click 'Source' or run line-by-line.

library(tidyverse)
library(spatialplanr)
library(sf)
library(terra)
# [IF oceandatr]
library(oceandatr)
# [END oceandatr]

# =============================================================================
# BASIC PARAMETERS
# =============================================================================

country <- "{country}"
crs <- "{crs}"
resolution <- {
  resolution
} # Planning unit size in meters

setup_dir <- "setup" # Location of this folder
data_path <- file.path(setup_dir, "data") # Raw spatial data files

# =============================================================================
# [IF oceandatr]
# BOUNDARIES (using oceandatr)
# =============================================================================

# Get EEZ boundary from Marine Regions database
# See: https://marineregions.org/gazetteer.php for valid names
bndry <- oceandatr::get_boundary(name = country, type = "eez") %>%
  sf::st_transform(crs = crs) %>%
  sf::st_geometry() %>%
  sf::st_sf()

# Alternative: Load custom boundary
# bndry <- sf::st_read(file.path(data_path, "my_boundary.gpkg")) %>%
#   sf::st_transform(crs = crs)

# Separate boundary (for plotting)
bndry <- bndry %>%
  sf::st_cast(to = "POLYGON") %>%
  dplyr::mutate(
    Area_km2 = sf::st_area(.) %>%
      units::set_units("km2") %>%
      units::drop_units()
  )

# Get coastline for plotting overlays
coast <- rnaturalearth::ne_countries(
  country = country,
  scale = "medium",
  returnclass = "sf"
) %>%
  sf::st_transform(crs = crs)

# If using a state rather than a coountry, you can try ne_states
# coast <- rnaturalearth::ne_states(country = country, returnclass = "sf") %>%
#   filter(name == state_name) %>%
#   sf::st_transform(crs = crs)

# Create planning unit grid
PUs <- spatialgridr::get_grid(
  boundary = bndry,
  crs = crs,
  output = "sf_hex",
  resolution = resolution
)

# Check the grid
ggplot() +
  geom_sf(data = PUs, fill = NA, colour = "grey80") +
  geom_sf(data = bndry, fill = NA, colour = "blue") +
  geom_sf(data = coast, fill = "darkgrey")

# [END oceandatr]
# [IF manual]
# BOUNDARIES (custom data)
# =============================================================================

# TODO: Load your boundary file
# bndry <- sf::st_read(file.path(data_path, "my_boundary.gpkg")) %>%
#   sf::st_transform(crs = crs)

# TODO: Load your coastline for plotting
# coast <- sf::st_read(file.path(data_path, "my_coastline.gpkg")) %>%
#   sf::st_transform(crs = crs)

# TODO: Create or load planning units
# PUs <- spatialgridr::get_grid(boundary = bndry,
#                               crs = crs,
#                               output = "sf_hex",
#                               resolution = resolution)

# [END manual]

# =============================================================================
# FEATURE DATA
# =============================================================================

# [IF oceandatr]
bathymetry <- oceandatr::get_bathymetry(
  spatial_grid = PUs,
  classify_bathymetry = TRUE
) # Keep geometry for bathymetry
geomorphology <- oceandatr::get_geomorphology(spatial_grid = PUs) %>%
  sf::st_drop_geometry()
knolls <- oceandatr::get_knolls(spatial_grid = PUs) %>% sf::st_drop_geometry()
seamounts <- oceandatr::get_seamounts(spatial_grid = PUs, buffer = 30000) %>%
  sf::st_drop_geometry()
enviro_zones <- oceandatr::get_enviro_zones(
  spatial_grid = PUs,
  max_num_clusters = 5,
  show_plots = FALSE
) %>%
  sf::st_drop_geometry()
corals <- oceandatr::get_coral_habitat(spatial_grid = PUs) %>%
  sf::st_drop_geometry()

dat_sf <- dplyr::bind_cols(
  bathymetry,
  geomorphology,
  knolls,
  seamounts,
  enviro_zones,
  corals
) %>%
  dplyr::mutate(across(where(is.numeric), ~ replace_na(.x, 0))) %>%
  rename_with(stringr::str_to_snake) # Replace any spaces in column names with underscores

# [END oceandatr]
# [IF manual]
# TODO: Load and process your feature data, then combine into dat_sf
# dat_sf <- dplyr::bind_cols(PUs, ...) %>%
#   dplyr::mutate(across(where(is.numeric), ~replace_na(.x, 0)))

# [END manual]

# =============================================================================
# [IF include_cost]
# COST DATA
# =============================================================================

PU_Area <- as.numeric(units::set_units(sf::st_area(PUs)[1], km^2)) %>% round(2)

cost <- dat_sf %>%
  dplyr::select(geometry) %>%
  spatialplanr::splnr_get_distCoast(custom_coast = coast) %>%
  dplyr::mutate(
    cost_area = PU_Area,
    cost_distance = coastDistance_km
  ) %>%
  dplyr::select(-coastDistance_km) %>%
  sf::st_drop_geometry()

dat_sf <- dplyr::bind_cols(dat_sf, cost)

# [END include_cost]

# =============================================================================
# [IF include_mpas]
# LOCKED-IN AREAS (MPAs)
# =============================================================================

mpas <- spatialplanr::splnr_get_MPAs(
  PlanUnits = PUs,
  Countries = country,
  Raw = TRUE
) %>%
  sf::st_transform(crs = crs) %>%
  dplyr::select(geometry) %>%
  spatialgridr::get_data_in_grid(
    spatial_grid = PUs,
    dat = .,
    name = "mpas",
    cutoff = 0.5
  ) %>%
  sf::st_drop_geometry()

dat_sf <- dplyr::bind_cols(dat_sf, mpas)

# [END include_mpas]

# =============================================================================
# [IF include_climate]
# CLIMATE DATA (optional)
# =============================================================================

# TODO: Load climate data if available
# climate_sf <- readr::read_rds(file.path(data_path, 'sst_trends.rds')) %>%
#   sf::st_transform(crs) %>%
#   sf::st_interpolate_aw(dat_sf, extensive = FALSE, na.rm = TRUE, keep_NA = TRUE)
# dat_sf <- dplyr::bind_cols(dat_sf, climate_sf %>% sf::st_drop_geometry())

# -----------------------------------------------------------------------------
# REGIONAL CLIMATE DATA (for the Climate Information tab, mod_7climate)
# -----------------------------------------------------------------------------
# The Climate Information tab shows the ORIGINAL climate rasters (not
# interpolated to planning units) over a LARGER region, so users can explore
# regional-scale climate refugia. Skip this section if you will not enable
# mod_7climate in 3_setup_app.R.

# 1. Define the regional polygon ----------------------------------------------
# Choose ONE method. Either way the result is `regional_poly`, a single sf
# polygon in EPSG:4326 used both to crop the rasters and to draw the region on
# the map. NOTE: end any pipeline with sf::st_sf(): sf::st_union() on its own
# returns a bare geometry set (sfc), not an sf object.
regional_method <- "bbox" # "bbox" or "polygon"

if (regional_method == "bbox") {
  # Bounding box in lon/lat (degrees). A box that crosses the dateline
  # (xmin > xmax) is NOT supported: use a polygon instead.
  regional_bbox <- c(xmin = 140, ymin = -30, xmax = 180, ymax = 10) # TODO
  regional_poly <- sf::st_bbox(regional_bbox, crs = sf::st_crs(4326)) %>%
    sf::st_as_sfc() %>%
    sf::st_sf()
} else {
  # regional_poly <- sf::st_read(file.path(data_path, "regional_polygon.gpkg")) %>%
  #   sf::st_transform(4326) %>%
  #   sf::st_union() %>%
  #   sf::st_sf()
}

# Drop interior rings (holes), e.g. islands inside an EEZ-based polygon. Holes
# would be masked out of the climate raster below and drawn as nested outlines
# around the islands in the app. The exterior ring of each polygon is kept. A
# bbox has no holes, so this does nothing for the "bbox" method.
regional_poly <- regional_poly %>%
  sf::st_geometry() %>%
  purrr::map(function(g) {
    if (inherits(g, "MULTIPOLYGON")) {
      sf::st_multipolygon(lapply(g, function(p) p[1]))
    } else {
      sf::st_polygon(g[1])
    }
  }) %>%
  sf::st_sfc(crs = sf::st_crs(regional_poly)) %>%
  sf::st_sf()

# 2. Crop the climate rasters to the regional polygon -------------------------
# Layer names MUST equal the Dict_Feature.csv nameVariable of the matching
# type == "Climate" rows (the Climate Information dropdown re-uses the Dict
# labels, grouping and justification text).
# TODO: replace with your own raster loading (one layer per climate variable).
# The raster must end up in EPSG:4326 (leaflet reprojects it for display).
# Skip project() if the source is already EPSG:4326/CRS84 (check with
# terra::crs(x, describe = TRUE)): it then needs no resampling. project()
# defaults to bilinear, which suits continuous climate metrics; use
# method = "near" for categorical layers.
# regional_rast <- terra::rast(file.path(data_path, "Climate", "my_climate.tif")) %>%
#   terra::crop(terra::vect(regional_poly)) %>%
#   terra::mask(terra::vect(regional_poly)) %>%
#   terra::project("EPSG:4326")
# names(regional_rast) <- c("climate_var_1", "climate_var_2") # Dict nameVariable

# 3. Antimeridian -------------------------------------------------------------
# Keep the raster and polygon in standard EPSG:4326 (-180..180); do NOT rotate
# or shift them here. When antimeridian = TRUE in 3_setup_app.R, the app shifts
# the regional polygon to 0-360 at runtime (the same way it treats the
# planning-area boundary), so the region is centred on the dateline. The raster
# needs no shift: leaflet repeats image overlays across world copies.

# 4. Check --------------------------------------------------------------------
# terra::plot(regional_rast[[1]])
# plot(sf::st_geometry(regional_poly), add = TRUE)
# message(
#   "Regional raster size: ",
#   format(object.size(terra::wrap(regional_rast)), units = "MB")
# )

# [END include_climate]

# =============================================================================
# SIMPLIFY BOUNDARY & COASTLINE (plotting only - reduces render time)
# =============================================================================
#
# bndry and coast are redrawn via ggplot2::geom_sf() on EVERY plot in the app
# (Scenario, Comparison, Layer Information tabs, reports) - full-resolution
# coastlines can have thousands of vertices, which is far more detail than is
# visible at the planning-unit scale and adds up over many renders per
# session.
#
# IMPORTANT: This simplification is applied AFTER `bndry`/`coast` were used
# to create the planning unit grid (PUs) above, so it has ZERO effect on the
# spatial analysis (planning units, features, cost, etc.) - only the
# saved boundary/coastline geometry used for plotting is affected.
#
# dTolerance is set relative to the planning unit resolution so the
# simplification error stays well within the visual size of a single
# planning unit. Increase/decrease the divisor below if the plotted
# boundary looks over- or under-simplified for your region.
simplify_tol <- resolution / 4 # same units as `crs` (usually meters)

bndry <- sf::st_simplify(
  bndry,
  preserveTopology = TRUE,
  dTolerance = simplify_tol
)
coast <- sf::st_simplify(
  coast,
  preserveTopology = TRUE,
  dTolerance = simplify_tol
)

# regional_poly is in degrees (EPSG:4326), so it needs a degree-based tolerance.
# Skipped if the REGIONAL CLIMATE DATA section was not completed.
if (exists("regional_poly")) {
  regional_poly <- sf::st_simplify(
    regional_poly,
    preserveTopology = TRUE,
    dTolerance = 0.05
  ) %>%
    sf::st_sf()
}

# =============================================================================
# FINAL PROCESSING AND SAVE
# =============================================================================

dat_sf <- dat_sf %>%
  dplyr::relocate(geometry, .after = tidyselect::everything())

if (any(is.na(sf::st_drop_geometry(dat_sf)))) {
  warning("NA values found in data - replacing with 0")
  dat_sf <- dat_sf %>%
    dplyr::mutate(across(where(is.numeric), ~ replace_na(., 0)))
}

message("Data columns: ", paste(names(dat_sf), collapse = ", "))

save(
  dat_sf,
  bndry,
  coast,
  file = file.path(data_path, paste0(country, "_RawData.rda"))
)

# Regional climate rasters (Climate Information tab, mod_7climate) are saved to
# their own file because a SpatRaster cannot be saved directly with save():
# it is wrapped first and unwrapped again in 3_setup_app.R.
# Only written when the REGIONAL CLIMATE DATA section above was completed.
if (exists("regional_rast") && exists("regional_poly")) {
  regional_rast_packed <- terra::wrap(regional_rast)
  save(
    regional_rast_packed,
    regional_poly,
    file = file.path(data_path, paste0(country, "_RegionalClimate.rda"))
  )
  message(
    "Regional climate data saved to: ",
    file.path(data_path, paste0(country, "_RegionalClimate.rda"))
  )
}

message(
  "Data saved to: ",
  file.path(data_path, paste0(country, "_RawData.rda"))
)
message("Next: open setup/3_setup_app.R and configure the app.")

# Open the next setup script -----------------------------------------------
if (
  requireNamespace('rstudioapi', quietly = TRUE) && rstudioapi::isAvailable()
) {
  rstudioapi::navigateToFile('setup/3_setup_app.R')
}
