# Plan: Dynamic area of interest for the Climate Information tab

Builds on [`plans/regional-climate-tab.md`](regional-climate-tab.md) and
[`R/mod_7climate.R`](../R/mod_7climate.R).

## Goal

Keep the setup-time regional polygon as the **outer limit**, but let the user
change the area used for the percentile ("refugia") calculation:

1. **Screen extent:** zoom/pan the map, then recalculate for what is visible.
2. **Drawn shape:** draw a rectangle or polygon with `leaflet.extras`, then
   recalculate for that shape.

Nothing happens automatically. A single **Recalculate** button applies the area.

## Confirmed design decisions

| # | Decision |
|---|----------|
| 1 | One **Recalculate** button. If a drawn shape exists, it is used; otherwise the current map view (screen bounds) is used. |
| 2 | **Percentile is computed on the selected area only** (cells inside the area, intersected with the regional raster). |
| 3 | **Palette and legend stay fixed** to the full regional raster range, so colours remain in the context chosen by the app builder. |
| 4 | The area is **always clipped to the regional polygon** (outer bound). Anything drawn or viewed outside it is ignored. |
| 5 | A **Reset to full region** button clears the drawn shape and returns to the regional area. |
| 6 | `leaflet.extras` is approved as a new `Imports` dependency. |
| 7 | Nothing is recalculated on zoom/pan/draw. Draw and map-bounds events only **store** state; only the button triggers `render_layer()`. |

## Behaviour

```mermaid
flowchart TD
    A[User zooms or draws shape] --> B[Store bounds and drawn feature in local_rv]
    B --> C[Button label shows pending area]
    C --> D[User clicks Recalculate]
    D --> E{Drawn shape exists}
    E -->|yes| F[Area = drawn polygon]
    E -->|no| G[Area = current map bounds box]
    F --> H[Intersect with regional polygon]
    G --> H
    H --> I[Crop and mask raster to area]
    I --> J[Percentile mask from area values]
    J --> K[Redraw: full raster with fixed palette plus overlay plus area outline]
```

## Design notes

- **What gets recomputed.** Only the percentile threshold and the overlay. The
  continuous raster layer and palette are still built from the full regional
  raster, so colours do not change. The overlay raster is the percentile mask of
  the *clipped* raster, so it only appears inside the chosen area.
- **Area outline.** Draw the active area (when not the full region) as a
  distinct outline (e.g. solid red, group `"area_outline"`) so users see what the
  percentile applies to. The info panel text changes from "across the whole
  region shown" to "within the selected area".
- **Screen bounds.** `leaflet` exposes `input$leaflet_map_bounds`
  (`north`, `south`, `east`, `west`) automatically. Convert to an `sf` box with
  `sf::st_bbox()` + `sf::st_as_sfc()` (CRS 4326). Read it **inside** the button
  observer (not as a trigger), so panning never recalculates.
- **Drawn shape.** `leaflet.extras::addDrawToolbar()` provides
  `input$leaflet_map_draw_new_feature` (GeoJSON-like list) and
  `input$leaflet_map_draw_deleted_features`. Enable only `rectangleOptions` and
  `polygonOptions` (disable polyline, circle, marker), and
  `editOptions(edit = FALSE)` to keep it simple. Only one shape is kept: a new
  feature replaces the previous one (call `clearGroup` / remove the old layer).
  Convert the coordinates to `sf` with a small helper.
- **Antimeridian.** The map, regional polygon and drawn shapes are in 0-360
  space when `options$antimeridian` is `TRUE`, but the raster is stored in
  -180..180 and is not shifted. Before `terra::crop()/mask()`, the area polygon
  must be converted back to -180..180 (split at the dateline) and intersected
  with the raster extent. Put this in a helper
  (`fclimate_area_to_raster_crs()`), and test it with a dateline-crossing
  polygon. This is the main risk (see below).
- **Edge cases.** Area with no overlap with the region, area with all-NA cells,
  area smaller than one raster cell: keep the previous state and show a
  `shiny::showNotification()` warning instead of erroring.
