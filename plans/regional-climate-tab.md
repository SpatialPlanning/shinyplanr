# Plan: Regional Climate Information tab (`mod_7climate`)

## Goal

A new standalone navbar tab, **Climate Information**, placed immediately to the
left of **Layer Information**. It shows the climate layers already in the app,
but as the **original rasters** (not interpolated to planning units) covering a
**larger regional polygon**, so users can judge how important climate refugia is
at a regional scale.

The tab mirrors the look of the interactive Layer Information tab
([`mod_4afeatures`](../R/mod_4afeatures.R)): a full-width leaflet map with
floating `absolutePanel`s. Controls:

- A climate-layer dropdown.
- A 0-100 % slider. The "best" x % of cells (the refugia) are drawn as a solid
  colour overlay on top of the continuous raster.

## Confirmed design decisions

| # | Decision |
|---|----------|
| 1 | **Standalone module** `R/mod_7climate.R`, its own navbar tab, placed before "Layer Information". Independent of `mod_4features` / `mod_4features_interactive`. |
| 2 | **Enable switch:** new option `mod_7climate` (default `FALSE`) in `3_setup_app.R`. When `TRUE` the tab is shown and the config **must** contain the regional rasters (validated at setup). Existing deployments are unaffected. (`mod_7credit` is only a placeholder option with no module file, so there is no clash.) |
| 3 | **Layer linking:** each layer name in the regional `SpatRaster` must equal a `Dict$nameVariable` of `type == "Climate"`. The dropdown reuses Dict `nameCommon`, `category` grouping, `units` and `justification`. |
| 4 | **Slider semantics (direction-aware):** highlight the best x % as refugia. Lowest values when `options$direction == -1`, highest values when `options$direction == 1`. The label adapts ("Lowest 10 %" / "Highest 10 %"). |
| 5 | **Threshold population:** computed over **all non-NA cells of the whole regional raster** (not just the planning area). The planning-area boundary `bndry` is drawn as an outline so users see the study area in context. |
| 6 | **Storage:** a `terra::wrap()`-ed `SpatRaster` (one layer per climate variable) in the config RDS, rendered with `leaflet::addRasterImage()`. The slider overlay is a second raster (cells inside the percentile cut kept, others `NA`) drawn in a single solid colour. |
| 7 | **Projection / dateline:** done at **setup time** in `2_setup_data.R`. Crop to the regional polygon, project to EPSG:4326 and, if `antimeridian = TRUE`, rotate to 0-360. The app does no reprojection. |
| 8 | **Regional polygon in `2_setup_data.R`:** the user chooses either a bounding box (lon/lat) or a custom polygon. Either way a single polygon (`sf`) is produced and used both to crop the rasters and to plot the region on the map. |
| 9 | **Config key:** optional top-level key `climate_regional`. It is **not** in `.shinyplanr_required_keys` and the **schema version is not bumped** (additive, like the `cost_plot_*` precedent). Validated only when `options$mod_7climate` is `TRUE`. |
| 10 | `bndry` already exists in the config, so only the packed raster and the regional polygon are stored in `climate_regional`; `bndry` is reused as-is for the outline. |

## Data flow

```mermaid
flowchart LR
    A[Climate RDS rasters] --> B[2_setup_data.R crop to regional polygon]
    B --> C[project to 4326 and rotate 0-360 if antimeridian]
    C --> D[save regional raster and polygon to RawData.rda]
    D --> E[3_setup_app.R wrap raster into climate_regional]
    E --> F[config rds]
    F --> G[mod_7climate server]
    G --> H[addRasterImage continuous layer]
    G --> I[percentile overlay raster solid colour]
    G --> J[bndry and regional polygon outlines]
```

## `climate_regional` structure

```r
climate_regional <- list(
  raster  = terra::wrap(regional_rast), # layers named by Dict nameVariable (Climate)
  polygon = regional_poly                # sf, EPSG:4326 (0-360 if antimeridian)
)
```

## Todo list

### Setup scripts (templates)

