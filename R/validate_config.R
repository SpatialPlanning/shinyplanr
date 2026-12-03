#' Validate a shinyplanr feature dictionary (Dict_Feature.csv)
#'
#' Runs structural checks on the raw (unfiltered) feature dictionary read from
#' \code{Dict_Feature.csv} in \code{setup/3_setup_app.R}, \strong{before} the
#' \code{includeApp} filter is applied.  Call this immediately after
#' \code{readr::read_csv()} and before \code{dplyr::filter(includeApp)}.
#'
#' Catching problems here -- before the data is loaded -- gives the deployer
#' the clearest possible error messages, because the issue is in the CSV they
#' just edited rather than buried inside a spatial data pipeline.
#'
#' @section Checks performed:
#' \itemize{
#'   \item All required columns are present in \code{Dict}.
#'   \item \code{includeApp} and \code{includeJust} columns are logical
#'     (\code{TRUE}/\code{FALSE}), not character or integer.  A common mistake
#'     is editing the CSV in Excel, which can convert \code{TRUE} to \code{1}
#'     or \code{"TRUE"} (character), causing \code{dplyr::filter(includeApp)}
#'     to silently drop all rows.
#'   \item All values in the \code{type} column are from the known set
#'     (\code{"Feature"}, \code{"Cost"}, \code{"LockIn"}, \code{"LockOut"},
#'     \code{"Bioregion"}, \code{"EcosystemServices"}, \code{"Justification"}).
#'     A typo like \code{"feature"} (lowercase) silently excludes a row from
#'     all app processing.
#'   \item \code{nameVariable} is unique within each \code{type}.  Duplicates
#'     cause silent bugs in \code{prioritizr} (duplicate feature columns) and
#'     duplicate slider input IDs in the Shiny UI.  Note: the same
#'     \code{nameVariable} may legitimately appear in both \code{"LockIn"} and
#'     \code{"LockOut"} rows (e.g. MPAs) -- uniqueness is only enforced within
#'     each type.
#'   \item \code{nameVariable} is unique across all \strong{active}
#'     (\code{includeApp == TRUE}) rows of the prioritizr feature types
#'     (\code{"Feature"}, \code{"SilentFeature"}, \code{"Bioregion"}).
#'     \code{prioritizr} requires every feature column name to be globally
#'     unique; a \code{nameVariable} that appears in both \code{"Feature"} and
#'     \code{"SilentFeature"} rows will crash the solver with
#'     \code{"feature_names must not contain duplicate values"}.
#'   \item \code{categoryID} is constant within each \code{category}.
#'     \code{categoryID} is a category-level attribute (like \code{category}
#'     itself) and must not vary row-to-row within the same category. A typo
#'     on a single row is otherwise silently ignored wherever
#'     \code{dplyr::first(categoryID)} is used per category (e.g. master
#'     category sliders, bioregion display columns), producing confusing
#'     mismatches rather than an error.
#'   \item If present, \code{categoryOrder} is numeric and constant within
#'     each \code{category}, for the same reason as \code{categoryID} above.
#'     \code{categoryOrder} is an optional column that controls the display
#'     order of categories in the sidebar and dropdowns (see
#'     \code{vignette("ac-setting-up")}); when absent, categories fall back to
#'     alphabetical-by-\code{categoryID} ordering.
#'   \item At least one row has \code{includeApp == TRUE} and
#'     \code{type == "Feature"}.  An app with no active features cannot run a
#'     prioritisation.
#'   \item All rows with \code{includeApp == TRUE} and
#'     \code{type == "Feature"} have \code{targetMin}, \code{targetMax}, and
#'     \code{targetInitial} values in the 0--100 range.  Out-of-range values
#'     cause \code{prioritizr} to error at solve time.
#'   \item Within each active \code{SilentFeature} category, all rows share
#'     identical \code{targetMin}, \code{targetMax}, and \code{targetInitial}
#'     values.  Because the UI shows only one slider per category, differing
#'     per-row values would be silently ignored -- the slider can only hold
#'     one value.
#' }
#'
#' @param Dict A data frame.  The raw (unfiltered) feature dictionary, typically
#'   the direct output of
#'   \code{readr::read_csv(file.path(setup_dir, "Dict_Feature.csv"))}.
#' @param strict Logical.  If \code{TRUE} (default), stops immediately with a
#'   clear, actionable error message on the first failed check.  If
#'   \code{FALSE}, all checks are run and a summary report is returned
#'   invisibly; \code{warning()} is called for each failure.
#'
#' @return When \code{strict = FALSE}, invisibly returns a named list of
#'   logical values (\code{TRUE} = passed, \code{FALSE} = failed) for each
#'   check.  When \code{strict = TRUE}, returns \code{invisible(TRUE)} if all
#'   checks pass.
#'
#' @examples
#' \dontrun{
#' # In setup/3_setup_app.R, immediately after reading the CSV:
#' Dict_raw <- readr::read_csv(file.path(setup_dir, "Dict_Feature.csv"))
#' shinyplanr::validate_dict(Dict_raw)
#'
#' Dict <- Dict_raw |>
#'   dplyr::filter(includeApp) |>
#'   dplyr::arrange(type, categoryID, nameCommon)
#' }
#'
#' @export
validate_dict <- function(Dict, strict = TRUE) {
  stopifnot(is.data.frame(Dict))

  results <- list()
  messages <- character(0)

  # Helper: record a check result (mirrors the pattern in validate_shinyplanr_data)
  .check <- function(name, passed, msg = NULL) {
    results[[name]] <<- passed
    if (!passed) {
      full_msg <- if (is.null(msg)) {
        name
      } else {
        paste0("[Dict check '", name, "'] ", msg)
      }
      messages <<- c(messages, full_msg)
      if (isTRUE(strict)) {
        stop(
          "validate_dict() failed check '",
          name,
          "'.\n\n",
          full_msg,
          "\n\n",
          "Fix Dict_Feature.csv and re-run setup/3_setup_app.R.",
          call. = FALSE
        )
      }
    }
    invisible(passed)
  }

  # Known valid type values -- update this vector if new types are added to the app.
  # "Climate" rows hold metric columns (e.g. SST trend) used to populate the
  # climate-smart dropdown in mod_2scenario and mod_3compare. They are not
  # features and have no targets, but their nameVariable must exist in raw_sf.
  # "SilentFeature" rows are individual layers whose targets are set at the
  # category level via a single slider; individual layers are never shown in the UI.
  .known_types <- c(
    "Feature",
    "SilentFeature",
    "Cost",
    "LockIn",
    "LockOut",
    "Bioregion",
    "EcosystemServices",
    "Justification",
    "Climate"
  )

  # ---------------------------------------------------------------------------
  # Check 1: Required columns are present
  # ---------------------------------------------------------------------------
  required_cols <- c(
    "nameCommon",
    "nameVariable",
    "category",
    "categoryID",
    "type",
    "targetInitial",
    "targetMin",
    "targetMax",
    "includeApp",
    "includeJust",
    "justification"
  )

  missing_cols <- setdiff(required_cols, names(Dict))
  .check(
    "Dict_required_columns",
    length(missing_cols) == 0,
    if (length(missing_cols) > 0) {
      paste0(
        "Dict_Feature.csv is missing required column(s): ",
        paste(missing_cols, collapse = ", "),
        ".\n",
        "  Expected columns: ",
        paste(required_cols, collapse = ", "),
        ".\n",
        "  Check that the CSV has not been accidentally edited to remove a ",
        "column header."
      )
    }
  )

  # Guard: remaining checks require the required columns to be present.
  # In strict mode we have already stopped above; in non-strict mode we skip
  # the remaining checks because they would produce misleading errors.
  if (!isTRUE(results[["Dict_required_columns"]])) {
    message(
      "validate_dict(): skipping remaining checks because required columns ",
      "are missing."
    )
    return(invisible(as.list(results)))
  }

  # ---------------------------------------------------------------------------
  # Check 2: includeApp and includeJust are logical
  # ---------------------------------------------------------------------------
  include_app_ok <- is.logical(Dict$includeApp)
  include_just_ok <- is.logical(Dict$includeJust)

  .check(
    "includeApp_is_logical",
    include_app_ok,
    paste0(
      "The 'includeApp' column in Dict_Feature.csv must contain TRUE or FALSE ",
      "(logical), but found class: ",
      class(Dict$includeApp)[1],
      ".\n",
      "  This commonly happens when the CSV is opened and saved in Excel, ",
      "which converts TRUE/FALSE to 1/0 or the text \"TRUE\"/\"FALSE\".\n",
      "  Fix: open Dict_Feature.csv in a plain text editor and ensure the ",
      "column contains only TRUE or FALSE (no quotes, no 1/0)."
    )
  )

  .check(
    "includeJust_is_logical",
    include_just_ok,
    paste0(
      "The 'includeJust' column in Dict_Feature.csv must contain TRUE or FALSE ",
      "(logical), but found class: ",
      class(Dict$includeJust)[1],
      ".\n",
      "  Fix: open Dict_Feature.csv in a plain text editor and ensure the ",
      "column contains only TRUE or FALSE (no quotes, no 1/0)."
    )
  )

  # ---------------------------------------------------------------------------
  # Check 3: All type values are from the known set
  # ---------------------------------------------------------------------------
  unknown_types <- setdiff(unique(Dict$type), .known_types)
  .check(
    "Dict_type_values_known",
    length(unknown_types) == 0,
    if (length(unknown_types) > 0) {
      paste0(
        "Dict_Feature.csv contains unknown value(s) in the 'type' column: ",
        paste(paste0('"', unknown_types, '"'), collapse = ", "),
        ".\n",
        "  Valid types are: ",
        paste(paste0('"', .known_types, '"'), collapse = ", "),
        ".\n",
        "  A typo (e.g. \"feature\" instead of \"Feature\") will silently ",
        "exclude that row from all app processing, including sliders, targets, ",
        "and constraints.\n",
        "  Affected nameVariable(s): ",
        paste(Dict$nameVariable[!Dict$type %in% .known_types], collapse = ", ")
      )
    }
  )

  # ---------------------------------------------------------------------------
  # Check 4: nameVariable is unique within each type (active rows only)
  # ---------------------------------------------------------------------------
  # Only active rows (includeApp == TRUE) can cause duplicate slider input IDs
  # in the Shiny UI or silent errors in prioritizr. Inactive rows are filtered
  # out before the app runs, so duplicates among them are harmless.
  # Skip this check if includeApp is not logical (Check 2 would have caught it).
  if (isTRUE(results[["includeApp_is_logical"]])) {
    dup_check <- Dict |>
      dplyr::filter(.data$includeApp) |>
      dplyr::group_by(.data$type, .data$nameVariable) |>
      dplyr::summarise(n = dplyr::n(), .groups = "drop") |>
      dplyr::filter(.data$n > 1)

    .check(
      "nameVariable_unique_within_type",
      nrow(dup_check) == 0,
      if (nrow(dup_check) > 0) {
        paste0(
          nrow(dup_check),
          " nameVariable value(s) appear more than once within ",
          "the same type among active (includeApp == TRUE) rows in Dict_Feature.csv:\n",
          paste(
            sprintf(
              "  type='%s', nameVariable='%s' (%d times)",
              dup_check$type,
              dup_check$nameVariable,
              dup_check$n
            ),
            collapse = "\n"
          ),
          "\n",
          "  Duplicate nameVariable values within a type cause duplicate slider ",
          "input IDs in the Shiny UI and silent errors in prioritizr.\n",
          "  Note: the same nameVariable CAN appear in both 'LockIn' and ",
          "'LockOut' rows (e.g. MPAs) -- duplicates are only checked within ",
          "each type.\n",
          "  If one of the duplicate rows is intentionally excluded, set ",
          "includeApp = FALSE on it to suppress this check."
        )
      }
    )
  }

  # ---------------------------------------------------------------------------
  # Check 4b: nameVariable is unique across all active prioritizr feature types
  # ---------------------------------------------------------------------------
  # prioritizr requires that every feature column name is unique across the
  # entire problem. Feature, SilentFeature, and Bioregion rows all become
  # individual feature columns in the prioritizr problem object. If the same
  # nameVariable appears in two of these types (e.g. a species listed as both
  # a Feature and a SilentFeature), prioritizr will error with:
  #   "feature_names must not contain duplicate values"
  # Only active rows (includeApp == TRUE) are checked because inactive rows
  # are filtered out before the solver runs.
  if (isTRUE(results[["includeApp_is_logical"]])) {
    .prioritizr_feature_types <- c("Feature", "SilentFeature", "Bioregion")

    active_feature_rows <- Dict |>
      dplyr::filter(
        .data$includeApp,
        .data$type %in% .prioritizr_feature_types
      )

    if (nrow(active_feature_rows) > 0) {
      cross_type_dups <- active_feature_rows |>
        dplyr::group_by(.data$nameVariable) |>
        dplyr::summarise(
          n_types = dplyr::n_distinct(.data$type),
          types = paste(sort(unique(.data$type)), collapse = " + "),
          .groups = "drop"
        ) |>
        dplyr::filter(.data$n_types > 1)

      .check(
        "nameVariable_unique_across_feature_types",
        nrow(cross_type_dups) == 0,
        if (nrow(cross_type_dups) > 0) {
          paste0(
            nrow(cross_type_dups),
            " nameVariable value(s) appear as active rows ",
            "in more than one prioritizr feature type (Feature, SilentFeature, ",
            "Bioregion) in Dict_Feature.csv:\n",
            paste(
              sprintf(
                "  nameVariable='%s'  (types: %s)",
                cross_type_dups$nameVariable,
                cross_type_dups$types
              ),
              collapse = "\n"
            ),
            "\n",
            "  prioritizr requires all feature column names to be unique across ",
            "the entire problem. A nameVariable that appears in both Feature and ",
            "SilentFeature (or Bioregion) rows will cause the solver to crash ",
            "with 'feature_names must not contain duplicate values'.\n",
            "  Fix: set includeApp = FALSE for the duplicate row(s) in one of ",
            "the types, or rename the nameVariable so each column is unique."
          )
        }
      )
    }
  }

  # ---------------------------------------------------------------------------
  # Check 5: categoryID is constant (and non-blank) within each type+category
  # ---------------------------------------------------------------------------
  # categoryID is a category-level attribute -- like `category` itself -- and
  # must be identical across every active row that shares the same
  # (type, category). Scoped to (type, category) rather than category alone
  # because the same category label is occasionally reused across types (e.g.
  # "Protected Areas" as both LockIn and LockOut for MPAs), and those are
  # legitimately independent category identities.
  #
  # Only active rows (includeApp == TRUE) are checked: inactive rows are
  # filtered out before the app runs, so a bad categoryID on an inactive row
  # cannot affect sliders or bioregion display columns at runtime.
  #
  # Blank values ("" after CSV parsing, or NA) count as a violation here: a
  # category with an unset categoryID on some rows previously worked only
  # by accident (dplyr::first() picking whichever row happened to have it
  # set), silently breaking master-category sliders and bioregion display
  # columns for any other row order.
  if (isTRUE(results[["includeApp_is_logical"]])) {
    categoryID_check <- Dict |>
      dplyr::filter(.data$includeApp) |>
      dplyr::mutate(
        .categoryID_norm = dplyr::na_if(
          trimws(as.character(.data$categoryID)),
          ""
        )
      ) |>
      dplyr::group_by(.data$type, .data$category) |>
      dplyr::summarise(
        n_distinct_ids = dplyr::n_distinct(
          .data$.categoryID_norm,
          na.rm = FALSE
        ),
        any_blank = anyNA(.data$.categoryID_norm),
        .groups = "drop"
      ) |>
      dplyr::filter(.data$n_distinct_ids > 1 | .data$any_blank)

    .check(
      "categoryID_consistent_within_category",
      nrow(categoryID_check) == 0,
      if (nrow(categoryID_check) > 0) {
        paste0(
          nrow(categoryID_check),
          " (type, category) group(s) in Dict_Feature.csv ",
          "have an inconsistent or blank 'categoryID' among active rows:\n",
          paste(
            sprintf(
              "  type='%s', category='%s'",
              categoryID_check$type,
              categoryID_check$category
            ),
            collapse = "\n"
          ),
          "\n",
          "  categoryID is a category-level attribute: every active row sharing ",
          "the same type and category must have the SAME non-blank categoryID ",
          "value.\n",
          "  A missing or inconsistent categoryID is silently ignored by ",
          "dplyr::first() wherever a per-category value is needed (e.g. master ",
          "category sliders, bioregion display columns), producing confusing ",
          "results that depend on row order rather than raising an error.\n",
          "  Fix: set the same categoryID on every active row for each affected ",
          "category in Dict_Feature.csv."
        )
      }
    )
  }

  # ---------------------------------------------------------------------------
  # Check 6: categoryOrder (if present) is numeric and constant within
  # each type+category (active rows only)
  # ---------------------------------------------------------------------------
  # categoryOrder is an optional column (see vignette("ac-setting-up")) that
  # controls the display order of categories in the sidebar and dropdowns.
  # When present it must follow the same category-level-attribute rule as
  # categoryID: one consistent value per (type, category), and it must be
  # coercible to numeric (arrange() on a non-numeric column would sort
  # lexicographically, e.g. "10" before "2", which is almost never intended).
  # Only active rows are checked for the same reason as check 5.
  if (
    "categoryOrder" %in%
      names(Dict) &&
      isTRUE(results[["includeApp_is_logical"]])
  ) {
    categoryOrder_check <- Dict |>
      dplyr::filter(.data$includeApp) |>
      dplyr::mutate(
        .categoryOrder_num = suppressWarnings(as.numeric(.data$categoryOrder))
      ) |>
      dplyr::group_by(.data$type, .data$category) |>
      dplyr::summarise(
        n_distinct_vals = dplyr::n_distinct(
          .data$.categoryOrder_num,
          na.rm = FALSE
        ),
        any_non_numeric = any(
          !is.na(.data$categoryOrder) & is.na(.data$.categoryOrder_num)
        ),
        .groups = "drop"
      ) |>
      dplyr::filter(.data$n_distinct_vals > 1 | .data$any_non_numeric)

    .check(
      "categoryOrder_valid",
      nrow(categoryOrder_check) == 0,
      if (nrow(categoryOrder_check) > 0) {
        paste0(
          nrow(categoryOrder_check),
          " (type, category) group(s) in ",
          "Dict_Feature.csv have an invalid 'categoryOrder' among active rows:\n",
          paste(
            sprintf(
              "  type='%s', category='%s'",
              categoryOrder_check$type,
              categoryOrder_check$category
            ),
            collapse = "\n"
          ),
          "\n",
          "  categoryOrder must be numeric and identical across every active row ",
          "sharing the same type and category.\n",
          "  Fix: ensure categoryOrder contains only numeric values, and set ",
          "the same value on every active row for each affected category in ",
          "Dict_Feature.csv."
        )
      }
    )
  }

  # ---------------------------------------------------------------------------
  # Check 7: At least one active Feature or SilentFeature row exists
  # ---------------------------------------------------------------------------
  # Only meaningful when includeApp is logical; skip if Check 2 failed.
  if (isTRUE(results[["includeApp_is_logical"]])) {
    n_active_features <- sum(
      Dict$includeApp & Dict$type %in% c("Feature", "SilentFeature"),
      na.rm = TRUE
    )
    .check(
      "at_least_one_active_feature",
      n_active_features >= 1,
      paste0(
        "Dict_Feature.csv has no rows with type == \"Feature\" or ",
        "\"SilentFeature\" AND includeApp == TRUE.\n",
        "  The app cannot run a prioritisation without at least one active ",
        "feature.\n",
        "  Fix: set includeApp = TRUE for at least one Feature or SilentFeature ",
        "row in Dict_Feature.csv."
      )
    )
  }

  # ---------------------------------------------------------------------------
  # Check 8: Active Feature and SilentFeature rows have target values in 0-100 range
  # ---------------------------------------------------------------------------
  # Only meaningful when includeApp is logical; skip if Check 2 failed.
  if (isTRUE(results[["includeApp_is_logical"]])) {
    active_features <- Dict |>
      dplyr::filter(
        .data$includeApp,
        .data$type %in% c("Feature", "SilentFeature")
      ) |>
      dplyr::select(
        "nameVariable",
        "type",
        "targetMin",
        "targetMax",
        "targetInitial"
      )

    if (nrow(active_features) > 0) {
      out_of_range <- active_features |>
        dplyr::filter(
          (!is.na(.data$targetMin) &
            (.data$targetMin < 0 | .data$targetMin > 100)) |
            (!is.na(.data$targetMax) &
              (.data$targetMax < 0 | .data$targetMax > 100)) |
            (!is.na(.data$targetInitial) &
              (.data$targetInitial < 0 | .data$targetInitial > 100))
        ) |>
        dplyr::pull("nameVariable")

      .check(
        "active_feature_targets_in_range",
        length(out_of_range) == 0,
        if (length(out_of_range) > 0) {
          paste0(
            length(out_of_range),
            " active Feature/SilentFeature row(s) in Dict_Feature.csv ",
            "have target values outside the 0-100 range:\n",
            "  ",
            paste(out_of_range, collapse = ", "),
            "\n",
            "  targetMin, targetMax, and targetInitial must all be between 0 ",
            "and 100 (inclusive).\n",
            "  These values are used as percentage targets in the ",
            "prioritisation slider UI."
          )
        }
      )
    }
  }

  # ---------------------------------------------------------------------------
  # Check 9: Within each active SilentFeature category, targets are identical
  # ---------------------------------------------------------------------------
  # The UI renders ONE slider per SilentFeature category (keyed on categoryID).
  # That slider has a single min, max, and initial value.  If rows within the
  # same category carry different target values in the CSV, the slider can only
  # honour one of them -- the others are silently ignored.  Catching this here
  # prevents a confusing mismatch between what the CSV says and what the app
  # actually applies.
  #
  # Only active rows (includeApp == TRUE) are checked: inactive rows may carry
  # placeholder values and are never used by the slider system.
  if (isTRUE(results[["includeApp_is_logical"]])) {
    silent_active <- Dict |>
      dplyr::filter(.data$includeApp, .data$type == "SilentFeature")

    if (nrow(silent_active) > 0) {
      silent_target_check <- silent_active |>
        dplyr::group_by(.data$categoryID) |>
        dplyr::summarise(
          n_min = dplyr::n_distinct(.data$targetMin, na.rm = FALSE),
          n_max = dplyr::n_distinct(.data$targetMax, na.rm = FALSE),
          n_initial = dplyr::n_distinct(.data$targetInitial, na.rm = FALSE),
          .groups = "drop"
        ) |>
        dplyr::filter(.data$n_min > 1 | .data$n_max > 1 | .data$n_initial > 1)

      .check(
        "silentfeature_targets_identical_within_category",
        nrow(silent_target_check) == 0,
        if (nrow(silent_target_check) > 0) {
          paste0(
            nrow(silent_target_check),
            " SilentFeature category/ies have ",
            "inconsistent target values across their rows:\n",
            paste(
              sprintf("  categoryID='%s'", silent_target_check$categoryID),
              collapse = "\n"
            ),
            "\n",
            "  The UI shows ONE slider per SilentFeature category, so all rows ",
            "in a category must share the same targetMin, targetMax, and ",
            "targetInitial.\n",
            "  Fix: set identical target values on every active row for each ",
            "affected category in Dict_Feature.csv."
          )
        }
      )
    }
  }

  # ---------------------------------------------------------------------------
  # Summary
  # ---------------------------------------------------------------------------
  n_checks <- length(results)
  n_passed <- sum(unlist(results))
  n_failed <- n_checks - n_passed

  if (n_failed == 0) {
    message(
      "validate_dict(): all ",
      n_checks,
      " checks passed. ",
      "Dict_Feature.csv is valid."
    )
  } else {
    for (msg in messages) {
      warning(msg, call. = FALSE)
    }
    message(
      "validate_dict(): ",
      n_failed,
      " of ",
      n_checks,
      " check(s) failed (see warnings above)."
    )
  }

  invisible(if (strict) TRUE else as.list(results))
}


