#' 7climate UI Function -- Regional Climate Information
#'
#' @description A shiny Module providing an interactive leaflet map of the
#'   ORIGINAL climate rasters (not interpolated to planning units) over a larger
#'   regional polygon. The user selects a climate layer from a dropdown and a
#'   percentile slider highlights the "best" x\% of cells (the refugia) as a
#'   solid colour overlay: the lowest values when \code{options$direction} is
#'   -1, the highest when it is 1.
#'
#'   The raster and regional polygon come from \code{cfg$climate_regional},
#'   which is only present when \code{options$mod_7climate} is \code{TRUE} (see
#'   \code{setup/2_setup_data.R} and \code{setup/3_setup_app.R}). Raster layer
#'   names must equal \code{Dict$nameVariable} for rows of type
#'   \code{"Climate"}.
#'
#' @param id,input,output,session Internal parameters for {shiny}.
#' @param cfg App configuration list from \code{load_config()}.
#'
#' @noRd
#'
#' @import shiny
#' @importFrom rlang .data
mod_7climate_ui <- function(id, cfg) {
  . <- NULL # suppress R CMD CHECK NOTE for magrittr pipe placeholder
  Dict <- cfg$Dict
  options <- cfg$options

  ns <- shiny::NS(id)

  # Climate rows only, grouped by Dict category. A named *list* (not a named
  # vector) is used so selectize.js keeps Dict row order within each optgroup
  # (see the same note in mod_4afeatures_ui()).
  climate_dict <- Dict %>%
    dplyr::filter(.data$type == "Climate") %>%
    dplyr::select("nameCommon", "nameVariable", "category")

  layer_choices <- climate_dict %>%
    dplyr::group_by(.data$category) %>%
    dplyr::group_split() %>%
    purrr::set_names(purrr::map_chr(., ~ as.character(.x$category[1]))) %>%
    purrr::map(
      # Keep a real newline in the label; the .climate-layer-select CSS
      # (shinyplanr.css) renders it as a line break.
      ~ as.list(stats::setNames(
        .x$nameVariable,
        fclimate_name_newline(.x$nameCommon)
      ))
    )

  direction <- as.numeric(options$direction %||% -1)

  # Polygon drawing is opt-in (options$climate_polygon); absent means FALSE.
  climate_polygon <- isTRUE(options$climate_polygon)

  shiny::tagList(
    shiny::div(
      style = "position: relative;",

      shinycssloaders::withSpinner(
        leaflet::leafletOutput(
          ns("leaflet_map"),
          height = "calc(100vh - 180px)"
        )
      ),

      # Top-left panel: layer selector + percentile slider.
      # left = "60px" clears the leaflet zoom control buttons.
      shiny::absolutePanel(
        id = ns("selectorPanel"),
        fixed = FALSE,
        draggable = TRUE,
        top = "10px",
        left = "60px",
        width = "280px",
        style = paste0(
          "background-color: rgba(255, 255, 255, 0.92); ",
          "padding: 10px; border-radius: 5px; z-index: 1000; ",
          "box-shadow: 0 1px 5px rgba(0,0,0,0.4);"
        ),
        shiny::h4(
          "Select Climate Layer",
          style = "margin-top: 0; margin-bottom: 8px;"
        ),
        shiny::div(
          class = "climate-layer-select",
          shiny::selectInput(
            inputId = ns("selectedLayer"),
            label = NULL,
            choices = layer_choices,
            multiple = FALSE,
            width = "100%"
          )
        ),
        shiny::sliderInput(
          inputId = ns("percentile"),
          label = fclimate_slider_label(10, direction),
          min = 0,
          max = 100,
          value = 10,
          step = 1,
          post = "%",
          width = "100%"
        ),
        shiny::hr(style = "margin: 6px 0;"),
        shiny::actionButton(
          inputId = ns("recalc"),
          label = "Recalculate for this area",
          icon = shiny::icon("refresh"),
          class = "btn-primary btn-sm",
          width = "100%"
        ),
        shiny::actionButton(
          inputId = ns("reset_area"),
          label = "Reset to full region",
          class = "btn-default btn-sm",
          width = "100%",
          style = "margin-top: 4px;"
        ),
        shiny::p(
          if (climate_polygon) {
            paste0(
              "Zoom the map, or draw a box or polygon, then press ",
              "Recalculate. A drawn shape takes priority over the visible map."
            )
          } else {
            "Zoom the map, then press Recalculate."
          },
          style = "font-size: 0.8em; color: #555; margin: 6px 0 0 0;"
        )
      ),

      # Top-right panel: layer information sidebar.
      shiny::absolutePanel(
        id = ns("infoPanel"),
        fixed = FALSE,
        draggable = TRUE,
        top = "10px",
        right = "10px",
        width = "260px",
        style = paste0(
          "background-color: rgba(255, 255, 255, 0.92); ",
          "padding: 10px; border-radius: 5px; ",
          "max-height: 600px; overflow-y: auto; z-index: 1000; ",
          "box-shadow: 0 1px 5px rgba(0,0,0,0.4);"
        ),
        shiny::uiOutput(ns("infoPanelContent"))
      )
    )
  )
}