- **Reactive rules (AGENTS.md).** `observeEvent()` only, `reactiveValues()` for
  state (`local_rv$area_sf`, `local_rv$drawn_sf`), no `reactive()` outside the
  existing debounce pattern.
- **Template impact.** None for `create_template()` or the setup scripts: no new
  config keys. `leaflet.extras` is a package-level dependency only.

## Todo list

### Dependency

- [ ] Add `leaflet.extras` to `Imports` in `DESCRIPTION` (approved).

### Helpers in `R/utils_climate.R` (pure, testable without a reactive context)

- [ ] `fclimate_bounds_to_sf(bounds)` converts the leaflet
      `input$leaflet_map_bounds` list (north/south/east/west) to an `sfc` box in
      EPSG:4326. Return `NULL` for missing/invalid bounds.
- [ ] `fclimate_draw_to_sf(feature)` converts the
      `leaflet_map_draw_new_feature` payload (rectangle/polygon coordinates) to
      an `sfc` polygon in EPSG:4326. Return `NULL` if not a polygon.
- [ ] `fclimate_resolve_area(drawn_sf, bounds_sf, regional_poly)` returns the
      area to use (drawn if present, else bounds) intersected with the regional
      polygon; returns `NULL` when the intersection is empty.
- [ ] `fclimate_area_to_raster_crs(area_sf, antimeridian)` converts the
      (possibly 0-360) area back to standard -180..180 (using
      `sf::st_shift_longitude()` / splitting at the dateline) for cropping the
      unshifted raster.
- [ ] `fclimate_percentile_mask()`: add an optional `area` argument (a
      `SpatRaster`-compatible `sf`/`SpatVector`, default `NULL`). When supplied,
      the quantile threshold is computed only from cells inside `area`, and cells
      outside `area` are `NA` in the returned mask. Existing callers and tests
      keep working when `area = NULL`.

### Module changes in `R/mod_7climate.R`

- [ ] **UI:** in the top-left `absolutePanel`, below the slider, add
      `actionButton(ns("recalc"), "Recalculate for visible area / drawn shape")`
      and a smaller `actionButton(ns("reset_area"), "Reset to full region")`, plus a
      one-line hint explaining that zooming or drawing does nothing until the button
      is pressed. Keep ids namespaced with `ns()`.
- [ ] **Base map:** in `renderLeaflet`, add
      `leaflet.extras::addDrawToolbar(targetGroup = "drawn_area",
      polylineOptions = FALSE, circleOptions = FALSE, markerOptions = FALSE,
      circleMarkerOptions = FALSE, rectangleOptions = ..., polygonOptions = ...,
      editOptions = leaflet.extras::editToolbarOptions(edit = FALSE))`.
- [ ] **State:** extend `local_rv` with `drawn_sf` (`NULL`) and `area_sf`
      (`NULL` = full region).
- [ ] **Draw observers:** `observeEvent(input$leaflet_map_draw_new_feature, ...)`
      stores `local_rv$drawn_sf` (replacing any previous shape and clearing the old
      drawn layer); `observeEvent(input$leaflet_map_draw_deleted_features, ...)`
      sets it to `NULL`. Neither calls `render_layer()`.
- [ ] **Recalculate observer:** `observeEvent(input$recalc, ...)` resolves the
      area with `fclimate_resolve_area()` (reading
      `input$leaflet_map_bounds` via `shiny::isolate()`), shows a notification and
      returns if the result is `NULL`/empty, otherwise sets `local_rv$area_sf` and
      calls `render_layer()`.
- [ ] **Reset observer:** `observeEvent(input$reset_area, ...)` clears
      `local_rv$drawn_sf` and `local_rv$area_sf`, removes the drawn layer via
      `leaflet::clearGroup("drawn_area")`, and re-renders.