- [ ] `inst/templates/setup/2_setup_data.R`: add a new `REGIONAL CLIMATE DATA`
      section inside the `[IF include_climate]` block, after the existing
      climate section. It should:
  - define `regional_method <- "bbox"` (or `"polygon"`) as the switch;
  - bbox option: `regional_bbox <- c(xmin=, ymin=, xmax=, ymax=)` in lon/lat,
    converted with `sf::st_bbox()` / `sf::st_as_sfc()` into a polygon;
  - polygon option: `sf::st_read()` of a user file, transformed to EPSG:4326;
  - `regional_poly` (sf polygon) is the single object used for cropping and
    plotting;
  - read the same climate raster files used for the PU-level data, **crop and
    mask** to `regional_poly` (`terra::crop()` / `terra::mask()`), set
    `names()` to the Dict `nameVariable` values, then `terra::project()` to
    EPSG:4326;
  - when the app will use `antimeridian = TRUE`, `terra::rotate()` to 0-360
    (user sets `antimeridian` flag in this script, matching `3_setup_app.R`);
  - a quick `terra::plot()` / `ggplot` check of the raster and polygon;
  - add `regional_rast` and `regional_poly` to the objects saved by the final
    `save()` call.
- [ ] `inst/templates/setup/3_setup_app.R`: add `mod_7climate = FALSE` (with a
      explanatory comment) next to the other `mod_*` switches. When `TRUE`, build
      `climate_regional <- list(raster = terra::wrap(regional_rast), polygon =
      regional_poly)` after loading `RawData.rda`, add it to `config_list`, and
      add `regional_rast`, `regional_poly`, `climate_regional` to the clean-up
      `rm()` list. Gate this block on `shinyplanr_options$mod_7climate`.
- [ ] `R/create_template.R` / `[IF include_climate]` markers: confirm the new
      block sits inside the existing `include_climate` condition and that
      `terra` is already loaded in `2_setup_data.R` (it is: `library(terra)`).

### Package code

- [ ] `DESCRIPTION`: add `terra` to `Imports` (**needs your approval, new
      dependency**; `leaflet::addRasterImage()` also needs `terra`/`raster`).
- [ ] `R/utils_leaflet.R` (or a new `R/utils_climate.R`): add small, testable
      helpers (no reactive context):
  - `fclimate_percentile_mask(r, pct, direction)` returns a `SpatRaster` with
    only the best `pct` % cells kept (others `NA`). `pct = 0` returns all-`NA`;
    handles all-`NA` layers gracefully;
  - `fclimate_slider_label(pct, direction)` returns "Lowest x %" / "Highest x %".
- [ ] `R/mod_7climate.R` (create with `golem::add_module("7climate", with_test =
      TRUE)`):
  - UI: copy the `mod_4afeatures_ui()` layout. A `leafletOutput` with
    `height = "calc(100vh - 180px)"`, a top-left `absolutePanel` with the layer
    `selectInput` (grouped by Dict `category`, Climate rows only, named-list
    pattern to keep Dict order) and the `sliderInput` (0-100, step 1, default
    10), and a top-right info panel (`uiOutput`) with `nameCommon`, category,
    units, justification;
  - server `mod_7climate_server(id, cfg, tab_visible)`: `terra::unwrap()` the
    raster once at init; draw the base map once with `renderLeaflet`
    (provider from `options$leaflet_provider`, `fitBounds` to the regional
    polygon bbox);
  - render function using `leafletProxy`: `clearImages()`, `clearControls()`,
    `addRasterImage()` for the selected layer (continuous palette, same
    `YlGnBu` and legend styling as `mod_4afeatures` for consistency), then the
    percentile overlay raster in a single dark-blue colour, then the regional
    polygon and `bndry` outlines (via `fprep_wgs84()`) and the coast overlay via
    `fadd_coast_overlay()`;
  - observers: `observeEvent()` only (no `observe()`), re-render on
    `input$selectedLayer`, `input$percentile` (debounced), and on
    `tab_visible()` becoming `TRUE` (mirrors `mod_4afeatures`);
  - use `reactiveValues()` for local state, no `reactive()` / `reactiveVal()`,
    per AGENTS.md. (The `tab_visible` reactive passed in is the existing
    convention.)
- [ ] `R/app_ui.R`: add a `Climate Information` `tabPanel` (gated on
      `isTRUE(options$mod_7climate)`) **before** the `Layer Information` block.
