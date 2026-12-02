# Plan: Multi-Objective Optimisation (MOO) in shinyplanr

## Status: IN PROGRESS — Steps 1 and 2 DONE (Step 2 awaiting user smoke test); Step 3a next

This plan spans multiple chat sessions. Each time work resumes, re-read this
whole file first, then update the todo list and the "Progress log" section at
the bottom as steps are completed.

The plan was reviewed against the code on 2026-12-02; all decisions in
Section 2 (D1-D18) were confirmed with the user one by one. Section 7 records
what changed during that review.

## 1. Background and motivation

`../prioritizr` (installed as a sibling checkout, version 9.0.1.1) has a
multi-objective optimisation (MOO) API. MOO (`multi_problem()` etc.) was
introduced in prioritizr **9.0.0** (on CRAN); 9.0.1 added clear errors for
conflicting locked constraints and a missing approach.

- `prioritizr::multi_problem(p1, p2, ..., problem_names = NULL)` — combines 2+
  `problem()` objects (built the normal way, e.g. via our existing
  `fdefine_problem()`) into a `MultiConservationProblem`. All sub-problems
  must share the same planning units (`all_comparable_problem()`); they can
  have different cost columns, features, targets, objectives, and penalties.
  **Do not call `add_default_solver()` on the individual sub-problems** — the
  solver must be attached to the `multi_problem()` wrapper itself (prioritizr
  warns and ignores per-problem solvers otherwise).
- **Constraints cannot be added to a `multi_problem()` object** (e.g.
  `add_locked_in_constraints()` asserts `is_conservation_problem(x)`). They
  must be added to each sub-problem BEFORE combining. prioritizr then takes the
  UNION of all sub-problems' locked constraints for every solve
  ("any constraints specified for any of the `problem()` objects will be
  considered during any of the optimization analyses").
- Approaches (added to the `multi_problem()` object):
  - `add_hier_approach(x, rel_tol, priority = NULL, verbose = TRUE)` —
    hierarchical/lexicographic approach. Solves problems in priority order
    (highest `priority` value first; default `priority = NULL` = tab/argument
    order, first problem highest). `rel_tol` has **N-1 values** (one per
    constraint added), indexed by problem in PRIORITY order; 0 = no
    relaxation, 0.1 = up to 10% worse allowed. **`solve()` returns the SINGLE
    solution for the lowest-priority problem** (when `rel_tol`/`priority` are
    vectors) — matching the requirement that "initially we just use the
    solution from the final problem".
  - `add_ref_point_approach()` / `add_wtd_sum_approach()` — future approaches,
    not in scope for first pass. (prioritizr flags the weighted sum as
    scaling-sensitive.)
- `solve()`, `presolve_check()`, and `summary()` all have S3 methods for
  `MultiConservationProblem`, so `fsolve_problem()` / `fsolve_with_log()`
  (`R/utils_solvers.r`) should work **unchanged** on a `multi_problem()`
  object (to be confirmed empirically in Step 3a — see D8).
- `solve.MultiConservationProblem` aborts with "conflicting locked constraints
  and/or cost data" when the compiled problem has `lb > ub`. The docs say this
  is caused by lock-in vs lock-out of the same planning unit across problems,
  or by `add_manual_locked_constraints()` vs an `NA` cost. **We have not yet
  confirmed that sub-problems with different (non-NA) cost columns are
  accepted — see D16 and the Step 3a check.**

### User's requirements (from the original request)

1. Make existing single-problem objective function selection
   (`obj_func = "min_set" | "min_shortfall"`) overridable at runtime via a new
   `visible_objectiveOptions` option, following the precedent of
   `visible_climateOptions` (see `plans/visible-climate-options.md`).
2. Let the user configure multiple (N) separate problems — one set of
   features/targets/objective-function/cost/climate per problem — via sidebar
   tabs (confirmed: tabs, not accordion). Constraints are shared (D10).
3. A new sidebar tab holding MOO-specific settings (approach, `rel_tol`) plus
   the shared constraints.
4. Initially, only visualise the solution from the final (lowest-priority)
   problem — exactly what `add_hier_approach()` + `solve()` already returns.
5. MOO must be entirely opt-in at deploy time. Non-MOO deployments must look
   and behave exactly as they do today. Code duplication between the MOO and
   non-MOO code paths must be minimised.

## 2. Key design decisions (all confirmed with the user)

- **D1 — Sidebar structure:** Tabs, not an accordion. When MOO is enabled,
  the sidebar becomes a `tabsetPanel` (pills) with one tab per problem
  (`"Problem 1"` .. `"Problem N"`) plus one final `"MOO Settings"` tab. This
  scales to N > 2 problems, unlike Compare's side-by-side `splitLayout`.
- **D2 — Number of problems (N):** Fixed at deploy time via
  `shinyplanr_options$moo_n_problems` (integer). **Hard cap of 3**, validated
  with a clear error when the config loads / the UI builds (see D14). Dynamic
  add/remove of problem tabs at runtime is a future enhancement — **do not
  build it now**, but generate tabs/observers with `purrr::map()` over
  `seq_len(N)` (never `1:N`, never hand-unrolled) so a future dynamic N mainly
  means swapping the N source for a reactive.
- **D3 — Approaches:** Start with `add_hier_approach()` only. Build a
  dispatcher `fbuild_moo_approach(mp, approach, rel_tol, ...)` that switches on
  an `approach` string (`"hier"` for v1) so adding `ref_point`/`wtd_sum` later
  is a new branch plus new UI controls, not a rewrite.
- **D4 — Module structure:** Extend `R/mod_2scenario.R` in place, gated on
  `options$include_moo` (default `FALSE`). No parallel `mod_7moo.R`. The main
  panel (~1200 lines of reactives/caches/downloads/leaflet) is reused.
  **Correction from review:** the main panel is NOT untouched — it needs
  (a) the `active_id` mechanism (D11) and (b) a "display problem" (D12), because
  `splnr_get_featureRep()` asserts a plain `ConservationProblem`.
  `mod_2scenario.R` stays a thin wiring layer; substantive logic goes into
  shared helper files (Section 3).
- **D5 — `visible_objectiveOptions` (IMPLEMENTED, Step 1):** Exact analogue of
  `visible_climateOptions`. New option (default `FALSE`). Wired into BOTH
  Scenario and Compare (suffixes `""`, `"1"`, `"2"`). When `TRUE`:
  - a live `obj_func<suffix>` dropdown (Minimum set / Minimum shortfall),
    pre-selected from `options$obj_func`, overrides it at runtime (via the
    `%||%` fallback in `fdefine_problem()`);
  - a `budget<suffix>` numeric input (default `30`, same as today) is
    **dynamic**: shown only while Minimum shortfall is selected, hidden
    otherwise (observer `fsetup_objective_option_observers()`, wrapped in a
    `objectiveBudgetPanel<suffix>` div, mirroring the climate panel);
  - the existing static `switchMinShortfall` / `switchMinSet` divs are
    **skipped** so there are never two budget inputs; `fapply_ui_switches()`
    skips the static show/hide toggles in this mode;
  - **Placement (user decision):** the live objective section is rendered at
    the BOTTOM of the sidebar, after Constraints, as a numbered `h2`
    ("<n>. Objective Function"). Numbering follows the preceding sections with
    no gaps: base 3 (4 with climate-smart), +1 when `include_lockedArea` is
    `TRUE` (Constraints present). I.e. 5/4/4/3 for climate x constraints
    on/on, on/off, off/on, off/off.
  - **Compare (user decision):** each scenario gets its own dropdown + dynamic
    budget in two side-by-side `fluidRow` columns; the static "Minimum Set"
    explainer text is dropped in this mode.
  When `FALSE`: UI and behaviour exactly as today (static div under the cost
  layer, shown/hidden once from `options$obj_func`).
- **D6 — Per-problem objective independence:** Each problem tab has its own
  `obj_func<i>`/`budget<i>` controls (D5 generalised via the suffix), so
  problems may use different objectives. This is why D5 is suffix-parameterised
  from the start.
- **D7 — Solver attachment:** Add `add_solver = TRUE` to `fdefine_problem()`
  (added in **Step 3a**, not Step 1). MOO sub-problems pass `FALSE`; the solver
  is attached once to the `multi_problem()` object with
  `prioritizr::add_default_solver(verbose = TRUE, time_limit = <D15>)`.
- **D8 — Solve/log path reuse:** `fsolve_problem()`/`fsolve_with_log()` should
  work unmodified on the `MultiConservationProblem`. Confirm in Step 3a (incl.
  that `summary(mp)` captured into the solver log degrades gracefully). Add a
  MOO branch only if needed.
- **D9 — Config schema:** `include_moo`, `moo_n_problems`, `moo_time_limit`,
  `visible_objectiveOptions` and any MOO defaults are purely additive
  `options$` keys with `%||%` fallbacks — **no schema bump** (precedent:
  `cost_plot_*`, `visible_climateOptions`). Per-problem sidebar metadata
  (sliders, silent/bioregion sliders, lock checks) is computed on the fly from
  `cfg$Dict` — see D17 — rather than pre-baked into `config_list$sidebar`, so
  no `sidebar$moo` key and no bump. If on-the-fly proves impractical, fall back
  to pre-computed `sidebar$moo` AND then do the full bump (new required
  structural key, changelog entry in `R/config_schema.R`,
  `data-raw/build_stub_sysdata.R`, regenerate `R/sysdata.rda`).
- **D10 — Constraints are shared, not per problem:** prioritizr unions
  lock-in/lock-out across all sub-problems, so per-problem constraint UI would
  mislead. Constraints (lock-in/lock-out checkboxes, existing ids
  `checkLI_*` / `checkLO_*`, **unsuffixed**) live ONCE in the "MOO Settings"
  tab. Each problem tab ends with explanatory text: "Constraints (lock-in /
  lock-out areas) apply to all problems and are set in the MOO Settings tab."