#' Validate a shinyplanr deployment configuration before saving
#'
#' Runs a comprehensive set of checks on a config list produced by
#' \code{setup-app.R} before it is saved to
#' \code{config/shinyplanr_config.rds}. This function is intended to be
#' called at the end of the deployer's \code{setup-app.R} script, immediately
#' before \code{saveRDS()}, to catch data problems early rather than at
#' runtime.
#'
#' @section Checks performed:
#' \itemize{
#'   \item \code{Dict} contains all required columns.
#'   \item All \code{Dict$nameVariable} values for Feature/Cost/LockIn/LockOut
#'     types are present as columns in \code{raw_sf}.
#'   \item \code{raw_sf} CRS matches \code{options$cCRS}.
#'   \item \code{bndry} and \code{overlay} are valid \code{sf} objects.
#'   \item \code{bndry} CRS matches \code{raw_sf} CRS.
#'   \item No Feature columns in \code{raw_sf} are entirely zero or entirely
#'     \code{NA} (would cause prioritizr to error or produce meaningless results).
#'   \item \code{tx} is a list with a \code{welcome} element, each entry of
#'     which contains \code{title} and \code{text} character fields.
#'   \item All \code{tx_*} text fields are non-\code{NULL} character strings.
#'   \item Feature-type Dict rows have \code{targetMin}, \code{targetMax},
#'     and \code{targetInitial} values within the 0-100 range.
#'   \item When \code{options$mod_7climate} is \code{TRUE}:
#'     \code{climate_regional} contains a packed \code{raster} and an
#'     \code{sf} \code{polygon}, both in EPSG:4326, and the raster layer names
#'     equal the Dict \code{nameVariable} values of type \code{"Climate"} (in
#'     both directions).
#' }
#'
#' @param config_list A named list. The config object built in
#'   \code{setup-app.R}, containing at minimum the keys listed in
#'   \code{.shinyplanr_required_keys}.
#' @param strict Logical. If \code{TRUE} (default), the function stops
#'   immediately with a clear error message on the first failed check. If
#'   \code{FALSE}, all checks are run and a summary report is returned
#'   invisibly; warnings are issued for each failure.
#'
#' @return When \code{strict = FALSE}, invisibly returns a named list of
#'   logical values (\code{TRUE} = passed, \code{FALSE} = failed) for each
#'   check. When \code{strict = TRUE}, returns \code{invisible(TRUE)} if all
#'   checks pass.
#'
#' @examples
#' \dontrun{
#' # At the end of setup-app.R, before saveRDS():
#' validate_shinyplanr_data(config_list) # strict -- stops on failure
#' validate_shinyplanr_data(config_list, strict = FALSE) # report mode
#' }
#'
#' @export
validate_shinyplanr_data <- function(config_list, strict = TRUE) {
  stopifnot(is.list(config_list))

  results <- list()
  messages <- character(0)

  # Helper: record a check result
  .check <- function(name, passed, msg = NULL) {
    results[[name]] <<- passed
    if (!passed) {
      full_msg <- if (is.null(msg)) name else paste0(name, ": ", msg)
      messages <<- c(messages, full_msg)
      if (isTRUE(strict)) {
        stop(
          "validate_shinyplanr_data() failed check '",
          name,
          "'.\n",
          full_msg,
          "\n\n",
          "Fix the issue in setup-app.R and re-run to regenerate the config.",
          call. = FALSE
        )
      }
    }
    invisible(passed)
  }

  Dict <- config_list[["Dict"]]
  raw_sf <- config_list[["raw_sf"]]
  bndry <- config_list[["bndry"]]
  overlay <- config_list[["overlay"]]
  opts <- config_list[["options"]]
  tx <- config_list[["tx"]]

  # -------------------------------------------------------------------------
  # 1. Dict required columns
  # -------------------------------------------------------------------------
  required_dict_cols <- c(
    "nameCommon",
    "nameVariable",
    "category",
    "categoryID",
    "type",
    "targetInitial",
    "targetMin",
    "targetMax",
    "includeApp",
    "includeJust",
    "justification"
  )

  if (!is.data.frame(Dict)) {
    .check(
      "Dict_is_dataframe",
      FALSE,
      "config_list$Dict must be a data frame."
    )
  } else {
    missing_cols <- setdiff(required_dict_cols, names(Dict))
    .check(
      "Dict_required_columns",
      length(missing_cols) == 0,
      if (length(missing_cols) > 0) {
        paste0(
          "Dict is missing required columns: ",
          paste(missing_cols, collapse = ", ")
        )
      }
    )
  }

  # -------------------------------------------------------------------------
  # 2. raw_sf column coverage
  # -------------------------------------------------------------------------
  if (inherits(raw_sf, "sf") && is.data.frame(Dict)) {
    # "Climate" columns are selected at runtime by fdefine_problem() when the
    # user picks a climate metric, so they must be present in raw_sf.
    # "SilentFeature" columns are individual layers passed to prioritizr even
    # though only category-level sliders are shown in the UI.
    types_with_cols <- c(
      "Feature",
      "SilentFeature",
      "Cost",
      "LockIn",
      "LockOut",
      "Bioregion",
      "EcosystemServices",
      "Climate"
    )
    dict_vars <- Dict %>%
      dplyr::filter(.data$type %in% types_with_cols) %>%
      dplyr::pull("nameVariable")

    raw_cols <- setdiff(names(raw_sf), attr(raw_sf, "sf_column"))
    missing_vars <- setdiff(dict_vars, raw_cols)

    .check(
      "raw_sf_columns_match_Dict",
      length(missing_vars) == 0,
      if (length(missing_vars) > 0) {
        paste0(
          length(missing_vars),
          " Dict variable(s) not found in raw_sf: ",
          paste(missing_vars, collapse = ", ")
        )
      }
    )
  } else if (!inherits(raw_sf, "sf")) {
    .check("raw_sf_is_sf", FALSE, "config_list$raw_sf is not an sf object.")
  }

  # -------------------------------------------------------------------------
  # 3. CRS: raw_sf matches options$cCRS
  # -------------------------------------------------------------------------
  if (inherits(raw_sf, "sf") && !is.null(opts[["cCRS"]])) {
    raw_crs_wkt <- sf::st_crs(raw_sf)
    target_crs <- tryCatch(sf::st_crs(opts$cCRS), error = function(e) NA)

    crs_match <- !is.na(target_crs) && isTRUE(raw_crs_wkt == target_crs)
    .check(
      "raw_sf_CRS_matches_options_cCRS",
      crs_match,
      if (!crs_match) {
        paste0(
          "raw_sf CRS does not match options$cCRS ('",
          opts$cCRS,
          "').\n",
          "  raw_sf CRS: ",
          sf::st_crs(raw_sf)$input
        )
      }
    )
  }

  # -------------------------------------------------------------------------
  # 4. bndry is a valid sf object
  # -------------------------------------------------------------------------
  .check(
    "bndry_is_sf",
    inherits(bndry, "sf") && nrow(bndry) > 0,
    "config_list$bndry must be a non-empty sf object."
  )

  # -------------------------------------------------------------------------
  # 5. overlay is a valid sf object (can be empty)
  # -------------------------------------------------------------------------
  .check(
    "overlay_is_sf",
    inherits(overlay, "sf"),
    "config_list$overlay must be an sf object (can be empty)."
  )

  # -------------------------------------------------------------------------
  # 6. bndry CRS matches raw_sf CRS
  # -------------------------------------------------------------------------
  if (inherits(raw_sf, "sf") && inherits(bndry, "sf")) {
    crs_match_bndry <- isTRUE(sf::st_crs(raw_sf) == sf::st_crs(bndry))
    .check(
      "bndry_CRS_matches_raw_sf",
      crs_match_bndry,
      if (!crs_match_bndry) {
        paste0(
          "bndry CRS does not match raw_sf CRS.\n",
          "  raw_sf: ",
          sf::st_crs(raw_sf)$input,
          "\n",
          "  bndry:  ",
          sf::st_crs(bndry)$input
        )
      }
    )
  }

  # -------------------------------------------------------------------------
  # 6b. overlay CRS matches raw_sf CRS (when overlay is non-empty)
  # -------------------------------------------------------------------------
  if (inherits(raw_sf, "sf") && inherits(overlay, "sf") && nrow(overlay) > 0) {
    crs_match_overlay <- isTRUE(sf::st_crs(raw_sf) == sf::st_crs(overlay))
    .check(
      "overlay_CRS_matches_raw_sf",
      crs_match_overlay,
      if (!crs_match_overlay) {
        paste0(
          "overlay CRS does not match raw_sf CRS.\n",
          "  raw_sf:  ",
          sf::st_crs(raw_sf)$input,
          "\n",
          "  overlay: ",
          sf::st_crs(overlay)$input
        )
      }
    )
  }

  # -------------------------------------------------------------------------
  # 7. No Feature columns in raw_sf are all-zero or all-NA
  # -------------------------------------------------------------------------
  if (inherits(raw_sf, "sf") && is.data.frame(Dict)) {
    feature_vars <- Dict %>%
      dplyr::filter(.data$type %in% c("Feature", "SilentFeature")) %>%
      dplyr::pull("nameVariable")

    raw_data <- sf::st_drop_geometry(raw_sf)
    present_feature_vars <- intersect(feature_vars, names(raw_data))

    if (length(present_feature_vars) > 0) {
      all_zero_or_na <- purrr::map_lgl(present_feature_vars, function(v) {
        col <- raw_data[[v]]
        all(is.na(col)) || (is.numeric(col) && sum(col, na.rm = TRUE) == 0)
      })

      zero_vars <- present_feature_vars[all_zero_or_na]
      .check(
        "no_feature_columns_all_zero_or_NA",
        length(zero_vars) == 0,
        if (length(zero_vars) > 0) {
          paste0(
            length(zero_vars),
            " Feature column(s) are all-zero or all-NA in raw_sf: ",
            paste(zero_vars, collapse = ", "),
            "\n",
            "These features would cause prioritizr to error. ",
            "Remove them from Dict or check your data pipeline."
          )
        }
      )
    }
  }

  # -------------------------------------------------------------------------
  # 8. tx structure
  # -------------------------------------------------------------------------
  tx_structure_ok <- (is.list(tx) &&
    !is.null(tx[["welcome"]]) &&
    is.list(tx[["welcome"]]) &&
    length(tx[["welcome"]]) >= 1 &&
    all(purrr::map_lgl(tx[["welcome"]], function(entry) {
      is.list(entry) &&
        !is.null(entry[["title"]]) &&
        is.character(entry[["title"]]) &&
        !is.null(entry[["text"]]) &&
        is.character(entry[["text"]])
    })))

  .check(
    "tx_welcome_structure",
    tx_structure_ok,
    paste0(
      "config_list$tx must be a list with a 'welcome' element.\n",
      "  Each entry of tx$welcome must be a list with 'title' (character) ",
      "and 'text' (character) fields."
    )
  )

  # -------------------------------------------------------------------------
  # 8b. sidebar structure
  # -------------------------------------------------------------------------
  sidebar <- config_list[["sidebar"]]
  sidebar_ok <- (is.list(sidebar) &&
    is.list(sidebar[["scenario"]]) &&
    is.list(sidebar[["compare"]]) &&
    is.data.frame(sidebar[["scenario"]][["slider_vars"]]) &&
    is.data.frame(sidebar[["compare"]][["Vars1"]]) &&
    is.data.frame(sidebar[["compare"]][["Vars2"]]))
  .check(
    "sidebar_structure",
    sidebar_ok,
    paste0(
      "config_list$sidebar must be a list with 'scenario' and 'compare' sub-lists.\n",
      "  Each must contain pre-computed slider/checkbox data frames.\n",
      "  Re-run setup-app.R to regenerate the config."
    )
  )

  # -------------------------------------------------------------------------
  # 8c. Dict has at least one Bioregion row (only when include_bioregion is TRUE)
  # -------------------------------------------------------------------------
  if (isTRUE(opts[["include_bioregion"]]) && is.data.frame(Dict)) {
    n_bioregion_rows <- sum(Dict$type == "Bioregion", na.rm = TRUE)
    .check(
      "Dict_has_bioregion_rows",
      n_bioregion_rows >= 1,
      paste0(
        "options$include_bioregion is TRUE but Dict contains no rows with ",
        "type == \"Bioregion\".\n",
        "  Add at least one Bioregion row to Dict_Feature.csv and re-run ",
        "setup-app.R."
      )
    )
  }

  # -------------------------------------------------------------------------
  # 8d. sidebar bioregion structure (only when include_bioregion is TRUE)
  # -------------------------------------------------------------------------
  if (isTRUE(opts[["include_bioregion"]]) && isTRUE(sidebar_ok)) {
    bioregion_sidebar_ok <- (is.data.frame(sidebar[["scenario"]][[
      "slider_varsBioR"
    ]]) &&
      is.data.frame(sidebar[["compare"]][["slider_varsBioR1"]]) &&
      is.data.frame(sidebar[["compare"]][["slider_varsBioR2"]]))
    .check(
      "sidebar_bioregion_structure",
      bioregion_sidebar_ok,
      paste0(
        "options$include_bioregion is TRUE but sidebar is missing bioregion ",
        "slider data frames.\n",
        "  Expected: sidebar$scenario$slider_varsBioR, ",
        "sidebar$compare$slider_varsBioR1, sidebar$compare$slider_varsBioR2.\n",
        "  Re-run setup-app.R to regenerate the config."
      )
    )
  }

  # -------------------------------------------------------------------------
  # 8e. Multi-objective optimisation options (only when include_moo is TRUE)
  # -------------------------------------------------------------------------
  if (isTRUE(opts[["include_moo"]])) {
    n_moo <- opts[["moo_n_problems"]]
    .check(
      "moo_n_problems_valid",
      is.numeric(n_moo) &&
        length(n_moo) == 1 &&
        !is.na(n_moo) &&
        n_moo == round(n_moo) &&
        n_moo >= 2 &&
        n_moo <= 3,
      paste0(
        "options$include_moo is TRUE but options$moo_n_problems must be a ",
        "single whole number, 2 or 3 (the maximum number of problems is 3)."
      )
    )

    moo_tl <- opts[["moo_time_limit"]]
    .check(
      "moo_time_limit_valid",
      is.null(moo_tl) ||
        (is.numeric(moo_tl) &&
          length(moo_tl) == 1 &&
          !is.na(moo_tl) &&
          moo_tl == round(moo_tl) &&
          moo_tl >= 1),
      paste0(
        "options$moo_time_limit must be NULL (no limit) or a single positive ",
        "whole number of seconds."
      )
    )
  }

  # -------------------------------------------------------------------------
  # 8f. Regional climate data (only when mod_7climate is TRUE)
  # -------------------------------------------------------------------------
  # The Climate Information tab draws the ORIGINAL climate rasters over a
  # larger regional polygon. The raster is stored packed (terra::wrap()) so it
  # can be saved in the config RDS. Layer names must match Dict Climate
  # nameVariable values in BOTH directions: a raster layer with no Dict row
  # would have no label/justification, and a Dict Climate row with no raster
  # layer would appear in the Scenario climate dropdown but not on this map.
  if (isTRUE(opts[["mod_7climate"]])) {
    cr <- config_list[["climate_regional"]]

    # Separate checks so the message says exactly what is wrong, rather than one
    # catch-all. Each later check is only reached when the earlier ones pass.
    cr_is_list <- is.list(cr)
    .check(
      "climate_regional_present",
      cr_is_list,
      paste0(
        "options$mod_7climate is TRUE but config_list$climate_regional is ",
        "missing (found: ",
        if (is.null(cr)) "NULL" else class(cr)[1],
        ").\n",
        "  It must be a list with `raster` (a terra::wrap()-ed SpatRaster) and ",
        "`polygon` (an sf object).\n",
        "  Complete the REGIONAL CLIMATE DATA section of setup/2_setup_data.R ",
        "(it writes setup/data/<country>_RegionalClimate.rda), then re-run ",
        "setup/3_setup_app.R. Or set mod_7climate = FALSE."
      )
    )

    cr_raster_present <- cr_is_list && !is.null(cr[["raster"]])
    if (cr_is_list) {
      .check(
        "climate_regional_raster_present",
        cr_raster_present,
        paste0(
          "config_list$climate_regional$raster is missing. Save it with ",
          "terra::wrap(regional_rast) in setup/2_setup_data.R."
        )
      )
    }

    # A bare geometry set (sfc) is accepted as well as an sf data frame:
    # sf::st_union(), a common last step when building the polygon, returns an
    # sfc. 3_setup_app.R converts it to sf, and the app (via fprep_wgs84())
    # handles either, so a config saved with an sfc still works.
    cr_poly <- if (cr_is_list) cr[["polygon"]] else NULL
    cr_poly_ok <- inherits(cr_poly, c("sf", "sfc"))
    if (cr_is_list) {
      .check(
        "climate_regional_polygon_is_sf",
        cr_poly_ok,
        paste0(
          "config_list$climate_regional$polygon must be an sf object (or an ",
          "sfc geometry set) but is ",
          if (is.null(cr_poly)) "missing" else class(cr_poly)[1],
          ".\n",
          "  Fix: build regional_poly as an sf polygon in setup/2_setup_data.R ",
          "(see the REGIONAL CLIMATE DATA section), ending any pipeline with ",
          "sf::st_sf()."
        )
      )
    }

    cr_present <- cr_is_list && cr_raster_present && cr_poly_ok
    if (isTRUE(cr_present)) {
      regional_rast <- tryCatch(
        terra::unwrap(cr[["raster"]]),
        error = function(e) NULL
      )
      raster_ok <- inherits(regional_rast, "SpatRaster")
      .check(
        "climate_regional_raster_valid",
        raster_ok,
        paste0(
          "config_list$climate_regional$raster could not be unwrapped to a ",
          "terra SpatRaster. Save it with terra::wrap(regional_rast)."
        )
      )

      if (isTRUE(raster_ok) && is.data.frame(Dict)) {
        climate_vars <- Dict$nameVariable[Dict$type == "Climate"]
        raster_names <- names(regional_rast)
        extra_layers <- setdiff(raster_names, climate_vars)
        missing_layers <- setdiff(climate_vars, raster_names)

        .check(
          "climate_regional_layer_names_match_Dict",
          length(raster_names) > 0 &&
            length(extra_layers) == 0 &&
            length(missing_layers) == 0,
          paste0(
            "Regional raster layer names must equal the Dict nameVariable ",
            "values of type 'Climate'.\n",
            if (length(extra_layers) > 0) {
              paste0(
                "  Raster layers with no Dict Climate row: ",
                paste(extra_layers, collapse = ", "),
                "\n"
              )
            },
            if (length(missing_layers) > 0) {
              paste0(
                "  Dict Climate rows with no raster layer: ",
                paste(missing_layers, collapse = ", "),
                "\n"
              )
            },
            "  Fix: set names(regional_rast) in setup/2_setup_data.R."
          )
        )

        .check(
          "climate_regional_raster_CRS_4326",
          isTRUE(terra::same.crs(regional_rast, "EPSG:4326")),
          paste0(
            "The regional raster must be in EPSG:4326 (the app does no ",
            "reprojection). Use terra::project(regional_rast, 'EPSG:4326') ",
            "in setup/2_setup_data.R."
          )
        )
      }

      .check(
        "climate_regional_polygon_CRS_4326",
        isTRUE(sf::st_crs(cr[["polygon"]]) == sf::st_crs(4326)),
        paste0(
          "The regional polygon must be in EPSG:4326. Use ",
          "sf::st_transform(regional_poly, 4326) in setup/2_setup_data.R."
        )
      )
    }
  }

  # -------------------------------------------------------------------------
  # 9. All tx_* text fields are character strings
  # -------------------------------------------------------------------------
  tx_text_fields <- c(
    "tx_1footer",
    "tx_2solution",
    "tx_2targets",
    "tx_2cost",
    "tx_2climate",
    "tx_2ess",
    "tx_6faq",
    "tx_6technical",
    "tx_6changelog"
  )

  purrr::walk(tx_text_fields, function(field) {
    val <- config_list[[field]]
    .check(
      paste0(field, "_is_character"),
      !is.null(val) && is.character(val),
      paste0("config_list$", field, " must be a non-NULL character string.")
    )
  })

  # -------------------------------------------------------------------------
  # 10. Feature-type target values are in 0-100 range
  # -------------------------------------------------------------------------
  if (is.data.frame(Dict)) {
    feature_dict <- Dict %>%
      dplyr::filter(.data$type %in% c("Feature", "SilentFeature")) %>%
      dplyr::select("nameVariable", "targetMin", "targetMax", "targetInitial")

    if (nrow(feature_dict) > 0) {
      out_of_range <- feature_dict %>%
        dplyr::filter(
          (!is.na(.data$targetMin) &
            (.data$targetMin < 0 | .data$targetMin > 100)) |
            (!is.na(.data$targetMax) &
              (.data$targetMax < 0 | .data$targetMax > 100)) |
            (!is.na(.data$targetInitial) &
              (.data$targetInitial < 0 | .data$targetInitial > 100))
        ) %>%
        dplyr::pull("nameVariable")

      .check(
        "feature_targets_in_range_0_100",
        length(out_of_range) == 0,
        if (length(out_of_range) > 0) {
          paste0(
            length(out_of_range),
            " Feature(s) have target values outside 0-100: ",
            paste(out_of_range, collapse = ", ")
          )
        }
      )
    }
  }

  # -------------------------------------------------------------------------
  # 11. No active Cost columns in raw_sf contain zero values
  # -------------------------------------------------------------------------
  # A cost layer with zeros allows the solver to select those planning units
  # for free (at zero cost), even when all feature targets are zero. This
  # produces spurious selections that are mathematically optimal but
  # ecologically meaningless (e.g. 9 PUs selected near islands where fishing
  # effort is zero, even though no features were targeted).
  # Cost_None is excluded: it is a synthetic equal-area layer generated
  # internally by the app, not a real data column in raw_sf.
  if (inherits(raw_sf, "sf") && is.data.frame(Dict)) {
    cost_vars <- Dict %>%
      dplyr::filter(.data$type == "Cost", .data$nameVariable != "Cost_None") %>%
      dplyr::pull("nameVariable")

    raw_data_cost <- sf::st_drop_geometry(raw_sf)
    present_cost_vars <- intersect(cost_vars, names(raw_data_cost))

    if (length(present_cost_vars) > 0) {
      has_zeros <- purrr::map_lgl(present_cost_vars, function(v) {
        col <- raw_data_cost[[v]]
        is.numeric(col) && any(col == 0, na.rm = TRUE)
      })

      zero_cost_vars <- present_cost_vars[has_zeros]
      .check(
        "no_cost_columns_contain_zeros",
        length(zero_cost_vars) == 0,
        if (length(zero_cost_vars) > 0) {
          paste0(
            length(zero_cost_vars),
            " Cost column(s) contain zero values in raw_sf: ",
            paste(zero_cost_vars, collapse = ", "),
            "\n",
            "  Cost layers must not contain zeros. A planning unit with cost = 0\n",
            "  can be selected by the solver for free, producing spurious results\n",
            "  (e.g. PUs selected even when all feature targets are zero).\n",
            "  Fix: replace zeros with a small positive value (e.g. the minimum\n",
            "  non-zero cost in the layer) in your data pipeline before re-running\n",
            "  setup/2_setup_data.R and setup/3_setup_app.R."
          )
        }
      )
    }
  }

  # -------------------------------------------------------------------------
  # Summary
  # -------------------------------------------------------------------------
  n_checks <- length(results)
  n_passed <- sum(unlist(results))
  n_failed <- n_checks - n_passed

  if (n_failed == 0) {
    message(
      "validate_shinyplanr_data(): all ",
      n_checks,
      " checks passed. ",
      "Config is ready to save."
    )
  } else {
    # strict = FALSE path: issue warnings for all failures
    for (msg in messages) {
      warning(msg, call. = FALSE)
    }
    message(
      "validate_shinyplanr_data(): ",
      n_failed,
      " of ",
      n_checks,
      " check(s) failed (see warnings above)."
    )
  }

  invisible(if (strict) TRUE else as.list(results))
}