- [ ] **`render_layer()`:** keep palette/legend/continuous raster on the full
      `regional_rast`; compute the overlay with
      `fclimate_percentile_mask(layer, pct, direction, area = <area in raster CRS>)`
      when `local_rv$area_sf` is non-`NULL`. Add the `"area_outline"` polygon when
      an area is active. Make sure `clearShapes()` does not wipe the drawn shape
      (add drawn shapes to a separate group, or re-add it) and that the overlay
      group is cleared on every redraw.
- [ ] **Info panel text:** switch "calculated across the whole region shown" to
      "calculated within the selected area" when `local_rv$area_sf` is set. Optionally
      show the area size (number of cells or approximate km2).
- [ ] Keep the existing slider debounce and tab-visibility observers; they should
      use the stored `local_rv$area_sf` so a layer/percentile change keeps the
      current area.

### Tests

- [ ] `tests/testthat/test-utils_climate.R`: tests for each new helper:
      bounds to sf (valid, missing, NULL), draw payload to sf (rectangle, polygon,
      non-polygon), `fclimate_resolve_area()` (drawn wins, bounds fallback, outside
      the region returns `NULL`), `fclimate_area_to_raster_crs()` with a
      0-360 polygon crossing the dateline, and `fclimate_percentile_mask()` with
      `area` (threshold uses only in-area cells, out-of-area cells are `NA`,
      `area = NULL` unchanged).
- [ ] `tests/testthat/test-mod_7climate.R`: UI contains `recalc` and `reset_area`
      buttons; server does not error when the button is clicked with and without
      a drawn shape (`session$setInputs(recalc = 1, ...)`), and a no-overlap area
      leaves `local_rv$area_sf` unchanged. Note the existing limitation that
      `shinyjs::delay(0)` output does not fire inside `testServer()`; assert on
      `local_rv` state rather than rendered output.

### Docs

- [ ] `NEWS.md`: entry describing the Recalculate / draw-area feature.
- [ ] `vignettes/ab-using-shinyplanr.qmd` (and the manual chapter
      `data-raw/manual/chapters/02-using-shinyplanr.qmd` if it documents the Climate
      tab): short description of zoom/draw + Recalculate + Reset.
- [ ] `inst/WORDLIST`: add any new words flagged by the spelling check.

### Verification

- [ ] `devtools::document()`, `devtools::load_all()`, `devtools::test()`.
- [ ] Manual check in `golem::run_dev()` with a non-dateline region: zoom in,
      press Recalculate, confirm the overlay percentile reflects the visible area
      and the palette does not change; draw a rectangle and a polygon; reset.
- [ ] Manual check with the WestPacific data (`antimeridian = TRUE`): draw a
      shape that straddles 180 and confirm the overlay lands in the right place
      with no wrap-around.
- [ ] State whether a generated template is affected (expected: no setup or
      config change) and say what could not be verified automatically.

## Risks and trade-offs

- **Antimeridian coordinate handling** is the riskiest part: the map and drawn
  shapes live in 0-360 space but the raster is -180..180. A mistake here yields
  an empty or wrong-area mask. Mitigated by a dedicated helper and a
  dateline-crossing unit test, plus a manual WestPacific check.
- **Fixed palette vs. area percentile:** with a fixed palette, a small area may
  show mostly similar colours; that is intended (context of the regional range),
  but the legend should not imply the percentile is regional. The info panel and
  overlay legend label should say "within the selected area".
- **Screen bounds depend on browser window size**, so the same zoom level can
  give different areas on different screens. That is inherent to "screen area";
  showing the active area outline after recalculating makes it explicit.
- **`input$leaflet_map_bounds` only exists after the map is drawn.** The
  button handler must handle `NULL` (e.g. clicked before the first visit).
- **`leaflet.extras` adds a JS dependency** (Leaflet.draw) to the app bundle;
  small but a new package for `deploy.R` / renv consumers of generated templates.
- **Rejected alternative:** auto-recalculating on `moveend` with debounce. It was
  excluded by your requirement (button only) and would also repeat the raster
  re-render on every pan.