- **D10b — How shared constraints are applied:** because constraints cannot be
  added to the `multi_problem()` object, `fdefine_problem()` gains
  `lock_id = compare_id` (default preserves today's behaviour). Lock-in/out
  lookups use `get_lockIn(input, num = lock_id)` / `get_lockOut(...)`.
  `fdefine_multi_problem()` passes `lock_id = ""` for every sub-problem so each
  gets the same shared set before `multi_problem()` combines them. Map
  plotting/report code then keeps using `num = ""` (no change).
- **D11 — Downstream input resolution via `active_id`:** Under MOO the problem
  inputs are suffixed (`costid1..N`, `climateid1..N`, `climate_change1..N`,
  `sli<i>_*`), but ~15 downstream sites in `mod_2scenario.R` read unsuffixed
  inputs (`input$costid`, `input$climateid`, `input$climate_change`,
  `fplot_solution_with_constraints(num = ...)`, report params, etc.). Introduce
  one `active_id` (a `reactiveValues` entry): `""` when `include_moo` is
  `FALSE` (so non-MOO is byte-identical), otherwise the suffix of the problem
  being reported. All downstream sites read
  `input[[paste0("costid", active_id)]]` etc. **Step 3 default: the LAST
  problem's suffix** (the lowest-priority problem, whose solution is returned).
  **Step 4** adds a main-panel dropdown that updates `active_id`.
  Always-suffixing even the single-problem case (rename `costid` -> `costid1`)
  was considered and rejected for now: spatialplanr has no references to these
  ids, but it would change the pre-computed `sidebar$scenario` (schema bump),
  every deployed template and ~30 test fixtures, and risks non-MOO users.
  **Possible future refactor** once MOO is stable; MOO's suffix-parameterised
  builders do not make it harder.
- **D12 — Display problem:** `p1Data()` must expose both the object to solve
  (`multi_problem`) and a plain `ConservationProblem` for reporting
  (`fget_feature_representation()` -> `splnr_get_featureRep()` and everything
  fed from `targetPlotData`: Targets, Details, Silent section, Report). Return
  e.g. `list(solve_obj = mp, display_obj = <sub-problem for active_id>)` (or two
  reactives). Step 3 uses the last sub-problem; Step 4 follows the `active_id`
  dropdown. Non-MOO: both are the same single problem.
- **D13 — Empty-problem validation:** `fdefine_multi_problem()` validates up
  front: if any problem tab has no features selected, show ONE `shinyalert`
  naming the problem(s) (e.g. "Problem 2 has no features selected") and abort
  the solve (return `NULL`, same contract as a failed solve). The existing
  non-MOO dummy-problem branch in `fdefine_problem()` is left untouched.
- **D14 — Cap and validation of N:** `moo_n_problems` hard cap = 3. Validate in
  `R/validate_config.R` (alongside the other conditional `include_*` checks)
  and defensively in `mod_2scenario_ui()`. Integer, `>= 2`, `<= 3`. Also
  anchor the lock regexes if ever needed beyond N = 9 (see Section 6 risk R3).
- **D15 — Solver time limit:** optional `options$moo_time_limit` (default
  `NULL` = no limit), passed to `add_default_solver(time_limit = ...)` on the
  `multi_problem()` only. prioritizr's HiGHS `time_limit` must be a positive
  integer count (`assertthat::is.count`), so coerce/validate it. A hierarchical
  solve runs N sequential MIPs (about N times one solve; more with
  climate-smart) — document in the vignette.
- **D16 — Different cost columns:** per-problem cost layers are a stated
  requirement. We are NOT adding a spike; instead **verify in Step 3a** that
  `multi_problem()` accepts sub-problems with different cost columns and that
  `solve()` does not raise the "conflicting locked constraints and/or cost
  data" error. If it does, fall back to one shared cost layer for v1 (move the
  cost dropdown to the MOO Settings tab, like constraints) and update this plan.