#' 7climate Server Functions -- Regional Climate Information
#'
#' @param tab_visible A reactive that returns \code{TRUE} when the Climate
#'   Information tab is the active top-level navbar tab. Passed from
#'   \code{app_server.R}. Used to draw the layer on the first visit, because the
#'   map container has no size until the tab panel is shown.
#'
#' @noRd
mod_7climate_server <- function(id, cfg, tab_visible) {
  Dict <- cfg$Dict
  options <- cfg$options
  bndry <- cfg$bndry
  overlay <- cfg$overlay
  climate_regional <- cfg$climate_regional

  if (is.null(climate_regional)) {
    stop(
      "options$mod_7climate is TRUE but the config has no `climate_regional` ",
      "key. Complete the REGIONAL CLIMATE DATA section of ",
      "setup/2_setup_data.R, then re-run setup/3_setup_app.R.",
      call. = FALSE
    )
  }

  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns

    # The raster was packed with terra::wrap() at setup time so it could be
    # saved in the config RDS; unwrap it once here. It is stored in standard
    # EPSG:4326 (-180..180) and is NOT shifted: leaflet repeats image overlays
    # across world copies, so it displays correctly on either side of the
    # dateline (see setup/2_setup_data.R).
    regional_rast <- terra::unwrap(climate_regional$raster)

    # The regional polygon is shifted to 0-360 when options$antimeridian is
    # TRUE, exactly like bndry/overlay below, so the outline and the map view
    # sit on the same side of the dateline as the planning units. The raw
    # polygon is stored in -180..180 (split at the dateline), and fitBounds()
    # on that would frame the whole world instead of the region.
    regional_poly <- fprep_wgs84(
      climate_regional$polygon,
      options$antimeridian
    )

    # Direction: 1 = high values are refugia, -1 = low values are refugia.
    direction <- as.numeric(options$direction %||% -1)

    # Polygon drawing is opt-in (options$climate_polygon); absent means FALSE.
    climate_polygon <- isTRUE(options$climate_polygon)

    # Planning-area boundary and coast overlay, prepared once for leaflet
    # (same helpers as the other interactive modules).
    bndry_wgs84 <- fprep_wgs84(bndry, options$antimeridian)
    coast_overlay_wgs84 <- if (
      isTRUE(options$show_coast_overlay) &&
        inherits(overlay, "sf") &&
        nrow(overlay) > 0
    ) {
      sf::st_make_valid(fprep_wgs84(overlay, options$antimeridian))
    } else {
      NULL
    }

    # Solid colour for the refugia overlay and the swatch in the legend. Black
    # so it stands out against the diverging (blue-white-red) climate palette.
    overlay_colour <- "#000000"

    bbox <- sf::st_bbox(regional_poly)

    # Local state: the debounced slider value drives the overlay so dragging
    # does not re-mask the raster on every pixel. `drawn_sf` is the shape the
    # user has drawn (map space, may be NULL); `area_sf` is the area applied by
    # the last Recalculate press (NULL = the full regional raster). Neither
    # changes the map until the Recalculate button is pressed.
    local_rv <- shiny::reactiveValues(pct = 10, drawn_sf = NULL, area_sf = NULL)

    shiny::observeEvent(
      shiny::debounce(shiny::reactive(input$percentile), 250)(),
      {
        local_rv$pct <- input$percentile
      },
      ignoreNULL = TRUE
    )

    # Keep the slider label in step with the direction-aware wording.
    shiny::observeEvent(
      input$percentile,
      {
        shiny::updateSliderInput(
          session,
          "percentile",
          label = fclimate_slider_label(input$percentile, direction)
        )
      },
      ignoreNULL = TRUE
    )

    render_layer <- function(sel, pct) {
      if (is.null(sel) || sel == "" || !sel %in% names(regional_rast)) {
        return()
      }

      layer <- regional_rast[[sel]]
      vals <- terra::values(layer, mat = FALSE)
      if (all(is.na(vals))) {
        return()
      }

      # Diverging palette centred on zero: a symmetric domain puts white at 0.
      # reverse = TRUE makes negative values blue and positive values red.
      # shortcut: assumes zero is meaningful for every climate layer (true for
      # anomaly / trend layers); revisit for absolute-value layers.
      lim <- max(abs(vals), na.rm = TRUE)
      if (lim == 0) {
        lim <- 1 # all-zero layer: avoid a zero-width domain
      }
      pal <- leaflet::colorNumeric(
        palette = "RdBu",
        domain = c(-lim, lim),
        reverse = TRUE,
        na.color = "transparent"
      )

      layer_info <- Dict %>%
        dplyr::filter(.data$nameVariable == sel, .data$type == "Climate")

      proxy <- leaflet::leafletProxy("leaflet_map", session = session) %>%
        leaflet::clearImages() %>%
        leaflet::clearShapes() %>%
        leaflet::clearControls() %>%
        # maxBytes is raised from leaflet's 4 MB default so a regional raster
        # is not visibly coarsened before display.
        leaflet::addRasterImage(
          layer,
          colors = pal,
          opacity = 0.7,
          project = TRUE,
          maxBytes = 16 * 1024 * 1024,
          group = "climate_layer"
        )

      # Refugia overlay: best x% of cells in one solid colour. The palette and
      # legend above stay tied to the whole regional raster; only the
      # percentile (and so the overlay) is limited to the selected area.
      area <- shiny::isolate(local_rv$area_sf)
      mask <- fclimate_percentile_mask(
        layer,
        pct,
        direction,
        area = if (is.null(area)) {
          NULL
        } else {
          fclimate_area_to_raster_crs(area, options$antimeridian)
        }
      )
      if (pct > 0 && !all(is.na(terra::values(mask, mat = FALSE)))) {
        proxy <- proxy %>%
          leaflet::addRasterImage(
            mask,
            colors = overlay_colour,
            opacity = 1,
            project = TRUE,
            maxBytes = 16 * 1024 * 1024,
            group = "climate_overlay"
          )
      }

      # Regional polygon (dashed) and planning-area boundary (solid), no fill
      # so the raster stays visible beneath.
      proxy <- proxy %>%
        leaflet::addPolygons(
          data = regional_poly,
          fill = FALSE,
          color = "black",
          weight = 2,
          dashArray = "6 4",
          group = "regional_outline"
        ) %>%
        leaflet::addPolygons(
          data = bndry_wgs84,
          fill = FALSE,
          color = "black",
          weight = 2,
          group = "planning_outline"
        )

      # Outline of the area the percentile was calculated for (only when it
      # differs from the full region).
      if (!is.null(area)) {
        proxy <- proxy %>%
          leaflet::addPolygons(
            data = sf::st_sf(geometry = area),
            fill = FALSE,
            color = "#d7301f",
            weight = 3,
            group = "area_outline"
          )
      }

      proxy <- fadd_colourbar_side_title(
        proxy,
        pal = pal,
        domain = c(-lim, lim),
        title = if (nrow(layer_info) > 0) {
          layer_info$nameCommon[1]
        } else {
          sel
        }
      )

      if (pct > 0) {
        proxy <- proxy %>%
          leaflet::addLegend(
            position = "bottomleft",
            colors = overlay_colour,
            labels = paste0(
              fclimate_slider_label(pct, direction),
              if (is.null(area)) "" else " (selected area)"
            ),
            opacity = 1
          )
      }

      fadd_coast_overlay(proxy, coast_overlay_wgs84, options)

      output$infoPanelContent <- shiny::renderUI({
        if (nrow(layer_info) == 0) {
          return(NULL)
        }
        just <- layer_info$justification[1]
        units <- if ("units" %in% names(layer_info)) {
          layer_info$units[1]
        } else {
          NA_character_
        }

        content <- shiny::tagList(
          shiny::h4(
            fclimate_name_html(layer_info$nameCommon[1]),
            style = "margin-top: 0;"
          ),
          shiny::p(
            shiny::strong("Category: "),
            as.character(layer_info$category[1]),
            style = "margin-bottom: 4px;"
          )
        )

        if (!is.na(units) && nchar(trimws(units)) > 0) {
          content <- shiny::tagList(
            content,
            shiny::p(
              shiny::strong("Units: "),
              units,
              style = "margin-bottom: 4px;"
            )
          )
        }

        content <- shiny::tagList(
          content,
          shiny::p(
            shiny::strong("Highlighted: "),
            fclimate_slider_label(pct, direction),
            if (is.null(area)) {
              " (black), calculated across the whole region shown."
            } else {
              " (black), calculated within the selected area (red outline)."
            },
            style = "margin-bottom: 4px;"
          )
        )

        if (!is.na(just) && nchar(trimws(just)) > 0) {
          content <- shiny::tagList(
            content,
            shiny::hr(style = "margin: 8px 0;"),
            shiny::h5("Justification", style = "margin-bottom: 4px;"),
            shiny::p(just, style = "color: #333; font-size: 0.9em;")
          )
        }

        content
      })
    }

    # --- Base map (rendered once) --------------------------------------------
    output$leaflet_map <- leaflet::renderLeaflet({
      # Finer zoom steps so the user can frame the area to recalculate for.
      map <- leaflet::leaflet(
        options = leaflet::leafletOptions(
          zoomSnap = 0.25,
          zoomDelta = 0.5,
          wheelPxPerZoomLevel = 120
        )
      ) %>%
        leaflet::addProviderTiles(
          options$leaflet_provider %||% "Esri.WorldGrayCanvas"
        ) %>%
        leaflet::fitBounds(
          lng1 = as.numeric(bbox["xmin"]),
          lat1 = as.numeric(bbox["ymin"]),
          lng2 = as.numeric(bbox["xmax"]),
          lat2 = as.numeric(bbox["ymax"])
        )

      # Drawing (rectangle, polygon and the delete bin) is opt-in via
      # options$climate_polygon; without it the map is zoom-only.
      if (!climate_polygon) {
        return(map)
      }

      map %>%
        # Draw toolbar: rectangle and polygon only, one shape at a time. Drawing
        # only stores the shape; the Recalculate button applies it.
        leaflet.extras::addDrawToolbar(
          targetGroup = "drawn_area",
          position = "topleft",
          polylineOptions = FALSE,
          circleOptions = FALSE,
          markerOptions = FALSE,
          circleMarkerOptions = FALSE,
          rectangleOptions = leaflet.extras::drawRectangleOptions(
            shapeOptions = leaflet.extras::drawShapeOptions(
              color = "#d7301f",
              fillOpacity = 0.05
            )
          ),
          polygonOptions = leaflet.extras::drawPolygonOptions(
            shapeOptions = leaflet.extras::drawShapeOptions(
              color = "#d7301f",
              fillOpacity = 0.05
            )
          ),
          editOptions = leaflet.extras::editToolbarOptions(edit = FALSE),
          singleFeature = TRUE
        ) %>%
        # Make the bin delete the drawn shape straight away. Leaflet.draw's
        # delete tool otherwise opens a Save / Cancel / Clear All sub-menu, and
        # leaflet.extras has no R option to remove it. On click we let the plugin
        # enter delete mode (so its handler exists), then run the same
        # removeAllLayers() that "Clear All" runs, which fires draw:deleted and
        # so reaches input$<map>_draw_deleted_features as before.
        # shortcut: relies on Leaflet.draw internals (the delete-mode handler's
        # removeAllLayers()); revisit if leaflet.extras upgrades Leaflet.draw.
        htmlwidgets::onRender(
          "function(el, x) {
            var map = this;
            var bin = el.querySelector('.leaflet-draw-edit-remove');
            if (!bin) return;
            bin.addEventListener('click', function() {
              setTimeout(function() {
                var tb = map.drawToolbar && map.drawToolbar._toolbars &&
                  map.drawToolbar._toolbars.edit;
                var mode = tb && tb._activeMode;
                if (mode && mode.handler && mode.handler.removeAllLayers) {
                  mode.handler.removeAllLayers();
                  mode.handler.disable();
                }
              }, 0);
            });
          }"
        )
    })

    # --- Tab-visibility observer ---------------------------------------------
    # The map container has no size until the tab is shown, so the first draw
    # is deferred to the first visit. shinyjs::delay(0) lets the browser size
    # the container before the raster arrives.
    shiny::observeEvent(
      tab_visible(),
      {
        if (!isTRUE(tab_visible())) {
          return()
        }
        shinyjs::delay(
          0,
          render_layer(
            shiny::isolate(input$selectedLayer),
            shiny::isolate(local_rv$pct)
          )
        )
      },
      ignoreInit = FALSE,
      ignoreNULL = TRUE
    )

    # --- Layer / percentile change observers ---------------------------------
    shiny::observeEvent(
      input$selectedLayer,
      {
        shinyjs::delay(0, render_layer(input$selectedLayer, local_rv$pct))
      },
      ignoreInit = TRUE,
      ignoreNULL = TRUE
    )

    shiny::observeEvent(
      local_rv$pct,
      {
        shinyjs::delay(0, render_layer(input$selectedLayer, local_rv$pct))
      },
      ignoreInit = TRUE,
      ignoreNULL = TRUE
    )

    # --- Area of interest ----------------------------------------------------
    # Drawing a shape only stores it (leaflet.extras allows a single feature).
    shiny::observeEvent(
      input$leaflet_map_draw_new_feature,
      {
        local_rv$drawn_sf <- fclimate_draw_to_sf(
          input$leaflet_map_draw_new_feature
        )
      },
      ignoreNULL = TRUE
    )

    shiny::observeEvent(
      input$leaflet_map_draw_deleted_features,
      {
        local_rv$drawn_sf <- NULL
      },
      ignoreNULL = TRUE
    )

    # Recalculate: the drawn shape if there is one, otherwise the visible map,
    # always clipped to the regional polygon.
    shiny::observeEvent(input$recalc, {
      area <- fclimate_resolve_area(
        drawn_sf = local_rv$drawn_sf,
        bounds_sf = fclimate_bounds_to_sf(input$leaflet_map_bounds),
        regional_poly = regional_poly,
        antimeridian = options$antimeridian
      )
      if (is.null(area)) {
        shiny::showNotification(
          paste0(
            "The selected area does not overlap the regional data. ",
            "Zoom to, or draw within, the dashed region outline."
          ),
          type = "warning"
        )
        return()
      }
      local_rv$area_sf <- area
      shinyjs::delay(0, render_layer(input$selectedLayer, local_rv$pct))
    })

    shiny::observeEvent(input$reset_area, {
      local_rv$drawn_sf <- NULL
      local_rv$area_sf <- NULL
      leaflet::leafletProxy("leaflet_map", session = session) %>%
        leaflet::clearGroup("drawn_area")
      shinyjs::delay(0, render_layer(input$selectedLayer, local_rv$pct))
    })
  }) # end moduleServer
} # end mod_7climate_server

## To be copied in the UI
# mod_7climate_ui("7climate_ui_1", cfg)

## To be copied in the server
# mod_7climate_server("7climate_ui_1", cfg, tab_visible)