- [ ] `R/app_server.R`: add an `observeEvent(input$navbar == "Climate
      Information", ..., once = TRUE)` block, gated on `options$mod_7climate`,
      with `tab_visible_7 <- reactive(input$navbar == "Climate Information")`.
- [ ] `R/validate_config.R` (`validate_shinyplanr_data()`): when
      `opts$mod_7climate` is `TRUE`, add checks that `climate_regional` exists,
      its raster layer names are all `Dict` Climate `nameVariable`s (and at least
      one exists), the polygon is an `sf` object, and the polygon/raster CRS is
      EPSG:4326.
- [ ] `R/app_config.R` `get_pkg_config()`: it currently returns **only**
      `.shinyplanr_required_keys` (`mget(required, ...)`), so the optional
      `climate_regional` key would be silently dropped. Extend it to also
      include optional keys that are present, e.g.
      `optional <- intersect("climate_regional", ls(shinyplanr_config))` and
      `mget(c(required, optional), ...)`. `load_config()` itself needs no change
      (it copies every key in the RDS into `shinyplanr_config`). Add a test
      that `get_pkg_config()` returns `climate_regional` when it is present and
      omits it (without error) when absent.
- [ ] `data-raw/build_stub_sysdata.R`: add `mod_7climate = FALSE` to the stub
      options for consistency (no new required key, so no sysdata change is
      strictly required); re-run only if the stub options list changes.

### Tests (mirroring `R/` files)

- [ ] `tests/testthat/test-mod_7climate.R`: UI returns a tag list; contains the
      leaflet output, layer selector and slider; dropdown contains only Climate
      Dict rows in Dict order; server initialises with a tiny synthetic
      `SpatRaster` and does not error.
- [ ] Tests for `fclimate_percentile_mask()` and `fclimate_slider_label()`:
      direction -1 vs 1, `pct = 0`, `pct = 100`, NA handling, constant raster.
- [ ] `tests/testthat/test-validate_config.R`: new `mod_7climate` checks pass
      and fail as expected.
- [ ] `tests/testthat/test-create_template.R` / `test-process_template.R`: the
      generated `2_setup_data.R` / `3_setup_app.R` still parse with
      `include_climate = TRUE/FALSE`.

### Docs

- [ ] `vignettes/ac-setting-up.qmd`: document `mod_7climate`, the regional
      polygon/bbox choice, and the "layer names must equal Dict Climate
      nameVariable" rule.
- [ ] `inst/templates/markdown/`: optional short `shinyplanr_7climate.md` is
      **not** planned (the info panel reuses Dict justification text).
- [ ] `NEWS.md`: entry for the new Climate Information tab.
- [ ] `inst/WORDLIST`: add any new words flagged by spelling checks.

### Verification

- [ ] `devtools::document()`, `devtools::load_all()`, `devtools::test()`.
- [ ] Run the template setup against the WestPacific deployment (dateline
      crossing, `antimeridian = TRUE`) and confirm the rasters render in the
      correct place with no wrap-around artefacts; confirm the slider overlay and
      legend behave for both `direction` values. (Manual check; cannot be fully
      automated.)
- [ ] State whether a generated template is affected and how it was checked.

## Risks and notes

- **File size:** a regional raster stack (15 layers in the WestPacific data) can
  be large. Keep within the 5 MB package guideline by cropping tightly and, if
  needed, `terra::aggregate()` in the setup script. Add a message in
  `2_setup_data.R` printing the raster size.
- **Climate layers vs. regional extent:** every Climate Dict layer must exist in
  the regional raster; validation enforces this when `mod_7climate = TRUE`.
- **`addRasterImage()` reprojects to EPSG:3857 internally** (resampling). Passing
  EPSG:4326 data avoids the extra projection step on our side; `project = TRUE`
  (default) is still required by leaflet.
- **0-360 longitudes:** `addRasterImage()` handles values beyond 180 the same
  way `leafgl` does for the sf layers; verify with the WestPacific data.
- **Template alignment:** all changes must also work for projects generated by
  `create_shinyplanr_template()`; the new section is inside the existing
  `include_climate` conditional and the new option defaults to `FALSE`.