- **D17 — Per-problem sidebar helper:** one shared helper
  `fmoo_sidebar_vars(id, Dict, i)` returns the full named list for problem `i`
  (`slider_vars`, `slider_varsSilent`, `slider_varsBioR`, with prefixes
  `sli<i>_`, `silent_sli<i>_`, `bioregion_sli<i>_`, and lock toggles
  `lock<i>_`). It is called by BOTH the UI builder and the server observers so
  prefixes cannot drift (`fget_targets_expanded(name_check = "sli<i>_")` derives
  its silent/bioregion prefixes from the base prefix and would silently read
  zeros if they were inconsistent). Lock-in/out checks are NOT per problem
  (D10), so they are not part of this list.
- **D18 — Priority and `rel_tol` UX:** v1 uses prioritizr's default
  `priority = NULL`, i.e. **priority = tab order** (Problem 1 highest, solved
  first; the last tab is the lowest priority and its solution is returned).
  The MOO Settings tab has only **N-1 `rel_tol` inputs**, labelled e.g.
  "Tolerance after solving Problem 1", default `0.05`, range 0-1. There are no
  priority inputs. Explicit priority/reordering is a future enhancement.
- **D19 — Run button:** keep the existing `fixedPanel` "Run Analysis" button
  (id `ns("analyse")`) visible on ALL sidebar tabs, exactly as in the non-MOO
  layout. No button inside the MOO Settings tab and no removal branch. All
  existing `bindEvent(input$analyse)` calls work unchanged.
- **D20 — Reset buttons:** one "Reset All Features"-style button INSIDE each
  problem tab (`resetSlider1..N`), each resetting only that problem's sliders
  (including its silent/bioregion sliders) via `fresetSlider()`. No active-tab
  tracking. The non-MOO `resetSlider` is unchanged.
- **D21 — Compare module:** unchanged by `include_moo` in v1 (state this in the
  docs). Only `visible_objectiveOptions` (D5) touches Compare.
- **D22 — Dependency:** `DESCRIPTION` Imports `prioritizr (>= 9.0.1)` (MOO
  introduced in 9.0.0; 9.0.1 adds the conflicting-constraint and missing-
  approach errors that the app's alert flow surfaces). Plus a runtime guard in
  `fdefine_multi_problem()`: `rlang::check_installed("prioritizr", version =
  "9.0.1")` and a check that `multi_problem` is exported, with a clear message.
  Check that `1_setup_enviro.R` (CRAN install) and `renv.lock` for generated
  templates satisfy the version.

- **D23 — Per-problem section visibility (Step 2 decision):** under MOO the
  per-problem Silent / Bioregion sections and the shared Constraints section are
  rendered at UI build time from `cfg$Dict` / `options` (Silent only if Dict has
  `SilentFeature` rows; Bioregion only if Dict has `Bioregion` rows; Constraints
  only if `include_lockedArea` is `TRUE`). No `shinyjs::hidden()` wrapper, no
  suffixed `switch*` ids, and `fapply_ui_switches()` is left unchanged (its
  unsuffixed `show()` calls simply no-op under MOO). Silent/bioregion "Lock
  targets" switches are suffixed per problem: `lock_silent<i>`,
  `lock_bioregion<i>`.
- **D24 — Objective controls in MOO problem tabs (Step 2 decision):** every MOO
  problem tab ALWAYS renders `fobjective_options_ui(suffix = "<i>")` (dropdown
  + dynamic budget shown only for Minimum shortfall), as the last numbered
  section of the tab, regardless of `visible_objectiveOptions` (per-problem
  objectives are the point of MOO, D6). `visible_objectiveOptions` only affects
  the non-MOO Scenario and Compare UIs. Because the observer is gated on
  `visible_objectiveOptions`, `fsetup_moo_problem_observers()` must register the
  budget show/hide observer for MOO regardless of that option (pass a modified
  `options` with `visible_objectiveOptions = TRUE`, or give
  `fsetup_objective_option_observers()` a `force` argument).
- **D25 — Template options (Step 2 decision):** the MOO options in
  `3_setup_app.R` are always-present, commented options (no `[IF include_moo]`
  markers, no new `create_template()` argument), consistent with
  `include_lockedArea`, `include_ess` and `visible_objectiveOptions`.

## 3. Code locations (where new logic goes)

- `inst/templates/setup/3_setup_app.R` — new options block mirroring the
  climate block's commenting style: `visible_objectiveOptions = FALSE` (next to
  `obj_func`), and in a new MOO block `include_moo = FALSE`,
  `moo_n_problems = 2` (only read when `include_moo` is `TRUE`; max 3),
  `moo_approach = "hier"`, `moo_default_rel_tol = 0.05`,
  `moo_time_limit = NULL`. Check whether the template's
  `[START/END include_*]` marker mechanism should wrap the MOO block (so
  `create_template()` can strip it) and test it in
  `tests/testthat/test-create_template.R` / `test-process_template.R`.
- `R/utils_ui.R`:
  - `fobjective_options_ui(id, options, suffix = "")` — mirrors
    `fclimate_options_ui()`: `obj_func<suffix>` selectInput + dynamic
    `budget<suffix>` numericInput (default 30), gated by
    `visible_objectiveOptions`.
  - `fmoo_problem_tab_ui(id, Dict, options, problem_index)` — one problem's
    sidebar `tabPanel`: reset button (`resetSlider<i>`), targets sliders
    (+ silent / bioregion sections), cost dropdown, objective options,
    climate-smart (+ `fclimate_options_ui()`), and the explanatory
    "constraints are in the MOO Settings tab" note (D10). Assembles existing
    building blocks (`fcustom_sliderCategory()`, `create_fancy_dropdown()`,
    `fobjective_options_ui()`, `fclimate_options_ui()`); pass `Dict`/`options`
    explicitly rather than all of `cfg`.
  - `fmoo_settings_tab_ui(id, Dict, options, N)` — "MOO Settings" tab:
    approach selectInput (single "Hierarchical" choice, a real dropdown so
    future approaches are additive), N-1 `rel_tol` inputs (D18), and the shared
    constraints (`fcustom_checkCategory()` of lock-in/lock-out, ids `checkLI_*`
    / `checkLO_*`).
- `R/utils_server.R`:
  - `fsetup_objective_option_observers(options, input, suffix = "")` — mirrors
    `fsetup_climate_option_observers()`; shows/hides the budget control from
    the live `obj_func<suffix>` value; no-op unless
    `options$visible_objectiveOptions` is `TRUE`.
  - `fsetup_moo_problem_observers(options, input, session, Dict, N)` — loops
    `purrr::walk(seq_len(N), ...)` calling `fsetup_category_lock_observers()`,
    `fsetup_climate_option_observers()`, `fsetup_objective_option_observers()`,
    the per-problem reset observer, and the silent/bioregion lock observers
    with the matching suffix; plus one `fsetup_lock_observers()` for the shared
    constraints. No-op unless `options$include_moo` is `TRUE`.
  - `fapply_ui_switches()` — must not show/hide `switchMinShortfall` when
    `visible_objectiveOptions` is `TRUE` (D5).
- `R/utils_widgets.R` / `R/utils_data.R` — `fmoo_sidebar_vars()` (D17) lives
  with the other `fcreate_*` helpers (probably `R/utils_ui.R`).
- `R/fdefine_problem.R`:
  - Step 1: resolve `obj_func <- input[[paste0("obj_func", compare_id)]] %||%
    options$obj_func` and use it in both branches; the budget id is already
    `budget<compare_id>` (`"budget"` for `""`), so `fobjective_options_ui()`
    must name its inputs `budget<suffix>` / `obj_func<suffix>` to match.
  - Step 3a: add `add_solver = TRUE` (D7) and `lock_id = compare_id` (D10b).
  - Update roxygen for each new parameter.
- New file `R/fdefine_multi_problem.R` (Step 3a):
  - `fdefine_multi_problem(raw_sf, options, input, Dict, N, rel_tol)` — runtime
    guard (D22); validate no empty problems (D13); for each `i in seq_len(N)`
    build targets via `fget_targets_expanded(input, name_check = paste0("sli",
    i, "_"), Dict)` and call `fdefine_problem(..., compare_id = as.character(i),
    lock_id = "", add_solver = FALSE)`; assemble with
    `prioritizr::multi_problem(!!!problems, problem_names = paste("Problem",
    seq_len(N)))`; `fbuild_moo_approach()`; attach
    `prioritizr::add_default_solver(verbose = TRUE, time_limit = ...)`. Returns
    the structure from D12 (solve object + display problem).
  - `fbuild_moo_approach(mp, approach, rel_tol, ...)` — dispatcher (D3):
    `switch(approach, hier = prioritizr::add_hier_approach(mp, rel_tol =
    rel_tol, verbose = TRUE), stop("Unknown MOO approach: ", approach))`.
- `R/mod_2scenario.R` — the only module file touched:
  - `mod_2scenario_ui()`: when `isTRUE(options$include_moo)`, the sidebar body
    becomes `tabsetPanel(type = "pills", !!!purrr::map(seq_len(N), ...
    fmoo_problem_tab_ui ...), fmoo_settings_tab_ui(...))`; else exactly today's
    inline code, UNCHANGED. Keep the two `shiny::br()` spacers and the
    `fixedPanel` run button in both branches (D19).
  - `mod_2scenario_server()`: define `active_id` (D11); when MOO, call
    `fsetup_moo_problem_observers()` instead of the single-problem observer
    block; `p1Data()` branches on `include_moo` (the ONE branch in the solve
    path); every downstream `input$costid` / `input$climateid` /
    `input$climate_change` / `get_lockIn(input)` ... uses `active_id` (audit
    list in Step 2).
- `R/validate_config.R` — add the `moo_n_problems` (2-3, integer) and
  `moo_time_limit` (NULL or positive integer) checks, conditional on
  `include_moo` (D14, D15).
- `data-raw/build_stub_sysdata.R` — add `include_moo = FALSE`,
  `moo_n_problems = 2`, `visible_objectiveOptions = FALSE` to the stub options
  for consistency (no schema bump).
- `NEWS.md` — entries per feature: `visible_objectiveOptions` (after Step 1),
  MOO (after Step 3b).
- `vignettes/ac-setting-up.qmd` AND `data-raw/manual/chapters/03-setting-up.qmd`
  — document `visible_objectiveOptions` (after Step 1) and a "Multi-objective
  optimisation (MOO)" section (after Step 3b): `include_moo`, `moo_n_problems`
  (max 3), `moo_time_limit`, shared constraints, priority = tab order, `rel_tol`
  meaning, the min-set note (R2) and the N-fold runtime.

### Naming convention for per-problem suffixes

Existing: Scenario uses no suffix; Compare uses `"1"`/`"2"` (`costid1`,
`sli1_<feature>`, `climateid1`, `check1LI_*`, `lock1_*`). For MOO with N
problems use `"1".."N"`, reusing exactly the existing `compare_id` mechanism:
`costid<i>`, `sli<i>_<feature>`, `silent_sli<i>_<cat>`,
`bioregion_sli<i>_<cat>`, `lock<i>_<cat>`, `climateid<i>`,
`climate_change<i>`, `percentile<i>`, `direction<i>`, `refugiaTarget<i>`,
`obj_func<i>`, `budget<i>`, `resetSlider<i>`. **Exception (D10):** constraints
stay unsuffixed (`checkLI_*`, `checkLO_*`). `get_lockIn()`/`get_lockOut()`
already take an arbitrary `num` and just `paste0("check", num, "LI_")`; note it
uses an unanchored regex (R3).

## 4. Implementation steps (work through sequentially; verify app after each)

### Step 1 — `visible_objectiveOptions` (single-problem, non-MOO scope) — DONE

Deliverable: in a NON-MOO app, deployers set `visible_objectiveOptions = TRUE`
in `3_setup_app.R` to let end-users switch between `min_set` and
`min_shortfall` live in Scenario AND Compare, overriding the deploy-time
`options$obj_func`. No dependency on MOO; fully functional and tested alone.
**No `add_solver` here** (moved to Step 3a).

- [x] Add `visible_objectiveOptions = FALSE` (with explanatory comment in the
      `visible_climateOptions` style) to `inst/templates/setup/3_setup_app.R`
      next to `obj_func`.
- [x] Add `fobjective_options_ui(id, options, suffix = "")` to `R/utils_ui.R`
      (D5): `obj_func<suffix>` selectInput + `budget<suffix>` numericInput
      (default 30, 0-100) in a wrapper that the server shows only for
      `min_shortfall`. Input ids must match what `fdefine_problem()` reads.
- [x] Add `fsetup_objective_option_observers(options, input, suffix = "")` to
      `R/utils_server.R` (no-op unless `visible_objectiveOptions`).
- [x] Update `mod_2scenario_ui()`: when `visible_objectiveOptions` is `TRUE`
      render `fobjective_options_ui(suffix = "")` and skip the static
      `switchMinShortfall` div; else unchanged. Update `fapply_ui_switches()`
      so it does not toggle `switchMinShortfall` / `switchMinSet` in that mode
      (`switchMinSet` exists only in `mod_3compare_ui()`).
- [x] Update `mod_3compare_ui()` the same way with suffixes `"1"` and `"2"`.
- [x] (Follow-up, user request) Move the live objective section to the bottom
      of the Scenario and Compare sidebars, numbered after Constraints, with no
      numbering gap when `include_lockedArea` is `FALSE` (see D5). Implemented
      via an `obj_num` local in both `*_ui()` functions; tests cover all four
      climate x constraints combinations.
- [x] Wire `fsetup_objective_option_observers()` into `mod_2scenario_server()`
      (suffix `""`) and `mod_3compare_server()` (suffixes `"1"`, `"2"`).
- [x] Update `R/fdefine_problem.R`: resolve
      `obj_func <- input[[paste0("obj_func", compare_id)]] %||% options$obj_func`
      and use it in place of `options$obj_func` in both branches; update
      roxygen (mirror the climate-params docs block).
- [x] Anywhere else that reads `options$obj_func` to describe the run (search
      `obj_func` in `R/` and the report templates) must use the resolved value.
- [x] Update `data-raw/build_stub_sysdata.R` (stub option) for consistency.
      (`R/sysdata.rda` NOT regenerated: all reads use `isTRUE()`/`%||%`.)
- [x] Tests: UI renders the dropdown/budget when `visible_objectiveOptions` is
      `TRUE` and the static div otherwise; `fdefine_problem()` picks
      `min_shortfall` from `input$obj_func<suffix>` over `options$obj_func`;
      budget read from `budget<suffix>`.
- [x] Docs: `vignettes/ac-setting-up.qmd` + `data-raw/manual/chapters/
      03-setting-up.qmd` ("Objective Function" section, mirror "Climate
      Options"); `NEWS.md` entry.
- [x] **Smoke test**: `devtools::load_all()` clean and `devtools::test()`
      passes. The WestPacific deployment (`../shinyplanr_WestPacific`, with
      `visible_objectiveOptions = TRUE` added to its `setup/3_setup_app.R`) was
      re-run by the user and "looks good". Generated templates: `3_setup_app.R`
      is a template file, so new templates include the option as `FALSE`;
      `create_template()` itself was not re-run. Existing deployments need no
      changes; they pick the feature up once their renv-pinned shinyplanr is
      updated (`1_setup_enviro.R` already installs `@HEAD`, no edit needed).

### Step 2 — N problem sidebar tabs + `active_id` plumbing — IMPLEMENTED (smoke test pending)

Deliverable: when `include_moo = TRUE`, the Scenario sidebar is a `tabsetPanel`
with `moo_n_problems` problem tabs plus a (still minimal) "MOO Settings" tab
holding the shared constraints; all downstream reads go through `active_id`.
No solving/combination logic yet. Non-MOO deployments render identically.

- [x] Add `include_moo = FALSE`, `moo_n_problems = 2`, `moo_approach = "hier"`,
      `moo_default_rel_tol = 0.05` and `moo_time_limit = NULL` to
      `3_setup_app.R` with comments (always-present, NO `[IF]` markers and no
      `create_template()` change, D25); document the cap of 3 and that they are
      only read when `include_moo` is `TRUE`. Also add the stub options to
      `data-raw/build_stub_sysdata.R` (no `sysdata.rda` regeneration needed:
      all reads use `isTRUE()`/`%||%`).
- [x] Add `moo_n_problems` / `moo_time_limit` validation as a new conditional
      block in `validate_shinyplanr_data()` (`R/validate_config.R`, modelled on
      check 8c `include_bioregion`; read via `opts[["include_moo"]]`) (D14,
      D15) and a defensive `stop()` in `mod_2scenario_ui()` (N integer, 2-3).
- [x] Add `fmoo_sidebar_vars(id, Dict, i)` (D17) to `R/utils_ui.R`; use the
      `id` argument (not a hard-coded `"2scenario_ui_1"`). Silent/bioregion
      "Lock targets" switch ids are suffixed (`lock_silent<i>`,
      `lock_bioregion<i>`, D23).
- [x] Add `fmoo_problem_tab_ui()` (see Section 3) incl. the per-tab reset
      button, Silent/Bioregion sections rendered at build time from Dict (D23),
      cost dropdown, climate-smart (+ `fclimate_options_ui()`), the ALWAYS-on
      objective controls as the last numbered section (D24), and the
      "constraints are in the MOO Settings tab" note (D10, D20). Per-tab
      numbering must have no gaps (climate section is conditional on
      `include_climateChange`).
- [x] Add the shared-constraints part of `fmoo_settings_tab_ui()` (the rest —
      approach, `rel_tol` — is Step 3b). Constraints rendered only when
      `include_lockedArea` is `TRUE` (D23); ids stay `checkLI_*` / `checkLO_*`.
- [x] Update `mod_2scenario_ui()` with the `include_moo` branch (non-MOO branch
      untouched, incl. fixed run button, D19).
- [x] Add `fsetup_moo_problem_observers()` and call it from
      `mod_2scenario_server()` when MOO; keep the single-problem observer setup
      gated to the non-MOO case. It must register the objective budget
      show/hide observer regardless of `visible_objectiveOptions` (D24), and
      also the shared `fsetup_lock_observers()` for `checkLI_*` / `checkLO_*`.
      `fapply_ui_switches()` is left unchanged (D23); in the MOO server path
      still call it so tab-hiding options (`include_explore`, etc.) apply.
- [x] `targetData` must use `name_check = paste0("sli", active_id, "_")` under
      MOO (currently hard-coded `"sli_"`); non-MOO stays `"sli_"`. (The solve
      path itself is Step 3a.)
- [x] Introduce `active_id` (D11) and refactor EVERY downstream site that reads
      an unsuffixed problem input. Audit list (use `search_files` to confirm
      nothing is missed): `input$costid` (solve cost id, `fSolnText`,
      `costPlotData`, `txt_cost`, report `cost_id`, Explore cost lookups),
      `input$climateid` (`p1Data` clim_val, `targetPlotData` `climate_id`,
      `ggr_clim`, `gg_clim`/`hdr_clim`/`txt_clim`, report `climate_id`),
      `input$climate_change`, `fplot_solution_with_constraints(num = ...)`
      (stays `""` for shared constraints, D10b), `get_lockIn/get_lockOut(input)`
      in Explore/report (stay unsuffixed), the Report/Download handlers.
      Non-MOO: `active_id = ""` so behaviour is byte-identical.
- [x] Tests: N tabs render with correctly suffixed ids when `include_moo = TRUE`
      (`costid1..N`, `sli1_...`, `resetSlider1..N`); constraints appear once
      with unsuffixed ids; non-MOO UI is unchanged when `include_moo` is
      absent/`FALSE`; `moo_n_problems > 3` errors clearly; `fmoo_sidebar_vars()`
      produces consistent prefixes.
- [ ] **Smoke test**: `golem::run_dev()` with `include_moo = TRUE,
      moo_n_problems = 2` (then `3`) — tabs are independent (no cross-talk in
      sliders/checkboxes/objective/reset), and `include_moo = FALSE` is visually
      and functionally identical to before. Check layout at N = 3.

### Step 3a — Multi-problem construction + solve path

Deliverable: clicking Run Analysis with `include_moo = TRUE` builds, solves and
displays a hierarchical multi-objective solution through the existing main
panel (last problem as the display problem). No MOO Settings controls yet —
`rel_tol` comes from the `moo_default_rel_tol` option.

- [ ] `R/fdefine_problem.R`: add `add_solver = TRUE` (D7) and `lock_id =
      compare_id` (D10b) with roxygen; verify existing call sites (Scenario,
      Compare, default behaviour) are unaffected.
- [ ] `R/fdefine_multi_problem.R`: `fbuild_moo_approach()`,
      `fdefine_multi_problem()` incl. the runtime guard (D22), empty-problem
      validation (D13) and `time_limit` (D15); returns the D12 structure.
- [ ] `DESCRIPTION`: `prioritizr (>= 9.0.1)` (D22); check `1_setup_enviro.R` /
      renv for generated templates.
- [ ] `mod_2scenario_server()`: `p1Data()` branches on `include_moo` (the ONE
      branch in the solve path); `solution()` solves `solve_obj`; reporting
      reactives (`targetPlotData` etc.) use `display_obj` (D12), with
      `active_id` = last problem.
- [ ] **Verify empirically (D8, D16):** (a) `fsolve_problem()` /
      `fsolve_with_log()` work unmodified on the `MultiConservationProblem`
      (incl. `summary(mp)` in the log); (b) sub-problems with DIFFERENT cost
      columns and objectives combine and solve without the "conflicting locked
      constraints and/or cost data" error; (c) climate-smart sub-problems keep
      identical planning-unit indices (`all_comparable_problem()`); (d) the
      empty-problem alert flow. If (b) fails, apply the D16 fallback (shared
      cost layer) and update this plan.
- [ ] Tests: `fdefine_multi_problem()` unit tests mirroring
      `tests/testthat/test-solvers.R` fixtures (tiny synthetic sf grids,
      `solver_available` skip guard, mocked `shinyjs::runjs` /
      `shinyalert::shinyalert`): 2-3 minimal sub-problems combine and solve and
      return a single `sf` with `solution_1`; `fbuild_moo_approach()` dispatch
      (hier works, unknown approach errors); empty problem returns `NULL` with
      one alert; shared constraints applied to every sub-problem; guard fails
      cleanly when prioritizr is too old.
- [ ] **Smoke test**: `golem::run_dev()` with `include_moo = TRUE,
      moo_n_problems = 2` — configure the two tabs differently, set shared
      constraints, Run Analysis, confirm a single solution renders and the
      Targets/Cost/Climate/Details/Report/Log populate for the display problem.
      Confirm `include_moo = FALSE` is unaffected (`devtools::test()` green).

### Step 3b — MOO Settings tab, docs and NEWS

- [ ] Complete `fmoo_settings_tab_ui()`: approach dropdown (Hierarchical only)
      and N-1 `rel_tol` inputs labelled "Tolerance after solving Problem i"
      (D18); feed them into `fdefine_multi_problem()`.
- [ ] Tests for the settings tab (controls render with defaults; N-1 `rel_tol`
      inputs for N problems) and for `rel_tol` flowing into the solve.
- [ ] Docs: vignette + manual "Multi-objective optimisation" section (options,
      cap of 3, `moo_time_limit`, shared constraints, priority = tab order,
      meaning of `rel_tol`, min-set targets bind every sub-problem (R2), N-fold
      runtime (R1), worked example). Write only after Step 3a is stable.
- [ ] `NEWS.md` entry for MOO.
- [ ] **Smoke test**: vary `rel_tol` and confirm the solution changes sensibly;
      `include_moo = FALSE` deployments unchanged.

### Step 4 — Problem selector and per-problem MOO visualisations

- [ ] Main-panel dropdown (shown only when `include_moo`) that updates
      `active_id`, so the Targets/Cost/Climate/Details/Report tabs can report
      against ANY chosen sub-problem (D11, D12). Make sure cached plots
      (`bindCache`, tab caches) are keyed on `active_id`.
- [ ] Per-problem sections: loop over all N sub-problems for feature
      representation / objective summaries (candidate: new "MOO Comparison" tab
      using `prioritizr::eval_objective_summary()` and
      `eval_feature_representation_summary()`, both with
      `MultiConservationProblem` methods) — confirm scope with the user once
      Steps 1-3 are working end to end.
- [ ] Optional: record approach / `rel_tol` / per-problem objectives in the Log.
- [ ] Tests + smoke test: define once scope is confirmed.

## 5. Cross-cutting checklist (apply to every step)

- [ ] Follow the **ponytail** principle: smallest complete change; reuse
      suffix-driven helpers (`fcreate_vars`, `fcreate_check`,
      `fcustom_sliderCategory`, `fcustom_checkCategory`,
      `create_fancy_dropdown`, `fclimate_options_ui`, `fsetup_lock_observers`,
      `fsetup_category_lock_observers`, `get_lockIn`/`get_lockOut`,
      `fget_targets_expanded`, `fsolve_problem`/`fsolve_with_log`).
- [ ] Non-MOO deployments (`include_moo` absent/`FALSE`) must be unaffected in
      rendered UI and behaviour after every step.
- [ ] After each step: `devtools::document()` (if roxygen/NAMESPACE changed),
      `devtools::load_all()`, `devtools::test()`, then invite the user to run
      `golem::run_dev()`. Do not suggest `source("dev/run_dev.R")` or
      `pkgload::load_all();run_app()` (AGENTS.md).
- [ ] State whether `create_template()` / generated templates are affected by
      each step and how that was checked (`3_setup_app.R` is a template file;
      update `tests/testthat/test-create_template.R` /
      `test-process_template.R` as needed).
- [ ] Update `data-raw/build_stub_sysdata.R` whenever `config_list` structure
      changes (not needed for additive `options$` keys beyond the stub entries).
- [ ] Update this plan's checkboxes and the Progress log after each step.
- [ ] R style: tidyverse, snake_case, `%>%` (match surrounding file's pipe
      style), explicit `pkg::fun()`, roxygen `@noRd` for internal functions,
      `seq_len()` rather than `1:N`, pass `Dict`/`options` rather than whole
      `cfg` to new helpers.
- [ ] If any change touches spatialplanr, list those files separately and
      explain why before editing. None is currently expected (spatialplanr has
      no references to the suffixed input ids).

## 6. Risks and notes (carried from the review)

- **R1 — Runtime:** hierarchical MOO runs N sequential MIPs (about N times a
  single solve; more with climate-smart, which already "slows the analysis
  significantly"). Mitigated by the cap of 3 and `moo_time_limit`; document it.
- **R2 — `min_set` semantics:** under the hierarchical approach `min_set`
  targets are hard constraints in EVERY sub-problem's solve, and with
  `min_set` the objective is cost, so `rel_tol` means "within x% of optimal
  cost". Mixing `min_set` and `min_shortfall` (different budgets) interacts;
  explain in the vignette and consider a short UI hint.
- **R3 — Unanchored lock regex:** `get_lockIn()`/`get_lockOut()` use an
  unanchored `str_subset()`, so suffix `"1"` would also match `check11LI_`.
  Harmless with the cap of 3, but anchor with `^` if the cap is ever raised.
  Also `fupdate_checkbox()` special-cases `"check2"`; confirm it is not used for
  MOO tabs.
- **R4 — Constraint union:** a lock-in and a lock-out of the same planning unit
  makes prioritizr abort with the conflicting-constraints error. Because
  constraints are shared (D10) the user can only create this conflict inside
  one tab, which is already prevented by the lock-in/lock-out mutual-exclusion
  observers (`fsetup_lock_observers()`).
- **R5 — Different cost columns (unverified):** see D16; verified in Step 3a.
- **R6 — Climate-smart sub-problems:** `splnr_climate_*Approach()` transform the
  feature set; confirm planning-unit indices stay identical across sub-problems.
- **R7 — Layout:** a 3-tab pills `tabsetPanel` inside the 4-column sidebar;
  check at N = 3 on a narrow viewport.
- **R8 — Always-suffix refactor:** deliberately deferred (D11); listed as a
  possible future clean-up that would remove the `""`/`"1"` special-casing in
  `fdefine_problem()` (budget id) and `fapply_ui_switches()`.

## 7. Changes made during the 2026-12-02 review

- D4 corrected: main panel needs `active_id` (D11) and a display problem (D12).
- D7 / `add_solver` moved from Step 1 to Step 3a; `lock_id` argument added.
- Constraints moved from per-problem to shared in "MOO Settings" (D10, D10b).
- `priority` inputs removed for v1: priority = tab order, N-1 `rel_tol` (D18).
- Run button stays as a fixedPanel on all tabs (D19); per-tab reset buttons (D20).
- N capped at 3 (D14); optional `moo_time_limit` (D15).
- `prioritizr (>= 9.0.1)` + runtime guard (D22).
- `visible_objectiveOptions` also wired into Compare, with a dynamic budget
  input and no duplicate static budget div (D5, D21).
- Old Step 3 split into 3a (construction + solve) and 3b (settings UI + docs);
  Step 4 gains the problem selector.
- No feasibility spike (user decision); the cost/constraint-conflict question is
  an explicit Step 3a verification with a documented fallback (D16).
- Open questions from the original plan are all resolved: priority UI (D18),
  cap on N (D14), reset behaviour (D20); Step 4 visualisation scope remains
  deliberately deferred until Steps 1-3 work.

## 8. Progress log

- 2026-12-02: Plan reviewed against the code and revised (see Section 7).
  Implementation not started.
- 2026-12-02: Step 1 (`visible_objectiveOptions`) implemented. `load_all()`
  clean and the full test suite passes. Compare, in live mode, drops the static
  "Minimum Set" explainer (user-approved) and shows per-scenario dropdown +
  dynamic budget.
- 2026-12-02: `../shinyplanr_WestPacific/setup/3_setup_app.R` updated with
  `visible_objectiveOptions = TRUE`; user re-ran the WestPacific setup and
  confirmed it looks good. renv left untouched (user will push shinyplanr and
  update the lock).
- 2026-12-02: Follow-up to Step 1: live objective section moved to the bottom
  of the Scenario and Compare sidebars, numbered after Constraints with no
  numbering gaps (D5 updated). Relevant tests pass.
- **Step 1 COMPLETE. Next: Step 2** (N problem sidebar tabs + `active_id`
  plumbing). Nothing from Steps 2-4 has been started. Note for Step 2: the
  per-problem tab UI (`fmoo_problem_tab_ui()`) should reuse
  `fobjective_options_ui()` with suffix `<i>`; the objective section's
  placement/numbering in the MOO problem tabs is still to be decided.
- 2026-12-02: Step 2 implemented (decisions D23-D25 recorded). Added: MOO
  options in `3_setup_app.R` + stub; `validate_shinyplanr_data()` check 8e;
  `fmoo_sidebar_vars()`, `fmoo_problem_tab_ui()`, `fmoo_settings_tab_ui()` in
  `R/utils_ui.R`; `fsetup_moo_problem_observers()` and a `force` argument on
  `fsetup_objective_option_observers()` in `R/utils_server.R`; `include_moo`
  branch in `mod_2scenario_ui()` (non-MOO branch byte-identical, verified by a
  test) and `active_id` plumbing in `mod_2scenario_server()`; `lock_id` argument
  on `fdefine_problem()` (pulled forward from Step 3a; default preserves
  behaviour, `add_solver` is still Step 3a). `devtools::test()`: 887 pass, 0
  fail, 0 warn. **Not yet done:** user smoke test with `golem::run_dev()` at
  N = 2 and N = 3 (tab independence, layout, non-MOO unchanged).
- **Known Step 2 limitation (by design):** with `include_moo = TRUE` the Run
  button still solves ONLY the last problem as a plain single problem
  (`p1Data()` uses `compare_id = active_id`, `lock_id = ""`). Combining all
  problems with `multi_problem()` is Step 3a. `fapply_ui_switches()` still
  shows/hides the unsuffixed `switch*` ids, which no-op under MOO (D23).
- **Next: Step 3a** (multi-problem construction + solve path). Note for 3a:
  `lock_id` already exists on `fdefine_problem()`; only `add_solver` remains.
