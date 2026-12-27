# ==============================================================================
# SURVEY-WEIGHTED EPIDEMIOLOGICAL PIPELINE FOR COMPLEX SURVEY DESIGNS
# Project: Predictors of Zero-Dose Status among Children in Nigeria
# Scope:   Generalized - runs for ANY geopolitical zone, ANY single state, ANY
#          custom combination of zones/states (multi-select), OR the whole
#          country (national), controlled by ONE configuration block.
# Target Cohort: NDHS 2023-2024 Cleaned Analytic Contract File (Children's Recode)
# Language: R Version 4.5.3+
# Author: Jibrin Godwin
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. ENVIRONMENT SETTINGS & COMPREHENSIVE DEPENDENCY MANAGEMENT
# ------------------------------------------------------------------------------
options(timeout = 600)

required_packages <- c(
  "survey",
  "srvyr",
  "gt",
  "gtsummary",
  "dplyr",
  "ggplot2",
  "scales",
  "officer",
  "flextable",
  "here",
  "sf",
  "tibble",
  "purrr",
  "ggrepel"
)

missing_packages <- required_packages[!(required_packages %in% installed.packages()[, "Package"])]

if (length(missing_packages) > 0) {
  message("Package check failed: Missing libraries detected. Initiating CRAN downloads...")
  options(repos = c(CRAN = "https://cloud.r-project.org"))
  install.packages(missing_packages, dependencies = TRUE)
  message("All dependencies successfully retrieved and compiled.")
} else {
  message("System Check: All analytical frameworks are already installed and up-to-date.")
}

invisible(lapply(required_packages, library, character.only = TRUE))

options(survey.lonely.psu = "adjust")

# ==============================================================================
# 2. ANALYSIS SELECTION CONFIGURATION
# Change ONLY this block. It MUST be set to the exact same value used in
# zero_dose_etl_pipeline_national.py's SELECTIONS, so this script reads the
# matching cleaned CSV that script produced.
#
# Four ways to set SELECTIONS:
#
#   1) A single zone:
#        SELECTIONS <- list(list(type = "zone", code = 1))
#
#   2) A single state:
#        SELECTIONS <- list(list(type = "state", code = 10))
#
#   3) Any custom combination of zones AND/OR states (multi-select):
#        SELECTIONS <- list(
#          list(type = "zone", code = 1),
#          list(type = "state", code = 10),
#          list(type = "state", code = 36)
#        )
#
#   4) The whole country:
#        SELECTIONS <- "national"
# ==============================================================================

SELECTIONS <- "national"  # The whole country - MUST match SELECTIONS in the Python script
# ------------------------------------------------------------------------------
# 2.1 VERIFIED REFERENCE TABLES
# Must stay IDENTICAL to the lookup tables in zero_dose_etl_pipeline_national.py.
# ------------------------------------------------------------------------------

ZONE_NAMES <- c(
  "1" = "North West",
  "2" = "North East",
  "3" = "North Central",
  "4" = "South East",
  "5" = "South South",
  "6" = "South West"
)

STATE_NAMES <- c(
  "1" = "Sokoto",
  "2" = "Zamfara",
  "3" = "Katsina",
  "4" = "Jigawa",
  "5" = "Yobe",
  "6" = "Borno",
  "7" = "Adamawa",
  "8" = "Gombe",
  "9" = "Bauchi",
  "10" = "Kano",
  "11" = "Kaduna",
  "12" = "Kebbi",
  "13" = "Niger",
  "14" = "Federal Capital Territory",
  "15" = "Nasarawa",
  "16" = "Plateau",
  "17" = "Taraba",
  "18" = "Benue",
  "19" = "Kogi",
  "20" = "Kwara",
  "21" = "Oyo",
  "22" = "Osun",
  "23" = "Ekiti",
  "24" = "Ondo",
  "25" = "Edo",
  "26" = "Anambra",
  "27" = "Enugu",
  "28" = "Ebonyi",
  "29" = "Cross River",
  "30" = "Akwa Ibom",
  "31" = "Abia",
  "32" = "Imo",
  "33" = "Rivers",
  "34" = "Bayelsa",
  "35" = "Delta",
  "36" = "Lagos",
  "37" = "Ogun"
)
# NOTE: code 14 is spelled out in full ("Federal Capital Territory") rather than
# the DHS label's abbreviation ("fct"), specifically to match the shapefile's
# adm1_name field exactly - verified against data/raw/boundaries/nga_admin1.shp.

# ------------------------------------------------------------------------------
# 2.2 SELECTION HELPERS
# ------------------------------------------------------------------------------
slugify <- function(label)
  tolower(gsub("[/ ]+", "_", label))

validate_selections <- function(selections) {
  if (identical(selections, "national"))
    return(invisible(TRUE))
  if (!is.list(selections) || length(selections) == 0) {
    stop(
      "SELECTIONS must be either the string 'national' or a non-empty list of list(type=, code=) entries."
    )
  }
  for (sel in selections) {
    if (sel$type == "zone") {
      if (!as.character(sel$code) %in% names(ZONE_NAMES))
        stop("Unknown zone code ", sel$code)
    } else if (sel$type == "state") {
      if (!as.character(sel$code) %in% names(STATE_NAMES))
        stop("Unknown state code ", sel$code)
    } else {
      stop("Selection type must be 'zone' or 'state', got '",
           sel$type,
           "'")
    }
  }
  invisible(TRUE)
}

unit_title <- function(unit) {
  if (unit$type == "zone")
    ZONE_NAMES[[as.character(unit$code)]]
  else
    STATE_NAMES[[as.character(unit$code)]]
}
unit_label <- function(unit)
  slugify(unit_title(unit))

# Display title used on figures/captions (map subtitle, forest plot subtitle):
# "<Region>, Nigeria" - e.g. "North West, Nigeria", "Kano, Nigeria". Kept
# separate from unit_title()/unit_label() so filenames and Table 1/2 content
# keep the plain "North West" spelling used everywhere else in the project.
unit_display_title <- function(unit)
  paste0(unit_title(unit), ", Nigeria")

# Plain-language name used in logs and notes: "Kwara State", "South South Zone".
# (The Federal Capital Territory is not a "state", so it is used as-is.)
unit_full_name <- function(unit) {
  nm <- unit_title(unit)
  if (unit$type == "zone") {
    paste(nm, "Zone")
  } else if (identical(nm, "Federal Capital Territory")) {
    nm
  } else {
    paste(nm, "State")
  }
}

resolve_selection_label <- function(selections) {
  if (identical(selections, "national"))
    return("national")
  paste(sapply(selections, unit_label), collapse = "_")
}

# Expands "national" into its 6 constituent zone units for the stratified
# regression loop; any explicit SELECTIONS list is used exactly as given.
resolve_units <- function(selections) {
  if (identical(selections, "national")) {
    return(lapply(as.integer(names(ZONE_NAMES)), function(z)
      list(type = "zone", code = z)))
  }
  selections
}

is_multi_selection <- function(selections) {
  identical(selections, "national") ||
    (is.list(selections) && length(selections) > 1)
}

overview_title <- function(selections, units) {
  if (identical(selections, "national"))
    return("Nigeria (National)")
  paste0("Selected Regions: ",
         paste(sapply(units, unit_title), collapse = ", "),
         ", Nigeria")
}

filter_unit_data <- function(data, unit) {
  if (unit$type == "zone") {
    data %>% filter(as.integer(as.character(zone_code)) == unit$code)
  } else {
    data %>% filter(as.integer(as.character(state_code)) == unit$code)
  }
}

validate_selections(SELECTIONS)
OUTPUT_LABEL <- resolve_selection_label(SELECTIONS)
UNITS <- resolve_units(SELECTIONS)
IS_MULTI <- is_multi_selection(SELECTIONS)
message(
  "Selection resolved: SELECTIONS -> combined label '",
  OUTPUT_LABEL,
  "', ",
  length(UNITS),
  " region(s) to model, multi-region=",
  IS_MULTI
)

# ------------------------------------------------------------------------------
# 2.3 PATHS & OUTPUT PATH BUILDER
# Input paths are unchanged. Results are organised like this:
#
#   outputs/
#     data_missingness_summary/     written by the Python script
#     README.md                     explains every folder (rewritten each run)
#     <run_label>/                  one folder per SELECTIONS value, so runs
#                                   with different selections never overwrite
#                                   each other
#       run_manifest.json
#       _combined/                  only when 2+ regions are selected
#       <region>/                   e.g. kwara, south_south
#         tables/                   Table 1 & 2 (.docx + .csv): formatted for reporting
#         figures/                  Figures 1-3 (.png)
#         analysis_note/            <region>_analysis_log.md (ALWAYS written)
#         analysis_ready_data/      plain numeric CSVs, usable in ANY tool
#           prevalence/  model_estimates/  spatial/
#
# Every filename is ALSO suffixed with <region_label>, so a file is
# self-describing even after it is pulled out of its folder.
# ------------------------------------------------------------------------------
INPUT_CSV <- here("data",
                  "processed",
                  paste0("zero-dose_", OUTPUT_LABEL, "_cleaned_data.csv"))

# A very long multi-select label would make an unreadable folder name: cap it
# and add a short checksum so two long runs sharing a prefix never collide.
# The full selection is always recorded in run_manifest.json.
make_run_dir_label <- function(label, max_chars = 80) {
  if (nchar(label) <= max_chars)
    return(label)
  chars <- utf8ToInt(label)
  checksum <- sprintf("%x", sum(chars * seq_along(chars)))
  paste0(substr(label, 1, 60), "_etc_", checksum)
}
RUN_DIR_LABEL <- make_run_dir_label(OUTPUT_LABEL)

region_folder <- function(region_label) {
  if (identical(region_label, "_overview"))
    "_combined"
  else
    region_label
}

make_output_path <- function(region_label,
                             subfolder,
                             base_name,
                             ext,
                             region_first = FALSE) {
  dir <- here("outputs",
              RUN_DIR_LABEL,
              region_folder(region_label),
              subfolder)
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  file_label <- sub("^_", "", region_label)
  file_name <- if (region_first) {
    paste0(file_label, "_", base_name, ".", ext)
  } else {
    paste0(base_name, "_", region_label, ".", ext)
  }
  file.path(dir, file_name)
}

# Short, readable path for console messages.
console_path <- function(path)
  sub("^.*/outputs/", "outputs/", path)

# ------------------------------------------------------------------------------
# 2.4 PER-REGION RUN LOG
# Every region (state, zone, or the pooled "_overview") gets a plain-language
# analysis log (.md), written whether or not anything went wrong. Warnings
# that are only cautions (e.g. "Chi-squared approximation may be incorrect")
# are collected here instead of alarming the person running the script, and
# each output step is isolated: if one fails, the failure and its reason are
# recorded and the remaining outputs are still produced.
# ------------------------------------------------------------------------------
GTSUMMARY_NOTE_PATTERN <- "warnings were returned|Chi-squared|approximation may be incorrect"

new_run_log <- function(region_label, region_name) {
  run_log <- new.env(parent = emptyenv())
  run_log$region_label <- region_label
  run_log$region_name <- region_name
  run_log$steps <- data.frame(
    output = character(),
    status = character(),
    detail = character(),
    stringsAsFactors = FALSE
  )
  run_log$captured <- character(0)
  run_log$cautions <- character(0)
  run_log$sample_lines <- character(0)
  run_log$model_lines <- character(0)
  run_log$headline <- ""
  run_log
}

add_step <- function(run_log, output, status, detail = "") {
  run_log$steps <- rbind(
    run_log$steps,
    data.frame(
      output = output,
      status = status,
      detail = as.character(detail),
      stringsAsFactors = FALSE
    )
  )
  invisible(NULL)
}

add_caution <- function(run_log, text) {
  if (!is.null(text) &&
      length(text) > 0)
    run_log$cautions <- unique(c(run_log$cautions, text))
  invisible(NULL)
}

# Runs one output step in isolation. Warnings are muffled and recorded; an
# error is recorded (with its reason) and does NOT stop later steps. A step
# may return list(skipped_reason = "...") to be logged as "Skipped".
run_step <- function(run_log, output, fn, detail = "") {
  result <- NULL
  ok <- FALSE
  tryCatch({
    result <- withCallingHandlers(
      fn(),
      warning = function(w) {
        run_log$captured <- c(run_log$captured,
                              paste0("[", output, "] ", conditionMessage(w)))
        invokeRestart("muffleWarning")
      },
      message = function(m) {
        txt <- conditionMessage(m)
        if (grepl(GTSUMMARY_NOTE_PATTERN, txt)) {
          run_log$captured <- c(run_log$captured, paste0("[", output, "] ", txt))
          invokeRestart("muffleMessage")
        }
      }
    )
    ok <- TRUE
  }, error = function(e) {
    add_step(run_log, output, "FAILED", conditionMessage(e))
    message(
      "      [!] '",
      output,
      "' could not be produced for ",
      run_log$region_name,
      ". The reason is in the analysis log."
    )
  })
  if (ok) {
    if (is.list(result) && "skipped_reason" %in% names(result)) {
      add_step(run_log, output, "Skipped", result[["skipped_reason"]])
    } else {
      add_step(run_log, output, "Produced", detail)
    }
  }
  invisible(list(ok = ok, value = result))
}

# Turns recorded technical messages into plain language. Anything not
# recognised is kept verbatim (so nothing is hidden) in "other".
interpret_captured <- function(captured) {
  friendly <- character(0)
  other <- character(0)
  for (txt in unique(captured)) {
    if (grepl("st_point_on_surface", txt)) {
      friendly <- c(
        friendly,
        "Map label positions are approximate, because the map uses longitude/latitude coordinates. The colours and values on the map are not affected."
      )
    } else if (grepl(GTSUMMARY_NOTE_PATTERN, txt)) {
      next  # reported in the Table 1 note instead
    } else {
      other <- c(other, txt)
    }
  }
  list(friendly = unique(friendly), other = other)
}

write_analysis_log <- function(run_log, log_path) {
  steps <- run_log$steps
  n_failed <- sum(steps$status == "FAILED")
  n_skipped <- sum(steps$status == "Skipped")
  interp <- interpret_captured(run_log$captured)
  notes <- unique(c(run_log$cautions, interp$friendly))
  
  status_line <- if (n_failed > 0) {
    sprintf(
      "**%d output(s) could not be produced.** The reason for each is in the checklist below.",
      n_failed
    )
  } else if (n_skipped > 0 || length(notes) > 0) {
    "**Finished, with notes.** Nothing crashed. Please read the notes below before using the results."
  } else {
    "**Finished with no problems.** Every output was produced and no warnings were raised."
  }
  
  lines <- c(
    sprintf("# Analysis log: %s", run_log$region_name),
    "",
    sprintf("- **Run:** %s", OUTPUT_LABEL),
    sprintf("- **Date:** %s", format(Sys.time(), "%Y-%m-%d %H:%M")),
    "",
    "## Result at a glance",
    "",
    status_line,
    ""
  )
  if (nzchar(run_log$headline))
    lines <- c(lines, run_log$headline, "")
  if (length(run_log$sample_lines) > 0) {
    lines <- c(lines,
               "## Who is in this analysis",
               "",
               paste0("- ", run_log$sample_lines),
               "")
  }
  if (length(run_log$model_lines) > 0) {
    lines <- c(lines,
               "## Regression model (Table 2, Figures 1 and 2)",
               "",
               run_log$model_lines,
               "")
  }
  if (length(notes) > 0) {
    lines <- c(lines, "## Things to be aware of", "", paste0("- ", notes), "")
  }
  if (nrow(steps) > 0) {
    lines <- c(lines,
               "## What was produced",
               "",
               "| Output | Status | Details |",
               "|---|---|---|")
    for (i in seq_len(nrow(steps))) {
      detail <- gsub("\\|", "/", gsub("\n", " ", steps$detail[i]))
      lines <- c(lines,
                 sprintf("| %s | %s | %s |", steps$output[i], steps$status[i], detail))
    }
    lines <- c(lines, "")
  }
  if (length(interp$other) > 0) {
    lines <- c(
      lines,
      "## Other technical messages",
      "",
      "These did not stop anything. They are kept here for the record.",
      "",
      paste0("- ", gsub("\n", " ", interp$other)),
      ""
    )
  }
  lines <- c(
    lines,
    "## Where to find the files",
    "",
    "- `tables/`: Table 1 and Table 2 (Word and CSV), formatted for reports.",
    "- `figures/`: Figures 1 to 3 (PNG).",
    "- `analysis_ready_data/`: plain numeric CSV files. These can be used in Power BI, QGIS, Excel, R or anything else.",
    ""
  )
  writeLines(lines, log_path, useBytes = FALSE)
  invisible(log_path)
}

# One calm summary per region in the console.
announce_region_result <- function(run_log, log_path) {
  steps <- run_log$steps
  n_ok <- sum(steps$status == "Produced")
  n_skipped <- sum(steps$status == "Skipped")
  n_failed <- sum(steps$status == "FAILED")
  has_notes <- length(run_log$cautions) > 0 ||
    length(run_log$captured) > 0 || n_skipped > 0
  message(
    sprintf(
      "[%s] Done: %d output(s) produced%s%s.",
      run_log$region_name,
      n_ok,
      if (n_skipped > 0)
        sprintf(", %d skipped", n_skipped)
      else
        "",
      if (n_failed > 0)
        sprintf(", %d could not be produced", n_failed)
      else
        ""
    )
  )
  if (n_failed == 0 && has_notes) {
    message("      Some notes were recorded. This is normal and nothing has crashed.")
  }
  message("      Read the plain-language summary here: ",
          console_path(log_path))
}

# ------------------------------------------------------------------------------
# 3. DATA LOADING & TYPE COERCION
# ------------------------------------------------------------------------------
message("Loading cleaned data: ", INPUT_CSV)
if (!file.exists(INPUT_CSV)) {
  stop(
    "Cleaned data file not found: ",
    INPUT_CSV,
    "\n",
    "Run zero_dose_etl_pipeline_national.py first with the matching SELECTIONS value."
  )
}
master_raw <- read.csv(INPUT_CSV)

# Stale-file guard: the Python script now keeps every child. Unknown
# vaccination status is counted as zero-dose (DHS convention) and recorded in
# `dose1_status_known`; unknown predictor values stay blank and are flagged in
# `model_sample` (1 = every predictor known, used by the complete-case sensitivity model). A cleaned
# file without these columns was made by an older version of the pipeline and
# uses DIFFERENT rules, so stop here instead of silently analysing it.
missing_contract_cols <- setdiff(c("dose1_status_known", "model_sample"), names(master_raw))
if (length(missing_contract_cols) > 0) {
  stop(
    "The cleaned data file does not contain: ",
    paste(missing_contract_cols, collapse = ", "),
    ", so it was made by an older version of the Python script.\n",
    "Re-run zero_dose_etl_pipeline_national.py with the matching SELECTIONS value, then run this script again."
  )
}
message("Data successfully loaded into memory (",
        nrow(master_raw),
        " records).")

# Confidence-interval method for every percentage (prevalence) in the outputs.
# "beta" keeps the interval inside 0-100% and still works when a group has 0% or
# 100% zero-dose children, where the plain (Wald) interval can go below 0 or above 100.
PROP_CI_METHOD <- "beta"

# Plain-language definition of the outcome, used in the Table 1 footer.
# It matches the fixed DHS rule in the Python script.
ZERO_DOSE_DEFINITION <- paste0(
  "Zero-Dose means the child had no first dose of the DPT/Pentavalent vaccine recorded on the vaccination card or reported by the mother. ",
  "Following the DHS convention, children whose vaccination status was unknown (don't know or missing) are counted as Zero-Dose."
)

# Companion definition, shown right after the Zero-Dose definition in Table 1.
VACCINATED_DEFINITION <- paste0(
  "Vaccinated means the child received a first dose of the DPT/Pentavalent vaccine, shown on the vaccination card ",
  "(with or without a date) or reported by the mother."
)

# ------------------------------------------------------------------------------
# DISTANCE-TO-FACILITY WORDING: the ONE place to change it.
# The survey question (v467d) asks the mother whether the DISTANCE to the health
# facility is a problem when she needs medical help. Codes 0 ("No problem") and
# 2 ("Not a big problem") form one group; code 1 ("Big problem") is the other.
# It is her own opinion, not a measured distance. The data column keeps its name
# (distance_barrier, coded 0/1) so nothing downstream breaks; only the words
# below appear in tables, figures and CSV files. Table 1, Table 2, the odds-ratio
# lookup, the forest plot and the persona figure all read from these constants.
# ------------------------------------------------------------------------------
DISTANCE_REF_LEVEL    <- "Not a big problem"
DISTANCE_REF_SHORT    <- "Not a big problem"
DISTANCE_RISK_LEVEL   <- "Big problem"
DISTANCE_LABEL        <- "Distance to Health Facility"
DISTANCE_COEF         <- paste0("distance_barrier", DISTANCE_RISK_LEVEL)  # the coefficient name R builds
DISTANCE_REPORT_LABEL <- paste0("Distance to Facility: ",
                                DISTANCE_RISK_LEVEL,
                                " (vs ",
                                DISTANCE_REF_SHORT,
                                ")")
DISTANCE_PERSONA_REF  <- "Distance Not a Big Problem"
DISTANCE_PERSONA_RISK <- "Distance a Big Problem"
# One short footnote, added under Table 1 and Table 2 whenever the factor is shown.
DISTANCE_NOTE <- paste0(
  "Note: ",
  DISTANCE_LABEL,
  " is the mother's own answer to whether distance is a problem when she needs medical help for herself, not a measured distance. \"",
  DISTANCE_REF_LEVEL,
  "\" includes mothers who answered \"No problem\"."
)

prepare_data <- function(df) {
  df %>%
    mutate(
      is_zero_dose = as.integer(as.character(is_zero_dose)),
      is_zero_dose_factor = factor(
        is_zero_dose,
        levels = c(0, 1),
        labels = c("Vaccinated", "Zero-Dose")
      ),
      maternal_education = factor(
        maternal_education,
        levels = c("No Education", "Primary", "Secondary", "Higher")
      ),
      wealth_index = factor(
        wealth_index,
        levels = c("Poorest", "Poorer", "Middle", "Richer", "Richest")
      ),
      state_code = factor(state_code),
      state_name = factor(state_name),
      zone_code = factor(zone_code),
      zone_name = factor(zone_name, levels = unname(ZONE_NAMES)),
      is_rural = factor(
        is_rural,
        levels = c(0, 1),
        labels = c("Urban", "Rural")
      ),
      distance_barrier = factor(
        distance_barrier,
        levels = c(0, 1),
        labels = c(DISTANCE_REF_LEVEL, DISTANCE_RISK_LEVEL)
      ),
      facility_delivery = factor(
        facility_delivery,
        levels = c(0, 1),
        labels = c("Home/Other", "Clinical Facility")
      ),
      received_anc = factor(
        received_anc,
        levels = c(0, 1),
        labels = c("No ANC", "Received ANC")
      ),
      is_female = factor(
        is_female,
        levels = c(0, 1),
        labels = c("Male", "Female")
      )
    )
}

master_data <- prepare_data(master_raw)

# ------------------------------------------------------------------------------
# 4. COMPLEX SURVEY DESIGN SPECIFICATION (REUSABLE BUILDER)
# ------------------------------------------------------------------------------
build_design <- function(data) {
  if (any(data$sample_weight <= 0, na.rm = TRUE)) {
    warning(
      "Survey design: non-positive weights detected. Review data quality and weight calculation."
    )
  }
  if (any(is.na(data$v023))) {
    warning(
      "Survey design: observations with missing strata codes detected. May affect variance estimates."
    )
  }
  
  design <- svydesign(
    ids = ~ v001,
    strata = ~ v023,
    weights = ~ sample_weight,
    data = data,
    nest = TRUE
  )
  
  if (!inherits(design, "survey.design")) {
    stop(
      "Survey design object initialization failed. Check data types and design parameters."
    )
  }
  design
}

master_design <- build_design(master_data)
message("QA: Survey design object validated successfully. Ready for design-based inference.")

# ------------------------------------------------------------------------------
# 5. PREDICTOR SET + DATA-SUFFICIENCY / SEPARATION DETECTION
#
# Two complementary checks, run before every regression fit:
#
#   a) check_cell_counts() - an ADVISORY warning layer. Flags any predictor
#      category with fewer than `min_cell` unweighted children (marginal
#      count, not crossed with outcome). These predictors are STILL fitted -
#      the warning just tells the reader their CI may be wide/unstable.
#
#   b) detect_separation() - the HARD exclusion layer. Cross-tabulates each
#      candidate predictor against the outcome (is_zero_dose) and flags any
#      predictor with a category that has ZERO cases in at least one outcome
#      group. This is the textbook diagnostic for (quasi-)complete separation
#      in logistic regression: that coefficient is not merely unstable, it is
#      mathematically non-identifiable from this sample. Only predictors
#      flagged here are DROPPED from the model formula for that region - a
#      scientifically grounded criterion (not an arbitrary minimum-count
#      cutoff), consistent with standard applied logistic-regression practice
#      for small/sparse subgroups.
# ------------------------------------------------------------------------------
ALL_PREDICTORS <- c(
  "maternal_education",
  "wealth_index",
  "is_rural",
  "distance_barrier",
  "facility_delivery",
  "received_anc",
  "is_female"
)

# Children whose value on a factor is unknown or was not asked are NEVER recoded
# to "No" and NEVER dropped from the main model: they form their own "Unknown"
# group (appended as the LAST level, so every reference category is unchanged).
# This keeps the model's N identical to every table's N.
UNKNOWN_LEVEL <- "Unknown"
with_unknown_level <- function(df, vars = ALL_PREDICTORS) {
  for (v in vars) {
    f <- df[[v]]
    if (anyNA(f)) {
      f <- factor(f, levels = c(levels(f), UNKNOWN_LEVEL))
      f[is.na(f)] <- UNKNOWN_LEVEL
      df[[v]] <- f
    }
  }
  df
}

# A coefficient beyond this magnitude on the log-odds scale (exp(10) ~= 22,026;
# exp(-10) ~= 0.0000454) is numerically degenerate, not a real effect size -
# no genuine sociodemographic predictor in this literature approaches that.
# This is the POST-FIT companion to detect_separation()'s pre-fit check: it
# catches separation that emerges from the JOINT combination of several
# predictors together, which a univariate predictor-by-outcome crosstab
# cannot detect on its own (see fit_stable_model(), Section 7).
SEPARATION_COEF_THRESHOLD <- 10

# Minimum events per coefficient: children in the rarer outcome group divided
# by the number of estimated coefficients (intercept not counted). A commonly
# used rule of thumb in logistic regression is 10 (Peduzzi et al., 1996). Below
# it the model is still fitted (down to MIN_EPV_FLOOR), but the analysis log
# carries a caution that estimates may be unstable.
MIN_EPV <- 10

# Advisory check: returns plain-language cautions (it no longer prints
# warnings). The caller records them in the region's analysis log. These
# predictors are STILL fitted; the caution only says estimates may be unstable.
check_cell_counts <- function(data, min_cell = 10) {
  notes <- character(0)
  for (v in ALL_PREDICTORS) {
    tab_all <- table(data[[v]], useNA = "no")
    tab_all <- tab_all[tab_all > 0]
    # The "Unknown" group does not count as a real group for the one-group test.
    tab <- tab_all[names(tab_all) != UNKNOWN_LEVEL]
    if (length(tab) < 2) {
      notes <- c(
        notes,
        sprintf(
          "%s has only one group in this sample, so its effect could not be estimated.",
          label_lookup[[v]]
        )
      )
      next
    }
    sparse <- tab_all[tab_all < min_cell]
    if (length(sparse) > 0) {
      notes <- c(
        notes,
        sprintf(
          "%s: very few children in %s. Results for these groups may be unstable (wide confidence intervals).",
          label_lookup[[v]],
          paste0(names(sparse), " (", as.integer(sparse), ")", collapse = ", ")
        )
      )
    }
  }
  notes
}

# Events per coefficient for a fitted model. Both outcome groups are counted and
# the SMALLER ratio is the one that matters. Returns NULL if it cannot be worked out.
check_events_per_coefficient <- function(model, data, min_epv = MIN_EPV) {
  outcome <- data$is_zero_dose[!is.na(data$is_zero_dose)]
  n_zero <- sum(outcome == 1)
  n_vacc <- sum(outcome == 0)
  n_coef <- sum(!is.na(coef(model))) - 1   # the intercept is not counted
  if (n_coef < 1)
    return(NULL)
  epv_zero <- n_zero / n_coef
  epv_vacc <- n_vacc / n_coef
  epv <- min(epv_zero, epv_vacc)
  below <- epv < min_epv
  verdict <- if (!below) {
    sprintf("The smaller value, %.1f, meets this rule of thumb.", epv)
  } else if (epv >= MIN_EPV_FLOOR) {
    sprintf(
      "The smaller value, %.1f, is below this rule of thumb but above this pipeline's minimum of %d, so the model was fitted. Interpret its estimates with caution.",
      epv,
      as.integer(MIN_EPV_FLOOR)
    )
  } else {
    sprintf(
      "The smaller value, %.1f, is below this rule of thumb and below this pipeline's usual minimum of %d. The model was fitted only because EPV_MODE is not \"collapse\". Interpret its estimates with great caution.",
      epv,
      as.integer(MIN_EPV_FLOOR)
    )
  }
  line <- sprintf(
    "Events per coefficient: %s Zero-Dose children (%.1f per coefficient) and %s Vaccinated children (%.1f per coefficient), for %d estimated coefficients. A commonly used rule of thumb in logistic regression is at least %d events per estimated coefficient (Peduzzi et al., 1996). %s",
    format(n_zero, big.mark = ","),
    epv_zero,
    format(n_vacc, big.mark = ","),
    epv_vacc,
    as.integer(n_coef),
    as.integer(min_epv),
    verdict
  )
  caution <- if (below)
    sprintf(
      "Only %.1f children in the smaller outcome group per estimated coefficient (rule of thumb: at least %d). The model was still fitted, but estimates may be unstable and confidence intervals wide. Interpret with caution.",
      epv,
      as.integer(min_epv)
    )
  else
    NULL
  list(
    epv = epv,
    below = below,
    line = line,
    caution = caution
  )
}

# Returns, for each predictor with a problem, a data frame of the affected
# categories: level, total children in that category, and which outcome group
# is EMPTY there ("Zero-Dose" or "Vaccinated"; NA if the category has no
# children at all).
detect_separation <- function(data, outcome_col = "is_zero_dose") {
  group_names <- c("0" = "Vaccinated", "1" = "Zero-Dose")
  issues <- list()
  for (v in ALL_PREDICTORS) {
    tab <- table(data[[v]], data[[outcome_col]], useNA = "no")
    # A small "Unknown" group must never remove the whole factor from the model.
    tab <- tab[rownames(tab) != UNKNOWN_LEVEL, , drop = FALSE]
    if (!any(tab == 0))
      next
    rows <- list()
    for (lvl in rownames(tab)) {
      zero_cols <- colnames(tab)[tab[lvl, ] == 0]
      if (length(zero_cols) == 0)
        next
      total <- sum(tab[lvl, ])
      rows[[length(rows) + 1]] <- data.frame(
        level = lvl,
        total = as.integer(total),
        empty_group = if (total == 0)
          NA_character_
        else
          group_names[[zero_cols[1]]],
        stringsAsFactors = FALSE
      )
    }
    issues[[v]] <- do.call(rbind, rows)
  }
  issues
}

# Plain-language exclusion wording. Built AFTER label_lookup is defined
# (Section 9) - only ever CALLED during orchestration, by which point it exists.
display_name_of <- function(v) {
  if (exists("label_lookup") &&
      v %in% names(label_lookup))
    label_lookup[[v]]
  else
    v
}

describe_separation_levels <- function(df) {
  parts <- ifelse(
    is.na(df$empty_group),
    sprintf("%s (no children in this group)", df$level),
    sprintf(
      "%s (%d %s, none were %s)",
      df$level,
      df$total,
      ifelse(df$total == 1, "child", "children"),
      df$empty_group
    )
  )
  paste(parts, collapse = "; ")
}

# One sentence per excluded factor, with counts, in everyday language.
exclusion_reasons <- function(separation, postfit_vars = character(0)) {
  reasons <- character(0)
  for (v in names(separation)) {
    reasons <- c(
      reasons,
      sprintf(
        "**%s**: the whole factor was left out because of its small groups: %s.",
        display_name_of(v),
        describe_separation_levels(separation[[v]])
      )
    )
  }
  for (v in setdiff(postfit_vars, names(separation))) {
    reasons <- c(
      reasons,
      sprintf(
        "**%s**: when combined with the other factors, the model gave unrealistically extreme results for it. This usually means the sample is too small.",
        display_name_of(v)
      )
    )
  }
  reasons
}

EXCLUSION_INTRO <- paste0(
  "A factor is left out when one of its groups has no Zero-Dose children (or no Vaccinated children), ",
  "because the model then cannot calculate a trustworthy effect for it."
)

# verbose = TRUE : full text (Word footer under Table 2).
# verbose = FALSE: one short line (captions under Figures 1 and 2).
# Returns NULL when nothing was excluded.
build_exclusion_note <- function(separation,
                                 postfit_vars = character(0),
                                 region_name = "this region",
                                 verbose = TRUE) {
  if (length(separation) == 0 &&
      length(postfit_vars) == 0)
    return(NULL)
  all_vars <- unique(c(names(separation), postfit_vars))
  
  if (verbose) {
    reasons <- gsub("\\*\\*", "", exclusion_reasons(separation, postfit_vars))
    paste0(
      "Note: Some factors were left out of ",
      region_name,
      "'s model because there were too few children in some groups ",
      "to measure their effect reliably. ",
      EXCLUSION_INTRO,
      " ",
      paste(reasons, collapse = " "),
      " See Table 1 for the descriptive statistics of these factors."
    )
  } else {
    paste0(
      "Left out of ",
      region_name,
      "'s model (too few children to measure their effect reliably): ",
      paste(vapply(
        all_vars, display_name_of, character(1)
      ), collapse = ", "),
      ". See the analysis log for details."
    )
  }
}

# ------------------------------------------------------------------------------
# 6. TABLE 1: WEIGHTED DESCRIPTIVE CHARACTERISTICS (REUSABLE)
# Every region in scope - each individually selected zone/state AND the
# pooled "_overview" (when 2+ regions are selected) - gets its OWN Table 1.
# A variable is only included if more than one level is actually present in
# the data passed in - e.g. for a single-state region, state_name is constant
# and dropped; zone_name is dropped unless the region spans more than one
# zone (only possible for "_overview").
# ------------------------------------------------------------------------------
build_table1 <- function(design, data, region_label) {
  message("Rendering weighted epidemiological Table 1 for '",
          region_label,
          "'...")
  
  candidate_vars <- c(
    "maternal_education",
    "wealth_index",
    "is_rural",
    "distance_barrier",
    "facility_delivery",
    "received_anc",
    "is_female",
    "zone_name",
    "state_name"
  )
  label_map <- list(
    maternal_education = "Maternal Education",
    wealth_index = "Household Wealth Quintile",
    is_rural = "Residential Locality",
    distance_barrier = DISTANCE_LABEL,
    facility_delivery = "Place of Delivery",
    received_anc = "Antenatal Care",
    is_female = "Child Sex",
    zone_name = "Geopolitical Zone",
    state_name = "State"
  )
  
  keep_vars <- candidate_vars[sapply(candidate_vars, function(v)
    dplyr::n_distinct(data[[v]], na.rm = TRUE) > 1)]
  label_list <- lapply(keep_vars, function(v)
    as.formula(paste0(v, " ~ \"", label_map[[v]], "\"")))
  
  # gtsummary reports "Chi-squared approximation may be incorrect" when some
  # groups are very small. That is a caution, not an error: it is caught here,
  # kept out of the console, footnoted under Table 1 and recorded in the log.
  captured_notes <- character(0)
  note_warning <- function(w) {
    captured_notes <<- c(captured_notes, conditionMessage(w))
    invokeRestart("muffleWarning")
  }
  note_message <- function(m) {
    txt <- conditionMessage(m)
    if (grepl(GTSUMMARY_NOTE_PATTERN, txt)) {
      captured_notes <<- c(captured_notes, txt)
      invokeRestart("muffleMessage")
    }
  }
  
  # Unweighted number of children in each outcome group, counted directly from
  # the rows used for this table (used for the column headers).
  n_by <- table(data$is_zero_dose_factor)
  
  # Children with an unknown value (blank) are shown as an ordinary "Unknown"
  # row INSIDE the percentages, like a DHS table: it gets the unweighted count
  # and the survey-weighted column percentage like every other row, so each
  # factor adds to 100% and to the column n. (A copy of the design is used so
  # that nothing else in the analysis changes.) The missing_stat argument is
  # kept only as a safeguard; no blank values remain in this copy.
  design_t1 <- design
  design_t1$variables <- with_unknown_level(design$variables, intersect(keep_vars, ALL_PREDICTORS))
  make_weighted_table1 <- function(missing_stat_value) {
    design_t1 %>%
      tbl_svysummary(
        by = is_zero_dose_factor,
        include = all_of(keep_vars),
        label = label_list,
        statistic = list(all_categorical() ~ "{n_unweighted} ({p}%)"),
        percent = "column",
        missing_stat = missing_stat_value
      ) %>%
      add_p() %>%
      bold_labels() %>%
      modify_header(
        label = "**Socio-demographic characteristics**",
        stat_1 = paste0("**Vaccinated**  \nn = ", n_by[["Vaccinated"]]),
        stat_2 = paste0("**Zero-Dose**  \nn = ", n_by[["Zero-Dose"]])
      ) %>%
      modify_footnote_header(footnote = "n = number of children (unweighted). % = survey-weighted column percentage.", columns = all_stat_cols())
  }
  weighted_table1 <- withCallingHandlers(tryCatch(
    make_weighted_table1("{N_miss_unweighted}"),
    error = function(e)
      make_weighted_table1("{N_miss}")
  ), warning = note_warning, message = note_message)
  
  
  weighted_table1_ft <- withCallingHandlers(weighted_table1 %>% as_flex_table(),
                                            warning = note_warning,
                                            message = note_message)
  
  weighted_table1_ft <- weighted_table1_ft %>% add_footer_lines(values = paste0("Note: ", ZERO_DOSE_DEFINITION)) %>%
    add_footer_lines(values = paste0("Note: ", VACCINATED_DEFINITION))
  if ("distance_barrier" %in% keep_vars) {
    weighted_table1_ft <- weighted_table1_ft %>% add_footer_lines(values = DISTANCE_NOTE)
  }
  
  # Unknown predictor values are kept in Table 1 (as an "Unknown" row) and in
  # the main regression (as a separate "Unknown" group, Table 2).
  unknown_vars <- keep_vars[vapply(keep_vars, function(v)
    any(is.na(data[[v]])), logical(1))]
  if (length(unknown_vars) > 0) {
    weighted_table1_ft <- weighted_table1_ft %>% add_footer_lines(
      values = paste0(
        "Note: ",
        UNKNOWN_LEVEL,
        " = value not reported or \"don't know\" (",
        paste(unlist(label_map[unknown_vars]), collapse = ", "),
        "). ",
        UNKNOWN_LEVEL,
        " is shown as its own row inside the percentages, so each factor adds to 100%, and the p-values include it. ",
        "These children are also in the regression model (Table 2), where they form a separate ",
        UNKNOWN_LEVEL,
        " group that is not shown in Table 2; its estimate is in adjusted_odds_ratios.csv."
      )
    )
  }
  
  approx_note <- NULL
  approx_msgs <- captured_notes[grepl(GTSUMMARY_NOTE_PATTERN, captured_notes)]
  if (length(approx_msgs) > 0) {
    flagged <- unique(unlist(lapply(approx_msgs, function(txt) {
      m <- regmatches(txt,
                      gregexpr("For variable .([A-Za-z_]+).", txt, perl = TRUE))[[1]]
      sub("For variable .([A-Za-z_]+).", "\\1", m, perl = TRUE)
    })))
    flagged_names <- unname(unlist(label_map[intersect(flagged, names(label_map))]))
    approx_note <- if (length(flagged_names) > 0) {
      sprintf(
        "Table 1 p-values for %s are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.",
        paste(flagged_names, collapse = ", ")
      )
    } else {
      "Some Table 1 p-values are approximate, because some groups contain very few children. Treat them as a guide, not an exact value."
    }
    weighted_table1_ft <- weighted_table1_ft %>% add_footer_lines(values = paste0("Note: ", approx_note))
  }
  other_notes <- captured_notes[!grepl(GTSUMMARY_NOTE_PATTERN, captured_notes)]
  
  save_as_docx(
    weighted_table1_ft,
    path = make_output_path(
      region_label,
      "tables",
      "Table_1_Weighted_Characteristics",
      "docx"
    )
  )
  message("SUCCESS: Table 1 Word exported (", region_label, ").")
  
  header <- weighted_table1$table_styling$header
  header_labels <- header$label
  names(header_labels) <- header$column
  header_labels <- gsub("\\*\\*", "", header_labels)
  header_labels <- gsub("\n", " ", header_labels)
  
  weighted_table1_data <- weighted_table1$table_body %>%
    select(label, starts_with("stat_"), p.value) %>%
    rename(Characteristics = label, P_Value = p.value)
  
  names(weighted_table1_data) <- ifelse(
    names(weighted_table1_data) %in% names(header_labels),
    header_labels[names(weighted_table1_data)],
    names(weighted_table1_data)
  )
  
  col_names <- names(weighted_table1_data)
  stat_cols <- grep("Vaccinated|Zero-Dose", col_names, value = TRUE)
  
  for (col in stat_cols) {
    n_col_name <- paste0(col, " (n)")
    pct_col_name <- paste0(col, " (%)")
    
    weighted_table1_data[[n_col_name]] <- sub("\\s*\\(.*\\)", "", weighted_table1_data[[col]])
    weighted_table1_data[[pct_col_name]] <- sub(".*\\((.*)%\\)", "\\1", weighted_table1_data[[col]])
    
    weighted_table1_data[[n_col_name]] <- ifelse(
      grepl("\\(", weighted_table1_data[[col]]),
      weighted_table1_data[[n_col_name]],
      weighted_table1_data[[col]]
    )
    weighted_table1_data[[pct_col_name]] <- ifelse(grepl("\\(", weighted_table1_data[[col]]),
                                                   weighted_table1_data[[pct_col_name]],
                                                   "")
  }
  
  csv_table1_data <- weighted_table1_data
  category_rows <- which(trimws(csv_table1_data$Characteristics) %in% unlist(label_map[keep_vars]))
  csv_table1_data$Category <- trimws(csv_table1_data$Characteristics)
  csv_table1_data$Characteristics <- ifelse(seq_len(nrow(csv_table1_data)) %in% category_rows,
                                            trimws(csv_table1_data$Characteristics),
                                            "")
  csv_table1_data$Category[seq_len(nrow(csv_table1_data)) %in% category_rows] <- ""
  
  for (i in seq_len(nrow(csv_table1_data))) {
    if (i > 1) {
      if (is.na(csv_table1_data$Characteristics[i]) ||
          csv_table1_data$Characteristics[i] == "") {
        csv_table1_data$Characteristics[i] <- csv_table1_data$Characteristics[i - 1]
      }
      if (is.na(csv_table1_data$P_Value[i]) ||
          csv_table1_data$P_Value[i] == "" ||
          csv_table1_data$P_Value[i] == "—") {
        csv_table1_data$P_Value[i] <- csv_table1_data$P_Value[i - 1]
      }
    }
  }
  
  csv_table1_data <- csv_table1_data[!(seq_len(nrow(csv_table1_data)) %in% category_rows), ]
  
  other_cols <- setdiff(names(csv_table1_data), c("Characteristics", "Category"))
  csv_table1_data <- csv_table1_data[, c("Characteristics", "Category", other_cols)]
  
  write.csv(
    csv_table1_data,
    file = make_output_path(
      region_label,
      "tables",
      "Table_1_Weighted_Characteristics",
      "csv"
    ),
    row.names = FALSE,
    na = ""
  )
  message("SUCCESS: Table 1 CSV exported (", region_label, ").")
  invisible(list(
    table = weighted_table1,
    approx_note = approx_note,
    notes = other_notes
  ))
}

# ------------------------------------------------------------------------------
# 7. MULTIVARIATE LOGISTIC REGRESSION (REUSABLE FITTER)
# Takes the predictor list to use for THIS region - the orchestration step
# computes this per-region via detect_separation(), dropping only predictors
# with a true zero-cell (complete separation) problem.
# ------------------------------------------------------------------------------
fit_zero_dose_model <- function(design, predictors) {
  formula_str <- paste("is_zero_dose ~", paste(predictors, collapse = " + "))
  svyglm(as.formula(formula_str),
         design = design,
         family = quasibinomial(link = "logit"))
}

# Maps one fitted dummy coefficient name (e.g. "maternal_educationPrimary")
# back to its parent predictor variable name ("maternal_education"), so an
# entire factor can be dropped as a unit, not one dummy level at a time.
coef_to_predictor <- function(coef_name, predictors) {
  matches <- predictors[sapply(predictors, function(p)
    startsWith(coef_name, p))]
  if (length(matches) == 0)
    return(NA_character_)
  matches[which.max(nchar(matches))]
}

# Fits the model, then checks every coefficient's magnitude AND standard
# error against SEPARATION_COEF_THRESHOLD. Either one blowing up is the
# numerical signature of (quasi-)complete separation that emerges from the
# JOINT combination of several predictors - something a pre-fit, univariate
# predictor-by-outcome crosstab (detect_separation()) cannot see on its own.
# Any predictor responsible for an offending coefficient is dropped as a
# whole and the model is refit, repeating until every remaining coefficient
# is sane or until no predictors remain. Returns the final model (or NULL if
# every predictor had to be dropped) plus which variables were kept/dropped.
fit_stable_model <- function(design, predictors, threshold = SEPARATION_COEF_THRESHOLD) {
  remaining <- predictors
  dropped <- character(0)
  
  repeat {
    if (length(remaining) == 0) {
      return(list(
        model = NULL,
        kept = remaining,
        dropped = dropped
      ))
    }
    
    model <- fit_zero_dose_model(design, remaining)
    est <- coef(model)
    se <- sqrt(diag(vcov(model)))
    # The "Unknown" group's own coefficient is never a reason to drop a factor.
    non_intercept <- names(est) != "(Intercept)" &
      !endsWith(names(est), UNKNOWN_LEVEL)
    bad_coef <- names(est)[non_intercept &
                             (abs(est) > threshold | se > threshold)]
    
    if (length(bad_coef) == 0) {
      return(list(
        model = model,
        kept = remaining,
        dropped = dropped
      ))
    }
    
    bad_vars <- unique(stats::na.omit(
      sapply(bad_coef, coef_to_predictor, predictors = remaining)
    ))
    if (length(bad_vars) == 0) {
      # Safety valve: couldn't map an offending coefficient back to a known
      # predictor - stop here (keep this fit) rather than loop forever.
      return(list(
        model = model,
        kept = remaining,
        dropped = dropped
      ))
    }
    
    dropped <- union(dropped, bad_vars)
    remaining <- setdiff(remaining, bad_vars)
  }
}

# ------------------------------------------------------------------------------
# 7b. MERGED CATEGORIES WHEN THE SAMPLE IS SMALL
#
# EPV_MODE = "collapse" (default). For every region the script works out events
# per coefficient: children in the smaller outcome group / estimated coefficients.
#   - MIN_EPV (10) or more: the original (unmerged) categories are used. Nothing is merged.
#   - Below MIN_EPV: neighbouring groups are merged (fixed order, listed below)
#     until the ratio reaches MIN_EPV or the merges run out. The MERGED model is
#     then the FINAL model: Table 2, Figure 1, Figure 2 and adjusted_odds_ratios
#     all use it. The model with the original categories is kept as a sensitivity
#     check (adjusted_odds_ratios_full_categories_<region>.csv).
#   - Still below MIN_EPV_FLOOR after every merge: no adjusted model is fitted.
#     Table 1, the prevalence files and the map are still produced.
# EPV_MODE = "warn": nothing is merged or skipped; the log only reports the ratio.
#
# Table 1 and the prevalence files always keep the standard DHS categories.
# The merges depend ONLY on counts, never on the estimates, and are the same for
# every analyst. Only neighbouring groups are merged; "Unknown" groups are left alone.
# ------------------------------------------------------------------------------
EPV_MODE <- "collapse"

# If, even after every merge, events per coefficient is still below this, NO
# adjusted regression is fitted for the region. 5 is a common lower limit in the
# literature; below it logistic models become unreliable.
MIN_EPV_FLOOR <- 5

# FALSE (default): figures are clean images with no explanatory text inside them
# (nobody can edit text in a PNG). The notes go to the Word tables and the
# analysis log instead. TRUE: the notes are printed under the figures as well.
FIGURE_NOTES_IN_IMAGE <- FALSE

EPV_COLLAPSE_STEPS <- list(
  list(
    var = "wealth_index",
    map = c(
      "Poorest" = "Poorest/Poorer",
      "Poorer" = "Poorest/Poorer",
      "Middle" = "Middle",
      "Richer" = "Richer/Richest",
      "Richest" = "Richer/Richest"
    ),
    text = "household wealth was merged from five groups into three (Poorest/Poorer, Middle, Richer/Richest)",
    note = "Household wealth: the five groups are combined into three (Poorest and Poorer; Middle; Richer and Richest)."
  ),
  list(
    var = "maternal_education",
    map = c(
      "No Education" = "No Education/Primary",
      "Primary" = "No Education/Primary",
      "Secondary" = "Secondary/Higher",
      "Higher" = "Secondary/Higher"
    ),
    text = "maternal education was merged from four groups into two (No Education/Primary, Secondary/Higher)",
    note = "Maternal education: the four groups are combined into two (No education and Primary; Secondary and Higher)."
  )
)

# Wording used for a factor once its groups are merged (labels, headings).
MERGED_SHORT_LABELS    <- c(maternal_education = "Maternal Education", wealth_index = "Wealth (quintiles combined)")
MERGED_CHARACTERISTICS <- c(wealth_index = "Household Wealth (quintiles combined)")
MERGED_TABLE_HEADINGS  <- c(wealth_index = "Wealth Index (quintiles combined)")

# Number of estimated coefficients for these predictors (intercept not counted).
count_model_coefficients <- function(df, predictors) {
  sum(vapply(predictors, function(v)
    max(nlevels(droplevels(
      df[[v]]
    )) - 1, 0), numeric(1)))
}

# Merges the groups of one factor according to a step's map. A factor that does
# not have the standard groups is returned unchanged.
apply_collapse_step <- function(df, step) {
  f <- df[[step$var]]
  if (is.null(f) || !all(names(step$map) %in% levels(f)))
    return(df)
  vals <- as.character(f)
  hit <- vals %in% names(step$map)
  vals[hit] <- unname(step$map[vals[hit]])
  new_levels <- unique(unname(step$map))
  if (UNKNOWN_LEVEL %in% levels(f))
    new_levels <- c(new_levels, UNKNOWN_LEVEL)
  df[[step$var]] <- factor(vals, levels = new_levels)
  df
}

# Applies the merges in order until events per coefficient reaches min_epv (or
# the steps run out). Returns the merged data, what was merged, and the new ratio.
build_collapsed_data <- function(df, predictors, min_epv = MIN_EPV) {
  outcome <- df$is_zero_dose[!is.na(df$is_zero_dose)]
  n_events <- min(sum(outcome == 1), sum(outcome == 0))
  n_coef_before <- count_model_coefficients(df, predictors)
  applied <- character(0)
  applied_notes <- character(0)
  merged_vars <- character(0)
  for (step in EPV_COLLAPSE_STEPS) {
    if (!(step$var %in% predictors))
      next
    if (n_events / count_model_coefficients(df, predictors) >= min_epv)
      break
    new_df <- apply_collapse_step(df, step)
    if (identical(new_df[[step$var]], df[[step$var]]))
      next
    df <- new_df
    applied <- c(applied, step$text)
    applied_notes <- c(applied_notes, step$note)
    merged_vars <- c(merged_vars, step$var)
  }
  list(
    data = df,
    applied = applied,
    applied_notes = applied_notes,
    merged_vars = merged_vars,
    n_events = n_events,
    n_coef_before = n_coef_before,
    epv_before = n_events / n_coef_before,
    n_coef = count_model_coefficients(df, predictors),
    epv = n_events / count_model_coefficients(df, predictors)
  )
}

# Applies the merges for the named factors only (used for the complete-case data,
# so it has the same groups as the final model).
apply_collapse_steps <- function(df, vars) {
  for (step in EPV_COLLAPSE_STEPS) {
    if (step$var %in% vars)
      df <- apply_collapse_step(df, step)
  }
  df
}

# One row per non-intercept coefficient of a merged model, with readable labels.
# Labels for factors that were NOT merged come from coef_lookup; labels for merged
# factors are built from the merged groups (the first group is the reference).
collapsed_label_table <- function(est,
                                  ci_matrix,
                                  vars_df,
                                  predictors,
                                  merged_vars) {
  rows <- lapply(setdiff(names(est), "(Intercept)"), function(cn) {
    v <- coef_to_predictor(cn, predictors)
    lvl <- substring(cn, nchar(v) + 1)
    known <- coef_lookup[coef_lookup$coef_name == cn, ]
    if (nrow(known) == 1 && !(v %in% merged_vars)) {
      chr <- unname(known$Characteristics)
      cat_name <- known$Category
      rl <- known$report_label
    } else {
      chr <- label_lookup[[v]]
      if (v %in% names(MERGED_CHARACTERISTICS))
        chr <- unname(MERGED_CHARACTERISTICS[[v]])
      short <- if (v %in% names(MERGED_SHORT_LABELS))
        unname(MERGED_SHORT_LABELS[[v]])
      else
        chr
      cat_name <- lvl
      rl <- paste0(short, ": ", lvl, " (vs ", levels(vars_df[[v]])[1], ")")
    }
    data.frame(
      Characteristics = chr,
      Category = cat_name,
      report_label = rl,
      aOR = exp(est[[cn]]),
      Lower = exp(ci_matrix[cn, 1]),
      Upper = exp(ci_matrix[cn, 2]),
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, rows)
}

export_collapsed_estimates <- function(est,
                                       ci_matrix,
                                       vars_df,
                                       predictors,
                                       merged_vars,
                                       region_label,
                                       file_stub = "adjusted_odds_ratios") {
  out <- collapsed_label_table(est, ci_matrix, vars_df, predictors, merged_vars)
  write.csv(out,
            make_output_path(
              region_label,
              file.path("analysis_ready_data", "model_estimates"),
              file_stub,
              "csv"
            ),
            row.names = FALSE)
  message(
    "SUCCESS: Odds ratio CSV with merged categories exported (",
    region_label,
    ", ",
    file_stub,
    ")."
  )
  invisible(out)
}

# Row headings for Table 2 when categories were merged (same wording as the standard Table 2).
TABLE2_HEADINGS <- c(
  maternal_education = "Maternal Education Level",
  wealth_index = "Wealth Index Quintile",
  is_rural = "Locality Type",
  distance_barrier = DISTANCE_LABEL,
  facility_delivery = "Clinical Care at Delivery",
  received_anc = "Received Antenatal Care (ANC)",
  is_female = "Gender of Child"
)

# Table 2 for a merged-categories model, built row by row from the model itself
# (not from fixed rows), so it follows whichever groups were merged. The first
# group of each factor is the reference. Unknown groups are not shown.
export_table2_collapsed <- function(model,
                                    vars_df,
                                    predictors,
                                    region_label,
                                    notes = NULL,
                                    merged_vars = character(0),
                                    file_stub = "Table_2_Zero_Dose_Regression_Results") {
  message("Building Table 2 (merged categories) for '",
          region_label,
          "'...")
  sm <- summary(model)$coefficients
  est <- sm[, 1]
  p_vals <- sm[, 4]
  ci_matrix <- confint(model)
  
  display <- character(0)
  csv_chr <- character(0)
  csv_cat <- character(0)
  a_col <- character(0)
  ci_col <- character(0)
  lo_col <- character(0)
  up_col <- character(0)
  p_col <- character(0)
  is_head <- logical(0)
  is_ref <- logical(0)
  push <- function(d, ch, ca, a, ci, lo, up, p, head, ref) {
    display <<- c(display, d)
    csv_chr <<- c(csv_chr, ch)
    csv_cat <<- c(csv_cat, ca)
    a_col <<- c(a_col, a)
    ci_col <<- c(ci_col, ci)
    lo_col <<- c(lo_col, lo)
    up_col <<- c(up_col, up)
    p_col <<- c(p_col, p)
    is_head <<- c(is_head, head)
    is_ref <<- c(is_ref, ref)
  }
  
  for (v in intersect(ALL_PREDICTORS, predictors)) {
    lv <- setdiff(levels(droplevels(vars_df[[v]])), UNKNOWN_LEVEL)
    if (length(lv) < 2)
      next
    heading <- unname(TABLE2_HEADINGS[[v]])
    if (v %in% merged_vars &&
        v %in% names(MERGED_TABLE_HEADINGS))
      heading <- unname(MERGED_TABLE_HEADINGS[[v]])
    push(heading, heading, "", "", "", "", "", "", TRUE, FALSE)
    push(
      paste0("  ", lv[1], " (Reference)"),
      heading,
      paste0(lv[1], " (Reference)"),
      "1.00 (Ref.)",
      "Reference",
      "Reference",
      "Reference",
      "Reference",
      FALSE,
      TRUE
    )
    for (lvl in lv[-1]) {
      st <- find_coef_stats(est, ci_matrix, p_vals, paste0(v, lvl))
      parts <- if (grepl(" — ", st$ci, fixed = TRUE))
        strsplit(st$ci, " — ", fixed = TRUE)[[1]]
      else
        c("", "")
      push(paste0("  ", lvl),
           heading,
           lvl,
           st$or,
           st$ci,
           parts[1],
           parts[2],
           st$p,
           FALSE,
           FALSE)
    }
  }
  if (length(display) == 0)
    stop("The merged model has no factors to tabulate.")
  
  table_data <- data.frame(
    Characteristics = display,
    aOR = a_col,
    CI_95 = ifelse(is_ref, "—", ci_col),
    P_Value = ifelse(is_ref, "—", p_col),
    stringsAsFactors = FALSE
  )
  ft <- flextable(table_data) %>%
    set_header_labels(
      Characteristics = "Characteristics / Predictor Variables",
      aOR = "Adjusted Odds Ratio (aOR)",
      CI_95 = "95% Confidence Interval (CI)",
      P_Value = "p-value"
    ) %>%
    align(j = 2:4,
          align = "center",
          part = "all") %>%
    padding(padding = 5, part = "all") %>%
    font(fontname = "Times New Roman", part = "all") %>%
    fontsize(size = 11, part = "all") %>%
    border_remove() %>%
    hline_top(border = fp_border(color = "black", width = 1.5)) %>%
    hline_bottom(border = fp_border(color = "black", width = 1.5)) %>%
    hline(i = 1, border = fp_border(color = "gray80", width = 0.5)) %>%
    bold(part = "header") %>%
    bold(i = which(is_head)) %>%
    autofit()
  for (nt in notes)
    ft <- ft %>% add_footer_lines(values = nt)
  
  save_as_docx(ft, path = make_output_path(region_label, "tables", file_stub, "docx"))
  message("SUCCESS: Table 2 (merged categories) Word exported (",
          region_label,
          ").")
  
  keep <- !is_head
  csv_data <- data.frame(
    Characteristics = csv_chr[keep],
    Category = csv_cat[keep],
    aOR = a_col[keep],
    CI_95 = ci_col[keep],
    `Lower CI_95` = lo_col[keep],
    `Upper CI_95` = up_col[keep],
    P_Value = p_col[keep],
    check.names = FALSE,
    stringsAsFactors = FALSE
  )
  write.csv(
    csv_data,
    file = make_output_path(region_label, "tables", file_stub, "csv"),
    row.names = FALSE,
    na = "",
    fileEncoding = "UTF-8"
  )
  message("SUCCESS: Table 2 (merged categories) CSV exported (",
          region_label,
          ").")
  invisible(NULL)
}

# Forest-plot helpers (used by both forest-plot builders).
# Long row labels are wrapped so they do not squeeze the plot: the "(vs ...)"
# part goes on its own line and any line over `width` characters is wrapped.
wrap_forest_label <- function(x, width = 38) {
  vapply(as.character(x), function(s) {
    s <- sub(" \\(vs ", "\n(vs ", s)
    parts <- strsplit(s, "\n", fixed = TRUE)[[1]]
    paste(unlist(lapply(parts, function(p)
      strwrap(p, width = width))), collapse = "\n")
  }, character(1), USE.NAMES = FALSE)
}
# Axis marks that are equally spaced on the log scale (each is double the
# previous one), so the grid looks even. Marks beyond the label column are left out.
forest_axis_breaks <- function(y_lo, label_x) {
  candidate <- 2^(-8:10)
  candidate[candidate >= y_lo & candidate <= label_x]
}
forest_axis_labels <- function(b)
  formatC(b, format = "g", digits = 3)

# Figure 1 for a merged-categories model. `lab_df` is the table
# returned by export_collapsed_estimates() (one row per non-intercept coefficient,
# in the same order). Unknown groups are not drawn.
export_forest_plot_collapsed <- function(est,
                                         ci_matrix,
                                         lab_df,
                                         vars_df,
                                         predictors,
                                         region_label,
                                         subtitle_text,
                                         caption_text = NULL,
                                         file_stub = "Figure_1_Forest_Plot") {
  message("Generating Figure 1: forest plot (merged categories) for '",
          region_label,
          "'...")
  if (!is.null(caption_text))
    caption_text <- paste(strwrap(caption_text, width = 130), collapse = "\n")
  coef_names <- setdiff(names(est), "(Intercept)")
  forest_data <- data.frame(
    Predictor = coef_names,
    CleanLabel = lab_df$report_label,
    aOR = exp(est[coef_names]),
    Lower = exp(ci_matrix[coef_names, 1]),
    Upper = exp(ci_matrix[coef_names, 2]),
    stringsAsFactors = FALSE
  )
  forest_data <- forest_data[!endsWith(forest_data$Predictor, UNKNOWN_LEVEL), ]
  
  # Same vertical order as Figure 1: last factor at the bottom, higher groups above lower ones.
  logical_order <- character(0)
  for (v in rev(intersect(ALL_PREDICTORS, predictors))) {
    lv <- setdiff(levels(droplevels(vars_df[[v]])), UNKNOWN_LEVEL)
    if (length(lv) < 2)
      next
    coefs_v <- paste0(v, rev(lv[-1]))
    logical_order <- c(logical_order, forest_data$CleanLabel[match(coefs_v, forest_data$Predictor)])
  }
  logical_order <- logical_order[!is.na(logical_order)]
  forest_data$CleanLabel <- factor(forest_data$CleanLabel, levels = logical_order)
  
  usable <- is.finite(forest_data$aOR) &
    is.finite(forest_data$Lower) & is.finite(forest_data$Upper) &
    forest_data$Lower > 0 & !is.na(forest_data$CleanLabel)
  forest_data <- forest_data[usable, ]
  forest_data$TextLabel <- sprintf("%.2f (%.2f, %.2f)",
                                   forest_data$aOR,
                                   forest_data$Lower,
                                   forest_data$Upper)
  n_rows <- nrow(forest_data)
  if (n_rows == 0)
    stop("The merged model has no estimable coefficients to plot.")
  
  label_x <- max(3.8, max(forest_data$Upper) * 1.25)
  y_lo <- min(0.07, min(forest_data$Lower) / 1.25)
  y_hi <- label_x * 1.8
  axis_breaks <- forest_axis_breaks(y_lo, label_x)
  
  forest_plot <- ggplot(forest_data, aes(x = CleanLabel, y = aOR)) +
    geom_vline(
      xintercept = seq_len(n_rows),
      color = "gray96",
      linewidth = 0.5
    ) +
    geom_hline(
      yintercept = 1.0,
      linetype = "dashed",
      color = "#d9534f",
      linewidth = 0.9
    ) +
    geom_errorbar(
      aes(ymin = Lower, ymax = Upper),
      width = 0.22,
      color = "#2c3e50",
      linewidth = 0.8
    ) +
    geom_point(color = "#1f4e78", size = 3.5) +
    geom_text(
      aes(y = label_x, label = TextLabel),
      hjust = 0,
      size = 3.3,
      fontface = "bold",
      color = "gray25"
    ) +
    scale_y_log10(breaks = axis_breaks, labels = forest_axis_labels) +
    scale_x_discrete(labels = wrap_forest_label) +
    coord_flip(ylim = c(y_lo, y_hi)) +
    labs(
      title = "Multivariate Adjusted Odds Ratios (aOR) for Zero-Dose Status",
      subtitle = paste0("Survey-Weighted Logistic Regression (", subtitle_text, ")"),
      x = "Sociodemographic & Obstetric Predictors",
      y = "Adjusted Odds Ratio (Log Scale with 95% CI)",
      caption = caption_text
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = 0.92,
      hjust = 1,
      label = "<-- Decreased Odds (Protective)",
      color = "#2e7d32",
      size = 3.0,
      fontface = "bold"
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = 1.09,
      hjust = 0,
      label = "Increased Odds (Risk) -->",
      color = "#c62828",
      size = 3.0,
      fontface = "bold"
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = label_x,
      hjust = 0,
      label = "aOR (95% CI)",
      color = "black",
      size = 3.2,
      fontface = "bold"
    ) +
    theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(
        face = "bold",
        size = 13,
        color = "#1f4e78",
        margin = margin(b = 6)
      ),
      plot.subtitle = element_text(
        face = "italic",
        size = 10,
        color = "gray30",
        margin = margin(b = 15)
      ),
      plot.caption = element_text(
        size = 8.5,
        color = "gray40",
        hjust = 0,
        margin = margin(t = 10)
      ),
      plot.caption.position = "plot",
      axis.title.x = element_text(face = "bold", margin = margin(t = 12)),
      axis.title.y = element_text(face = "bold", margin = margin(r = 15)),
      axis.text.y = element_text(
        face = "bold",
        color = "gray20",
        size = 9,
        lineheight = 0.9
      ),
      axis.text.x = element_text(face = "bold", color = "gray25"),
      panel.grid.major.x = element_line(
        color = "gray88",
        linetype = "dashed",
        linewidth = 0.5
      ),
      panel.grid.major.y = element_blank(),
      panel.grid.minor = element_blank(),
      panel.border = element_rect(
        color = "gray80",
        fill = NA,
        linewidth = 0.5
      )
    )
  ggsave(
    make_output_path(region_label, "figures", file_stub, "png"),
    plot = forest_plot,
    width = 11.5,
    height = 6.5,
    dpi = 300
  )
  message("SUCCESS: Figure 1 (merged categories) saved (",
          region_label,
          ").")
  invisible(NULL)
}

# ------------------------------------------------------------------------------
# 8. TABLE 2 EXTRACTOR (DYNAMIC EXPORT TO MS WORD & CSV) - REUSABLE
# Reference rows are explicitly labeled "1.00 (Ref.)" and "Reference" (not left
# blank or NA). A predictor dropped from the model (see Section 5/7) simply
# will not appear in `est`, so find_coef_stats() naturally reports "-" for its
# rows - and an exclusion_note (when present) is attached as a Word footer and
# is also written into the region's analysis log (.md), so the "-" is
# explained, not silent.
# ------------------------------------------------------------------------------
find_coef_stats <- function(est, ci_matrix, p_vals, exact_name) {
  idx <- which(names(est) == exact_name)
  if (length(idx) == 0) {
    return(list(or = "-", ci = "-", p = "-"))
  }
  if (length(idx) > 1)
    stop(paste("Duplicate coefficient name:", exact_name))
  
  or_val <- exp(est[idx])
  lo_val <- exp(ci_matrix[idx, 1])
  up_val <- exp(ci_matrix[idx, 2])
  p_val <- p_vals[idx]
  
  if (is.na(or_val) ||
      is.na(lo_val) || is.na(up_val) || is.na(p_val)) {
    return(list(or = "-", ci = "-", p = "-"))
  }
  
  list(
    or = sprintf("%.2f", or_val),
    ci = sprintf("%.2f — %.2f", lo_val, up_val),
    p  = if (p_val < 0.001)
      "<0.001"
    else
      sprintf("%.3f", p_val)
  )
}

export_table2 <- function(model, region_label, exclusion_note = NULL) {
  message("Extracting survey regression model statistics for '",
          region_label,
          "'...")
  
  model_summary <- summary(model)
  coef_matrix <- model_summary$coefficients
  ci_matrix <- confint(model)
  est <- coef_matrix[, 1]
  p_vals <- coef_matrix[, 4]
  
  fcs <- function(name)
    find_coef_stats(est, ci_matrix, p_vals, name)
  # A factor that is not in the model has no reference group to show.
  ref_or <- function(prefix)
    if (any(startsWith(names(est), prefix)))
      "1.00 (Ref.)"
  else
    "Not in model"
  
  p_edu <- fcs("maternal_educationPrimary")
  s_edu <- fcs("maternal_educationSecondary")
  h_edu <- fcs("maternal_educationHigher")
  poo_w <- fcs("wealth_indexPoorer")
  mid_w <- fcs("wealth_indexMiddle")
  ric_w <- fcs("wealth_indexRicher")
  rcst_w <- fcs("wealth_indexRichest")
  rur_loc <- fcs("is_ruralRural")
  dist_bar <- fcs(DISTANCE_COEF)
  fac_del <- fcs("facility_deliveryClinical Facility")
  anc <- fcs("received_ancReceived ANC")
  fem_ch <- fcs("is_femaleFemale")
  
  table_data <- data.frame(
    Characteristics = c(
      "Maternal Education Level",
      "  No Education (Reference)",
      "  Primary Education",
      "  Secondary Education",
      "  Higher Education",
      "Wealth Index Quintile",
      "  Poorest (Reference)",
      "  Poorer",
      "  Middle",
      "  Richer",
      "  Richest",
      "Locality Type",
      "  Urban (Reference)",
      "  Rural Locality",
      DISTANCE_LABEL,
      paste0("  ", DISTANCE_REF_LEVEL, " (Reference)"),
      paste0("  ", DISTANCE_RISK_LEVEL),
      "Clinical Care at Delivery",
      "  Home/Other (Reference)",
      "  Clinical Facility",
      "Received Antenatal Care (ANC)",
      "No ANC (Reference)",
      "Received ANC",
      "Gender of Child",
      "  Male (Reference)",
      " Female Child"
    ),
    aOR = c(
      "",
      ref_or("maternal_education"),
      p_edu$or,
      s_edu$or,
      h_edu$or,
      "",
      ref_or("wealth_index"),
      poo_w$or,
      mid_w$or,
      ric_w$or,
      rcst_w$or,
      "",
      ref_or("is_rural"),
      rur_loc$or,
      "",
      ref_or("distance_barrier"),
      dist_bar$or,
      "",
      ref_or("facility_delivery"),
      fac_del$or,
      "",
      ref_or("received_anc"),
      anc$or,
      "",
      ref_or("is_female"),
      fem_ch$or
    ),
    CI_95 = c(
      "",
      "—",
      p_edu$ci,
      s_edu$ci,
      h_edu$ci,
      "",
      "—",
      poo_w$ci,
      mid_w$ci,
      ric_w$ci,
      rcst_w$ci,
      "",
      "—",
      rur_loc$ci,
      "",
      "—",
      dist_bar$ci,
      "",
      "—",
      fac_del$ci,
      "",
      "—",
      anc$ci,
      "",
      "—",
      fem_ch$ci
    ),
    P_Value = c(
      "",
      "—",
      p_edu$p,
      s_edu$p,
      h_edu$p,
      "",
      "—",
      poo_w$p,
      mid_w$p,
      ric_w$p,
      rcst_w$p,
      "",
      "—",
      rur_loc$p,
      "",
      "—",
      dist_bar$p,
      "",
      "—",
      fac_del$p,
      "",
      "—",
      anc$p,
      "",
      "—",
      fem_ch$p
    ),
    stringsAsFactors = FALSE
  )
  
  ft <- flextable(table_data) %>%
    set_header_labels(
      Characteristics = "Characteristics / Predictor Variables",
      aOR = "Adjusted Odds Ratio (aOR)",
      CI_95 = "95% Confidence Interval (CI)",
      P_Value = "p-value"
    ) %>%
    align(j = 2:4,
          align = "center",
          part = "all") %>%
    padding(padding = 5, part = "all") %>%
    font(fontname = "Times New Roman", part = "all") %>%
    fontsize(size = 11, part = "all") %>%
    border_remove() %>%
    hline_top(border = fp_border(color = "black", width = 1.5)) %>%
    hline_bottom(border = fp_border(color = "black", width = 1.5)) %>%
    hline(i = 1, border = fp_border(color = "gray80", width = 0.5)) %>%
    bold(part = "header") %>%
    bold(i = c(1, 6, 12, 15, 18, 21, 24)) %>%
    padding(
      j = 1,
      i = c(2:5, 7:11, 13:14, 16:17, 19:20, 22:23, 25:26),
      padding.left = 15
    ) %>%
    autofit()
  
  if (!is.null(exclusion_note)) {
    ft <- ft %>% add_footer_lines(values = exclusion_note)
  }
  
  save_as_docx(
    ft,
    path = make_output_path(
      region_label,
      "tables",
      "Table_2_Zero_Dose_Regression_Results",
      "docx"
    )
  )
  message("SUCCESS: Table 2 Word exported (", region_label, ").")
  
  
  ci_split <- t(sapply(as.character(table_data$CI_95), function(x) {
    if (grepl(" — ", x, fixed = TRUE)) {
      strsplit(x, " — ", fixed = TRUE)[[1]]
    } else {
      c("", "")
    }
  }))
  table_data$`Lower CI_95` <- ci_split[, 1]
  table_data$`Upper CI_95` <- ci_split[, 2]
  
  ci_col_pos <- which(names(table_data) == "CI_95")
  table_data <- table_data[, c(
    1:(ci_col_pos - 1),
    ci_col_pos,
    match("Lower CI_95", names(table_data)),
    match("Upper CI_95", names(table_data)),
    (ci_col_pos + 1):(ncol(table_data) - 2)
  )]
  
  csv_table_data <- table_data
  category_rows <- c(1, 6, 12, 15, 18, 21, 24)
  csv_table_data$Category <- trimws(csv_table_data$Characteristics)
  csv_table_data$Characteristics <- ifelse(seq_len(nrow(csv_table_data)) %in% category_rows,
                                           trimws(csv_table_data$Characteristics),
                                           "")
  csv_table_data$Category[seq_len(nrow(csv_table_data)) %in% category_rows] <- ""
  
  for (i in seq_len(nrow(csv_table_data))) {
    if (i > 1 && csv_table_data$Characteristics[i] == "") {
      csv_table_data$Characteristics[i] <- csv_table_data$Characteristics[i - 1]
    }
  }
  
  csv_table_data <- csv_table_data[!(seq_len(nrow(csv_table_data)) %in% category_rows), ]
  
  # Reference-category rows (aOR = "1.00 (Ref.)") have no valid CI or p-value
  # to report, since nothing is being tested against itself.
  ref_rows <- csv_table_data$aOR == "1.00 (Ref.)"
  csv_table_data$CI_95[ref_rows] <- "Reference"
  csv_table_data$`Lower CI_95`[ref_rows] <- "Reference"
  csv_table_data$`Upper CI_95`[ref_rows] <- "Reference"
  csv_table_data$P_Value[ref_rows] <- "Reference"
  
  csv_table_data <- csv_table_data[, c(
    "Characteristics",
    "Category",
    "aOR",
    "CI_95",
    "Lower CI_95",
    "Upper CI_95",
    "P_Value"
  )]
  
  write.csv(
    csv_table_data,
    file = make_output_path(
      region_label,
      "tables",
      "Table_2_Zero_Dose_Regression_Results",
      "csv"
    ),
    row.names = FALSE,
    na = "",
    fileEncoding = "UTF-8"
  )
  message("SUCCESS: Table 2 CSV exported (", region_label, ").")
  
  list(est = est, ci_matrix = ci_matrix)
}

# ------------------------------------------------------------------------------
# 9. MASTER COEFFICIENT LOOKUP (static - coefficient NAMES never change across
# regions, since factor levels are fixed explicitly in prepare_data()) + POWER
# BI PREVALENCE EXPORT (REUSABLE)
# ------------------------------------------------------------------------------
label_lookup <- c(
  maternal_education = "Maternal Education Level",
  wealth_index = "Household Wealth Quintile",
  is_rural = "Residential Locality",
  distance_barrier = DISTANCE_LABEL,
  facility_delivery = "Clinical Care at Delivery",
  received_anc = "Received Antenatal Care (ANC)",
  is_female = "Gender of Child",
  state_name = "State",
  zone_name = "Geopolitical Zone"
)

coef_lookup <- tibble::tribble(
  ~ coef_name,
  ~ var_name,
  ~ Category,
  ~ report_label,
  "maternal_educationPrimary",
  "maternal_education",
  "Primary",
  "Maternal Education: Primary (vs No Edu)",
  "maternal_educationSecondary",
  "maternal_education",
  "Secondary",
  "Maternal Education: Secondary (vs No Edu)",
  "maternal_educationHigher",
  "maternal_education",
  "Higher",
  "Maternal Education: Higher (vs No Edu)",
  "wealth_indexPoorer",
  "wealth_index",
  "Poorer",
  "Wealth Quintile: Poorer (vs Poorest)",
  "wealth_indexMiddle",
  "wealth_index",
  "Middle",
  "Wealth Quintile: Middle (vs Poorest)",
  "wealth_indexRicher",
  "wealth_index",
  "Richer",
  "Wealth Quintile: Richer (vs Poorest)",
  "wealth_indexRichest",
  "wealth_index",
  "Richest",
  "Wealth Quintile: Richest (vs Poorest)",
  "is_ruralRural",
  "is_rural",
  "Rural",
  "Rural Locality (vs Urban)",
  DISTANCE_COEF,
  "distance_barrier",
  DISTANCE_RISK_LEVEL,
  DISTANCE_REPORT_LABEL,
  "facility_deliveryClinical Facility",
  "facility_delivery",
  "Clinical Facility",
  "Clinical Facility Delivery (vs Home/Other)",
  "received_ancReceived ANC",
  "received_anc",
  "Received ANC",
  "Received ANC (vs No ANC)",
  "is_femaleFemale",
  "is_female",
  "Female",
  "Female Child (vs Male)",
  # "Unknown" groups (value unknown or not asked): listed in the odds-ratio CSV
  # for transparency, never drawn in the forest plot and never interpreted.
  paste0("maternal_education", UNKNOWN_LEVEL),
  "maternal_education",
  UNKNOWN_LEVEL,
  paste0("Maternal Education: ", UNKNOWN_LEVEL, " (vs No Edu)"),
  paste0("wealth_index", UNKNOWN_LEVEL),
  "wealth_index",
  UNKNOWN_LEVEL,
  paste0("Wealth Quintile: ", UNKNOWN_LEVEL, " (vs Poorest)"),
  paste0("is_rural", UNKNOWN_LEVEL),
  "is_rural",
  UNKNOWN_LEVEL,
  paste0("Rural Locality: ", UNKNOWN_LEVEL, " (vs Urban)"),
  paste0("distance_barrier", UNKNOWN_LEVEL),
  "distance_barrier",
  UNKNOWN_LEVEL,
  paste0(
    "Distance to Facility: ",
    UNKNOWN_LEVEL,
    " (vs ",
    DISTANCE_REF_SHORT,
    ")"
  ),
  paste0("facility_delivery", UNKNOWN_LEVEL),
  "facility_delivery",
  UNKNOWN_LEVEL,
  paste0("Clinical Facility Delivery: ", UNKNOWN_LEVEL, " (vs Home/Other)"),
  paste0("received_anc", UNKNOWN_LEVEL),
  "received_anc",
  UNKNOWN_LEVEL,
  paste0("ANC: ", UNKNOWN_LEVEL, " - not asked or don't know (vs No ANC)"),
  paste0("is_female", UNKNOWN_LEVEL),
  "is_female",
  UNKNOWN_LEVEL,
  paste0("Female Child: ", UNKNOWN_LEVEL, " (vs Male)")
) %>%
  mutate(Characteristics = label_lookup[var_name])

export_prevalence_pbi <- function(design, data, region_label) {
  vars <- c(
    "maternal_education",
    "wealth_index",
    "is_rural",
    "distance_barrier",
    "facility_delivery",
    "received_anc",
    "is_female"
  )
  for (extra_var in c("zone_name", "state_name")) {
    if (dplyr::n_distinct(data[[extra_var]], na.rm = TRUE) > 1)
      vars <- c(vars, extra_var)
  }
  
  prev_long <- lapply(vars, function(v) {
    # Children with an unknown value are shown as their own "Unknown" group
    # (not silently dropped), so every row of this file sums to the full sample.
    d <- design
    f <- d$variables[[v]]
    if (anyNA(f)) {
      f <- factor(f, levels = c(levels(f), UNKNOWN_LEVEL))
      f[is.na(f)] <- UNKNOWN_LEVEL
      d$variables[[v]] <- f
    }
    d %>%
      as_survey() %>%
      group_by(Category = .data[[v]]) %>%
      summarize(
        zero_dose_pct = survey_mean(
          is_zero_dose,
          vartype = "ci",
          proportion = TRUE,
          prop_method = PROP_CI_METHOD
        ) * 100,
        n = unweighted(n())
      ) %>%
      mutate(
        # Safety net: a percentage can never be below 0 or above 100.
        zero_dose_pct_low = pmax(zero_dose_pct_low, 0),
        zero_dose_pct_upp = pmin(zero_dose_pct_upp, 100),
        Category = as.character(Category),
        Characteristic = label_lookup[[v]],
        .before = 1
      )
  }) %>% bind_rows()
  
  write.csv(
    prev_long,
    make_output_path(
      region_label,
      file.path("analysis_ready_data", "prevalence"),
      "prevalence_by_characteristic",
      "csv"
    ),
    row.names = FALSE
  )
  invisible(prev_long)
}

export_forest_plot_data <- function(est, ci_matrix, region_label, file_stub = "adjusted_odds_ratios") {
  # Only coefficients that exist in THIS region's model. A predictor left out
  # for separation has no coefficients; looping over the full lookup table
  # was what made Kwara's export crash with "subscript out of bounds".
  available <- coef_lookup %>% filter(coef_name %in% names(est))
  if (nrow(available) == 0)
    stop("The model has no estimable coefficients to export.")
  
  forest_pbi <- available %>%
    rowwise() %>%
    mutate(
      aOR   = exp(est[[coef_name]]),
      Lower = exp(ci_matrix[coef_name, 1]),
      Upper = exp(ci_matrix[coef_name, 2])
    ) %>%
    ungroup() %>%
    select(Characteristics, Category, report_label, aOR, Lower, Upper)
  
  write.csv(
    forest_pbi,
    make_output_path(
      region_label,
      file.path("analysis_ready_data", "model_estimates"),
      file_stub,
      "csv"
    ),
    row.names = FALSE
  )
  message("SUCCESS: Adjusted odds ratio CSV exported (",
          region_label,
          ", ",
          file_stub,
          ").")
}

# ------------------------------------------------------------------------------
# 10. FIGURE 1: FOREST PLOT (REUSABLE)
# A predictor dropped for complete separation simply has no matching rows in
# `est` and is cleanly absent from the plot (never drawn as a broken/zero bar)
# - the exclusion_note explains why in a caption underneath.
# ------------------------------------------------------------------------------
export_forest_plot <- function(est,
                               ci_matrix,
                               region_label,
                               subtitle_text,
                               exclusion_caption = NULL) {
  message("Generating Figure 1: Forest Plot for '", region_label, "'...")
  
  forest_data <- data.frame(
    Predictor = names(est),
    aOR = exp(est),
    Lower = exp(ci_matrix[, 1]),
    Upper = exp(ci_matrix[, 2])
  )
  forest_data <- forest_data[forest_data$Predictor != "(Intercept)", ]
  # "Unknown" groups are not drawn (their estimates are not interpreted).
  forest_data <- forest_data[!endsWith(forest_data$Predictor, UNKNOWN_LEVEL), ]
  
  forest_data$CleanLabel <- coef_lookup$report_label[match(forest_data$Predictor, coef_lookup$coef_name)]
  
  unmapped_predictors <- forest_data$Predictor[is.na(forest_data$CleanLabel)]
  if (length(unmapped_predictors) > 0) {
    warning(
      sprintf(
        "Forest plot (%s): unmapped coefficient(s) detected: %s. Add to coef_lookup table.",
        region_label,
        paste(unmapped_predictors, collapse = ", ")
      )
    )
  }
  
  logical_order <- c(
    "Female Child (vs Male)",
    "Received ANC (vs No ANC)",
    "Clinical Facility Delivery (vs Home/Other)",
    DISTANCE_REPORT_LABEL,
    "Rural Locality (vs Urban)",
    "Wealth Quintile: Richest (vs Poorest)",
    "Wealth Quintile: Richer (vs Poorest)",
    "Wealth Quintile: Middle (vs Poorest)",
    "Wealth Quintile: Poorer (vs Poorest)",
    "Maternal Education: Higher (vs No Edu)",
    "Maternal Education: Secondary (vs No Edu)",
    "Maternal Education: Primary (vs No Edu)"
  )
  forest_data$CleanLabel <- factor(forest_data$CleanLabel, levels = logical_order)
  
  usable <- is.finite(forest_data$aOR) &
    is.finite(forest_data$Lower) &
    is.finite(forest_data$Upper) & forest_data$Lower > 0
  forest_data <- forest_data[usable, ]
  
  forest_data$TextLabel <- sprintf("%.2f (%.2f, %.2f)",
                                   forest_data$aOR,
                                   forest_data$Lower,
                                   forest_data$Upper)
  
  n_rows <- nrow(forest_data)
  if (n_rows == 0)
    stop("The model has no estimable coefficients to plot.")
  
  # The axis follows the data instead of a fixed 0.07-6.0 range, so no
  # estimate is silently removed from the figure (sparse regions can have
  # very wide confidence intervals). The label column sits just to the right
  # of the widest interval.
  label_x <- max(3.8, max(forest_data$Upper) * 1.25)
  y_lo <- min(0.07, min(forest_data$Lower) / 1.25)
  y_hi <- label_x * 1.8
  axis_breaks <- forest_axis_breaks(y_lo, label_x)
  
  forest_plot <- ggplot(forest_data, aes(x = CleanLabel, y = aOR)) +
    geom_vline(
      xintercept = seq_len(n_rows),
      color = "gray96",
      linewidth = 0.5
    ) +
    geom_hline(
      yintercept = 1.0,
      linetype = "dashed",
      color = "#d9534f",
      linewidth = 0.9
    ) +
    geom_errorbar(
      aes(ymin = Lower, ymax = Upper),
      width = 0.22,
      color = "#2c3e50",
      linewidth = 0.8
    ) +
    geom_point(color = "#1f4e78", size = 3.5) +
    geom_text(
      aes(y = label_x, label = TextLabel),
      hjust = 0,
      size = 3.3,
      fontface = "bold",
      color = "gray25"
    ) +
    scale_y_log10(breaks = axis_breaks, labels = forest_axis_labels) +
    scale_x_discrete(labels = wrap_forest_label) +
    coord_flip(ylim = c(y_lo, y_hi)) +
    labs(
      title = "Multivariate Adjusted Odds Ratios (aOR) for Zero-Dose Status",
      subtitle = paste0("Survey-Weighted Logistic Regression (", subtitle_text, ")"),
      x = "Sociodemographic & Obstetric Predictors",
      y = "Adjusted Odds Ratio (Log Scale with 95% CI)",
      caption = exclusion_caption
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = 0.92,
      hjust = 1,
      label = "<-- Decreased Odds (Protective)",
      color = "#2e7d32",
      size = 3.0,
      fontface = "bold"
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = 1.09,
      hjust = 0,
      label = "Increased Odds (Risk) -->",
      color = "#c62828",
      size = 3.0,
      fontface = "bold"
    ) +
    annotate(
      "text",
      x = n_rows + 0.5,
      y = label_x,
      hjust = 0,
      label = "aOR (95% CI)",
      color = "black",
      size = 3.2,
      fontface = "bold"
    ) +
    theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(
        face = "bold",
        size = 13,
        color = "#1f4e78",
        margin = margin(b = 6)
      ),
      plot.subtitle = element_text(
        face = "italic",
        size = 10,
        color = "gray30",
        margin = margin(b = 15)
      ),
      plot.caption = element_text(
        size = 8.5,
        color = "gray40",
        hjust = 0,
        margin = margin(t = 10)
      ),
      axis.title.x = element_text(face = "bold", margin = margin(t = 12)),
      axis.title.y = element_text(face = "bold", margin = margin(r = 15)),
      axis.text.y = element_text(
        face = "bold",
        color = "gray20",
        size = 9,
        lineheight = 0.9
      ),
      axis.text.x = element_text(face = "bold", color = "gray25"),
      panel.grid.major.x = element_line(
        color = "gray88",
        linetype = "dashed",
        linewidth = 0.5
      ),
      panel.grid.major.y = element_blank(),
      panel.grid.minor = element_blank(),
      panel.border = element_rect(
        color = "gray80",
        fill = NA,
        linewidth = 0.5
      )
    )
  
  ggsave(
    make_output_path(region_label, "figures", "Figure_1_Forest_Plot", "png"),
    plot = forest_plot,
    width = 11.5,
    height = 6.5,
    dpi = 300
  )
  message("SUCCESS: Figure 1 saved (", region_label, ").")
}

# ------------------------------------------------------------------------------
# 11. FIGURE 2: COMPOUND VULNERABILITY SPECTRUM (REUSABLE)
# ------------------------------------------------------------------------------
# Personas carry NO numbers: the descriptive name identifies each profile and
# the bars are sorted by predicted probability, so the order itself carries
# the meaning. Only characteristics that are actually IN this region's model
# are shown in the labels (a factor left out for separation cannot
# differentiate personas). If fewer than 3 distinct profiles remain, the
# figure is skipped rather than drawn misleadingly.
export_personas <- function(model,
                            region_label,
                            region_name,
                            exclusion_caption = NULL,
                            merged_steps = NULL) {
  message("Generating Figure 2: Vulnerability Spectrum for '",
          region_label,
          "'...")
  
  model_vars <- all.vars(formula(model))[-1]
  label_order <- c(
    "is_rural",
    "wealth_index",
    "maternal_education",
    "distance_barrier",
    "received_anc",
    "facility_delivery"
  )
  shown_vars <- intersect(label_order, model_vars)
  
  persona_defs <- data.frame(
    persona = c(
      "Advantaged Baseline",
      "Simple Rural Disadvantage",
      "Compounded Social Exclusion",
      "Triple Jeopardy"
    ),
    maternal_education = c("Higher", "Higher", "No Education", "No Education"),
    wealth_index = c("Richest", "Poorest", "Poorest", "Poorest"),
    is_rural = c("Urban", "Rural", "Rural", "Rural"),
    distance_barrier = c(
      DISTANCE_REF_LEVEL,
      DISTANCE_REF_LEVEL,
      DISTANCE_REF_LEVEL,
      DISTANCE_RISK_LEVEL
    ),
    facility_delivery = c(
      "Clinical Facility",
      "Clinical Facility",
      "Clinical Facility",
      "Home/Other"
    ),
    received_anc = c("Received ANC", "Received ANC", "No ANC", "No ANC"),
    is_female = rep("Female", 4),
    stringsAsFactors = FALSE
  )
  
  # If groups were merged in the model, the personas use the merged groups
  # (for example "Higher" becomes "Secondary/Higher").
  for (st in merged_steps) {
    if (st$var %in% names(persona_defs))
      persona_defs[[st$var]] <- unname(st$map[persona_defs[[st$var]]])
  }
  persona_levels <- function(var, default) {
    st <- Filter(function(s)
      s$var == var, merged_steps)
    if (length(st) == 1)
      unique(unname(st[[1]]$map))
    else
      default
  }
  
  if (length(shown_vars) == 0) {
    return(
      list(skipped_reason = "None of the characteristics used to describe the personas are in this model.")
    )
  }
  profile_key <- apply(persona_defs[, shown_vars, drop = FALSE], 1, paste, collapse = "|")
  if (length(unique(profile_key)) < 3) {
    return(list(
      skipped_reason = sprintf(
        "Too few distinct profiles: after the factors left out of the model, only %d different profile(s) remain (at least 3 are needed for a meaningful figure).",
        length(unique(profile_key))
      )
    ))
  }
  
  display_text <- function(var, value) {
    if (var == "maternal_education") {
      if (value == "No Education")
        "No Education"
      else if (value == "No Education/Primary")
        "No/Primary Education"
      else
        paste(value, "Education")
    } else if (var == "facility_delivery") {
      if (value == "Clinical Facility")
        "Facility Delivery"
      else
        value
    } else if (var == "distance_barrier") {
      if (value == DISTANCE_RISK_LEVEL)
        DISTANCE_PERSONA_RISK
      else
        DISTANCE_PERSONA_REF
    } else {
      value
    }
  }
  
  profile_text <- vapply(seq_len(nrow(persona_defs)), function(i) {
    parts <- vapply(shown_vars, function(v)
      display_text(v, persona_defs[[v]][i]), character(1))
    paste(parts, collapse = ", ")
  }, character(1))
  
  wrapped_text <- vapply(seq_len(nrow(persona_defs)), function(i) {
    parts <- vapply(shown_vars, function(v)
      display_text(v, persona_defs[[v]][i]), character(1))
    chunks <- split(parts, ceiling(seq_along(parts) / 3))
    paste(vapply(chunks, paste, character(1), collapse = ", "), collapse = ", \n")
  }, character(1))
  
  persona_profiles <- data.frame(
    maternal_education = factor(
      persona_defs$maternal_education,
      levels = persona_levels(
        "maternal_education",
        c("No Education", "Primary", "Secondary", "Higher")
      )
    ),
    wealth_index = factor(persona_defs$wealth_index, levels = persona_levels(
      "wealth_index",
      c("Poorest", "Poorer", "Middle", "Richer", "Richest")
    )),
    is_rural = factor(persona_defs$is_rural, levels = c("Urban", "Rural")),
    distance_barrier = factor(
      persona_defs$distance_barrier,
      levels = c(DISTANCE_REF_LEVEL, DISTANCE_RISK_LEVEL)
    ),
    facility_delivery = factor(
      persona_defs$facility_delivery,
      levels = c("Home/Other", "Clinical Facility")
    ),
    received_anc = factor(persona_defs$received_anc, levels = c("No ANC", "Received ANC")),
    is_female = factor(persona_defs$is_female, levels = c("Male", "Female")),
    Persona = persona_defs$persona,
    Profile = profile_text,
    PersonaName = paste0(persona_defs$persona, "\n(", wrapped_text, ")"),
    stringsAsFactors = FALSE
  )
  
  predictions <- predict(model, newdata = persona_profiles, type = "response")
  persona_profiles$Probability <- as.vector(predictions)
  
  # Personas that look identical once the excluded factors are removed get
  # the same estimate - say so on the figure instead of leaving it unexplained.
  tie_note <- NULL
  dup_keys <- unique(profile_key[duplicated(profile_key)])
  if (length(dup_keys) > 0) {
    tied <- persona_defs$persona[profile_key %in% dup_keys]
    tie_note <- paste0(
      "Note: ",
      paste(tied, collapse = " and "),
      " have identical characteristics once the excluded factors are removed, so they share the same estimate."
    )
  }
  caption_text <- if (FIGURE_NOTES_IN_IMAGE)
    paste(c(exclusion_caption, tie_note), collapse = "\n")
  else
    ""
  if (!nzchar(caption_text))
    caption_text <- NULL
  
  risk_plot <- ggplot(persona_profiles, aes(x = reorder(PersonaName, Probability), y = Probability * 100)) +
    geom_bar(
      stat = "identity",
      aes(fill = Probability),
      width = 0.52,
      show.legend = FALSE
    ) +
    geom_text(
      aes(label = sprintf("%.1f%%", Probability * 100)),
      hjust = -0.2,
      fontface = "bold",
      size = 3.8,
      color = "gray15"
    ) +
    scale_fill_gradient(low = "#b2c8f1", high = "#b30000") +
    scale_y_continuous(limits = c(0, 108), expand = c(0, 0)) +
    coord_flip() +
    labs(
      title = "The Compounding Vulnerability Spectrum",
      subtitle = "Predicted Probability of Zero-Dose Status by Intersecting Risk Profiles",
      x = "Sociodemographic & Obstetric Personas",
      y = "Predicted Probability of Being Zero-Dose (%)",
      caption = caption_text
    ) +
    theme_minimal(base_size = 11) +
    theme(
      plot.title = element_text(
        face = "bold",
        size = 13,
        color = "#1f4e78",
        margin = margin(b = 6)
      ),
      plot.subtitle = element_text(
        face = "italic",
        size = 10,
        color = "gray30",
        margin = margin(b = 15)
      ),
      plot.caption = element_text(
        size = 8.5,
        color = "gray40",
        hjust = 0,
        margin = margin(t = 10)
      ),
      axis.title.x = element_text(face = "bold", margin = margin(t = 12)),
      axis.title.y = element_text(face = "bold", margin = margin(r = 15)),
      axis.text.y = element_text(
        face = "bold",
        size = 9,
        color = "gray20",
        lineheight = 1.15
      ),
      axis.text.x = element_text(face = "bold", color = "gray25"),
      panel.grid.major.x = element_line(color = "gray92", linetype = "dotted"),
      panel.grid.major.y = element_blank(),
      panel.border = element_rect(
        color = "gray80",
        fill = NA,
        linewidth = 0.5
      )
    )
  
  ggsave(
    make_output_path(
      region_label,
      "figures",
      "Figure_2_Risk_Vulnerability_Spectrum",
      "png"
    ),
    plot = risk_plot,
    width = 11.5,
    height = 6.5,
    dpi = 300
  )
  message("SUCCESS: Figure 2 saved (", region_label, ").")
  
  # Analysis-ready CSV: no line breaks in names, sorted lowest to highest.
  persona_csv <- persona_profiles[order(persona_profiles$Probability), ]
  persona_csv$PersonaName <- NULL
  persona_csv$Probability_pct <- persona_csv$Probability * 100
  persona_csv$Rank_low_to_high <- rank(persona_csv$Probability, ties.method = "min")
  persona_csv <- persona_csv[, c(
    "Persona",
    "Profile",
    "Probability",
    "Probability_pct",
    "Rank_low_to_high",
    setdiff(
      names(persona_csv),
      c(
        "Persona",
        "Profile",
        "Probability",
        "Probability_pct",
        "Rank_low_to_high"
      )
    )
  )]
  write.csv(
    persona_csv,
    file = make_output_path(
      region_label,
      file.path("analysis_ready_data", "model_estimates"),
      "predicted_probabilities_by_persona",
      "csv"
    ),
    row.names = FALSE,
    na = ""
  )
  message("SUCCESS: Persona probability CSV exported (",
          region_label,
          ").")
  invisible(list(tie_note = tie_note))
}

# ------------------------------------------------------------------------------
# 12. STATE-LEVEL SURVEY AGGREGATION + FIGURE 3 SPATIAL MAP (REUSABLE)
# Split in two so a map problem can never block the data files:
#   export_state_rates()    -> spatial CSV + overall prevalence CSVs
#   draw_prevalence_map()   -> Figure 3
# The map data is ALWAYS the full 37-state national shapefile; states with no
# row in this region's state_stats are drawn in flat neutral gray. The VIEWPORT
# is cropped to a padded bounding box around just the analyzed state(s), so a
# small region (e.g. one state) renders legibly while neighboring gray states
# stay visible at the edges for context. A "national" run's bounding box
# already spans all of Nigeria. Labels use ggrepel so none are silently
# dropped on overlap.
# ------------------------------------------------------------------------------
export_state_rates <- function(design, region_label, region_title) {
  message("Generating Survey-Weighted Zero-Dose spatial dataset for '",
          region_label,
          "'...")
  
  state_stats <- design %>%
    as_survey() %>%
    group_by(state_code) %>%
    summarize(
      weighted_mean = survey_mean(is_zero_dose, na.rm = TRUE),
      total_children_sampled = n(),
      actual_zero_dose_cases = sum(is_zero_dose == 1, na.rm = TRUE)
    ) %>%
    mutate(
      zero_dose_percentage = round(weighted_mean * 100, 2),
      zero_dose_se_percentage = round(weighted_mean_se * 100, 2),
      state_code_char = as.character(state_code),
      state_name = ifelse(
        state_code_char %in% names(STATE_NAMES),
        STATE_NAMES[state_code_char],
        state_code_char
      )
    ) %>%
    select(
      state_code,
      state_name,
      zero_dose_percentage,
      zero_dose_se_percentage,
      total_children_sampled,
      actual_zero_dose_cases
    )
  
  write.csv(
    state_stats,
    file = make_output_path(
      region_label,
      file.path("analysis_ready_data", "spatial"),
      "zero_dose_rates_by_state",
      "csv"
    ),
    row.names = FALSE,
    na = ""
  )
  message("SUCCESS: State-level rates CSV exported (", region_label, ").")
  
  overall_prevalence <- svymean( ~ is_zero_dose, design)
  overall_prevalence_df <- data.frame(
    Indicator = paste0(region_title, " Zero-Dose Prevalence"),
    Prevalence = as.numeric(coef(overall_prevalence)) * 100,
    SE = as.numeric(SE(overall_prevalence)) * 100
  )
  write.csv(
    overall_prevalence_df,
    file = make_output_path(
      region_label,
      file.path("analysis_ready_data", "prevalence"),
      "overall_prevalence",
      "csv"
    ),
    row.names = FALSE,
    na = ""
  )
  
  overall_summary <- design %>%
    as_survey() %>%
    summarize(
      n_unweighted = unweighted(n()),
      N_weighted = survey_total(vartype = NULL),
      zero_dose_pct = survey_mean(
        is_zero_dose,
        vartype = "ci",
        proportion = TRUE,
        prop_method = PROP_CI_METHOD
      ) * 100,
      vaccinated_pct = 100 - zero_dose_pct
    ) %>%
    mutate(
      zero_dose_pct_low = pmax(zero_dose_pct_low, 0),
      zero_dose_pct_upp = pmin(zero_dose_pct_upp, 100)
    )
  write.csv(
    overall_summary,
    file = make_output_path(
      region_label,
      file.path("analysis_ready_data", "prevalence"),
      "overall_summary",
      "csv"
    ),
    row.names = FALSE,
    na = ""
  )
  message("SUCCESS: Overall prevalence/summary exported (",
          region_label,
          ").")
  
  invisible(state_stats)
}

draw_prevalence_map <- function(state_stats, region_label, region_title) {
  shp_path <- here("data", "raw", "boundaries", "nga_admin1.shp")
  if (!file.exists(shp_path)) {
    return(list(
      skipped_reason = paste0("Shapefile not found at ", console_path(shp_path), ".")
    ))
  }
  nigeria_shp <- st_read(shp_path, quiet = TRUE) %>% mutate(join_key = tolower(adm1_name))
  state_stats_join <- state_stats %>% mutate(join_key = tolower(state_name))
  
  shp_merged <- nigeria_shp %>% left_join(state_stats_join, by = "join_key")
  
  analyzed <- shp_merged %>% filter(!is.na(zero_dose_percentage))
  has_unanalyzed <- nrow(analyzed) < nrow(shp_merged)
  
  # Viewport: padded bounding box around the analyzed state(s). Padding =
  # max(15% of that bbox's own width/height, a fixed 0.8-degree minimum).
  bb <- sf::st_bbox(analyzed)
  bb_width <- max(bb["xmax"] - bb["xmin"], 0.1)
  bb_height <- max(bb["ymax"] - bb["ymin"], 0.1)
  pad_x <- max(0.15 * bb_width, 0.8)
  pad_y <- max(0.15 * bb_height, 0.8)
  
  spatial_map <- ggplot(data = shp_merged) +
    geom_sf(aes(fill = zero_dose_percentage),
            color = "white",
            linewidth = 0.4) +
    ggrepel::geom_text_repel(
      data = analyzed,
      aes(label = adm1_name, geometry = geometry),
      stat = "sf_coordinates",
      size = 3.3,
      fontface = "bold",
      color = "black",
      min.segment.length = 0,
      segment.color = "gray40",
      max.overlaps = Inf,
      seed = 42
    ) +
    scale_fill_distiller(
      palette = "YlOrRd",
      direction = 1,
      name = "Zero-Dose %",
      na.value = "gray85"
    ) +
    guides(fill = guide_colorbar(
      frame.colour = "black",
      frame.linewidth = 1,
      ticks.colour = "black"
    )) +
    coord_sf(
      xlim = c(bb["xmin"] - pad_x, bb["xmax"] + pad_x),
      ylim = c(bb["ymin"] - pad_y, bb["ymax"] + pad_y),
      expand = FALSE
    ) +
    theme_void() +
    theme(
      panel.background = element_rect(fill = "white", color = NA),
      plot.background = element_rect(fill = "white", color = NA),
      panel.border = element_rect(
        color = "black",
        fill = NA,
        linetype = "dotted",
        linewidth = 1
      ),
      plot.title = element_text(
        face = "bold",
        size = 18,
        color = "black",
        margin = margin(b = 10)
      ),
      plot.subtitle = element_text(
        size = 14,
        color = "gray30",
        margin = margin(b = 15)
      ),
      plot.caption = element_text(
        size = 9,
        color = "gray40",
        hjust = 0,
        margin = margin(t = 10)
      ),
      legend.position = "right",
      legend.title = element_text(face = "bold")
    ) +
    labs(
      title = "Prevalence of Zero-Dose Status among Children by State",
      subtitle = region_title,
      caption = if (has_unanalyzed)
        "Gray states are outside the current analysis scope (not included in this run)."
      else
        NULL
    )
  
  ggsave(
    make_output_path(
      region_label,
      "figures",
      "Figure_3_Spatial_Prevalence_Map",
      "png"
    ),
    plot = spatial_map,
    width = 11,
    height = 7,
    dpi = 300
  )
  message("SUCCESS: Figure 3 saved (", region_label, ").")
  invisible(NULL)
}

# ==============================================================================
# 13. ORCHESTRATION
#
#   - "_overview" (pooled Table 1 + map across the COMBINED selection) is only
#     produced when 2+ regions are in scope (a national run, or an explicit
#     multi-select of several zones/states).
#   - EVERY individually selected unit gets Table 1, the state-level rates,
#     Figure 3 and the prevalence CSVs (purely descriptive - never depend on
#     the regression, so they are produced even if modeling must be skipped).
#   - Table 2 / Figure 1 / Figure 2 / adjusted-odds-ratio CSV are produced from
#     a REDUCED model when predictors have to be left out; the exclusion is
#     explained in the Word footer, the figure captions and the region's
#     analysis log. If EVERY predictor is unusable, the regression is skipped
#     with a clear explanation.
#   - EVERY region (including skipped ones and the overview) gets an analysis
#     log .md, even when everything worked. Each output step is isolated, so
#     one failure never blocks the others.
# ==============================================================================

write_run_manifest <- function() {
  sel_json <- if (identical(SELECTIONS, "national")) {
    "\"national\""
  } else {
    paste0("[", paste(sapply(SELECTIONS, function(s) {
      sprintf("{\"type\": \"%s\", \"code\": %d}",
              s$type,
              as.integer(s$code))
    }), collapse = ", "), "]")
  }
  pkg_versions <- vapply(required_packages, function(p)
    as.character(utils::packageVersion(p)), character(1))
  pkg_json <- paste0("    \"",
                     names(pkg_versions),
                     "\": \"",
                     pkg_versions,
                     "\"",
                     collapse = ",\n")
  json <- paste0(
    "{\n",
    "  \"selections\": ",
    sel_json,
    ",\n",
    "  \"run_label\": \"",
    OUTPUT_LABEL,
    "\",\n",
    "  \"input_file\": \"",
    basename(INPUT_CSV),
    "\",\n",
    "  \"records_in_input\": ",
    nrow(master_raw),
    ",\n",
    "  \"model_sample_rule\": \"Main regression, all tables, prevalence files and maps use every child (unknown predictor values form a separate Unknown group). A complete-case sensitivity model uses children with every predictor known (model_sample == 1).\",\n",
    "  \"zero_dose_definition\": \"DHS convention: vaccinated if h3 or h51 shows receipt (codes 1, 2, 3); otherwise zero-dose, including don't know, missing and blank. No child is dropped for unknown status.\",\n",
    "  \"run_date\": \"",
    format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"),
    "\",\n",
    "  \"r_version\": \"",
    R.version.string,
    "\",\n",
    "  \"package_versions\": {\n",
    pkg_json,
    "\n  }\n",
    "}\n"
  )
  run_dir <- here("outputs", RUN_DIR_LABEL)
  dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
  writeLines(json, file.path(run_dir, "run_manifest.json"))
}

write_outputs_readme <- function() {
  readme <- c(
    "# Outputs guide",
    "",
    "Everything under `outputs/` is a RESULT of the pipeline. Child-level data stays in `data/` and should not be shared.",
    "",
    "```",
    "outputs/",
    "  data_missingness_summary/   missing-data audit (from the Python script)",
    "  <run_label>/                one folder per selection, so runs never overwrite each other",
    "    run_manifest.json         the selection, date and package versions used",
    "    _combined/                pooled results (only when 2+ regions are selected)",
    "    <region>/                 one folder per state or zone",
    "      tables/                 Table 1 and Table 2 (.docx and .csv)",
    "      figures/                Figures 1-3 (.png)",
    "      analysis_note/          <region>_analysis_log.md  (read this first)",
    "      analysis_ready_data/    plain numeric CSVs",
    "        prevalence/  model_estimates/  spatial/",
    "```",
    "",
    "## Which files are for what?",
    "",
    "- **`analysis_note/`**: a plain-language log of what was produced, what was left out and why. Read it first.",
    "- **`tables/`**: formatted for reading in reports. The CSVs contain text such as `Reference`, `1.00 (Ref.)` and `<0.001`, so they are NOT meant for calculations or dashboards.",
    "- **`analysis_ready_data/`**: plain numbers, ready for Power BI, QGIS, Excel, R or any other tool. These are not specific to any one tool.",
    "- **`figures/`**: images for papers and slides.",
    "",
    "## Reading the results",
    "",
    "- **`Unknown` is a real group, not a missing value.** A child whose answer for a factor was \"don't know\" or not asked is kept and shown as its own `Unknown` row (Table 1, the prevalence files and the model). Nobody is dropped for an unknown predictor value, so the numbers match the DHS tables.",
    "- **Table 2 and the forest plot leave `Unknown` out.** Its estimate is not interpreted. It is still in `analysis_ready_data/model_estimates/adjusted_odds_ratios_<region>.csv`, and the Table 2 footnote says so.",
    "- **`adjusted_odds_ratios_complete_case_<region>.csv` is the sensitivity model.** It is the same model fitted only on children with every factor known. Compare it with the main model to see whether the `Unknown` groups change the conclusions.",
    "- **Column meanings** for every CSV are listed in `docs/OUTPUTS_SCHEMA.md` in the repository.",
    ""
  )
  dir.create(here("outputs"),
             recursive = TRUE,
             showWarnings = FALSE)
  writeLines(readme, here("outputs", "README.md"))
}

# ---- Model section (Table 2, Figures 1 and 2, adjusted odds ratios) ----------
run_model_section <- function(run_log,
                              design,
                              data,
                              label,
                              region_name,
                              display_title) {
  model_steps <- c(
    "Table 2: regression results (Word + CSV)",
    "Figure 1: forest plot",
    "Adjusted odds ratios (CSV)",
    "Figure 2: vulnerability spectrum",
    "Complete-case sensitivity model (CSV)"
  )
  skip_model_steps <- function(reason) {
    for (s in model_steps)
      add_step(run_log, s, "Skipped", reason)
  }
  
  # MAIN model: every child, the same N as every table. A value that is unknown
  # or was not asked becomes its own "Unknown" group (never recoded to "No").
  # `design` itself is left untouched: it is used below, unchanged, for the
  # complete-case sensitivity model (model_sample == 1).
  model_data <- with_unknown_level(data)
  model_design <- design
  model_design$variables <- with_unknown_level(design$variables)
  n_all_children <- nrow(data)
  n_model_children <- nrow(model_data)
  n_complete_case <- sum(data$model_sample == 1, na.rm = TRUE)
  n_left_out <- n_all_children - n_complete_case
  
  sample_note <- NULL
  if (n_left_out > 0) {
    unknown_counts <- vapply(ALL_PREDICTORS, function(v)
      sum(is.na(data[[v]])), numeric(1))
    unknown_counts <- unknown_counts[unknown_counts > 0]
    unknown_text <- paste0(vapply(names(unknown_counts), display_name_of, character(1)),
                           " (",
                           unknown_counts,
                           ")",
                           collapse = ", ")
    unknown_note_text <- paste0(
      unknown_counts,
      ifelse(unknown_counts == 1, " child has", " children have"),
      " an unknown status for \"",
      vapply(names(unknown_counts), display_name_of, character(1)),
      "\"",
      collapse = "; "
    )
    run_log$sample_lines <- c(
      run_log$sample_lines,
      sprintf(
        "All %s children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: %s (a child can be unknown on more than one). A complete-case model (%s children, every factor known) is also fitted as a sensitivity check.",
        format(n_all_children, big.mark = ","),
        unknown_text,
        format(n_complete_case, big.mark = ",")
      )
    )
    sample_note <- sprintf(
      "Note: The model includes all %s children. %s, and they form a separate \"%s\" group. Their estimates are not shown or interpreted here (they are in adjusted_odds_ratios.csv). A complete-case model (%s children) is provided as a sensitivity check.",
      format(n_all_children, big.mark = ","),
      unknown_note_text,
      UNKNOWN_LEVEL,
      format(n_complete_case, big.mark = ",")
    )
  } else {
    run_log$sample_lines <- c(
      run_log$sample_lines,
      sprintf(
        "All %s children are included in the regression model.",
        format(n_all_children, big.mark = ",")
      )
    )
  }
  
  if (n_model_children < 30) {
    run_log$headline <- sprintf(
      "**No regression model was fitted for %s.** Only %d children were available, and at least 30 are needed.",
      region_name,
      n_model_children
    )
    skip_model_steps("Fewer than 30 children available for the model.")
    return(invisible(NULL))
  }
  
  add_caution(run_log, check_cell_counts(model_data))
  separation_all <- detect_separation(model_data)
  
  # Rescue merge (EPV_MODE = "collapse" only): a factor with an empty group
  # (no Zero-Dose or no Vaccinated children) would be left out of the model.
  # If its groups can be merged (see EPV_COLLAPSE_STEPS) and the merged groups
  # are no longer empty, the factor is kept, with the merged groups.
  rescue_vars <- character(0)
  if (identical(EPV_MODE, "collapse") &&
      length(separation_all) > 0) {
    for (step in EPV_COLLAPSE_STEPS) {
      v <- step$var
      if (!(v %in% names(separation_all)))
        next
      trial <- apply_collapse_step(model_design$variables, step)
      if (identical(trial[[v]], model_design$variables[[v]]))
        next   # no standard groups to merge
      if (v %in% names(detect_separation(trial)))
        next               # still an empty group after merging
      rescue_vars <- c(rescue_vars, v)
    }
  }
  
  # Merge plan for a given set of rescued factors.
  make_plan <- function(rescued) {
    kept <- setdiff(ALL_PREDICTORS, setdiff(names(separation_all), rescued))
    base_df <- apply_collapse_steps(model_design$variables, rescued)
    p <- build_collapsed_data(base_df, kept)
    orig_kept <- setdiff(kept, rescued)    # the model the pipeline would fit with the original groups
    p$n_coef_before <- count_model_coefficients(model_design$variables, orig_kept)
    p$epv_before <- p$n_events / p$n_coef_before
    p$epv_after_rescue <- p$n_events / count_model_coefficients(base_df, kept)
    p$rescued_vars <- rescued
    p$ladder_applied <- p$applied
    p$merged_vars <- c(rescued, p$merged_vars)
    p
  }
  
  plan <- NULL
  if (identical(EPV_MODE, "collapse")) {
    plan <- tryCatch(
      make_plan(rescue_vars),
      error = function(e)
        NULL
    )
    # Keeping the factor adds coefficients. If that leaves too few events, leave the factor out as before.
    if (!is.null(plan) &&
        plan$epv < MIN_EPV_FLOOR && length(rescue_vars) > 0) {
      plan_without <- tryCatch(
        make_plan(character(0)),
        error = function(e)
          NULL
      )
      if (!is.null(plan_without) &&
          plan_without$epv >= MIN_EPV_FLOOR) {
        add_caution(
          run_log,
          sprintf(
            "%s could not be kept in the model by merging its groups, because the extra coefficients would leave too few events per coefficient. It was left out instead.",
            paste(
              vapply(rescue_vars, display_name_of, character(1)),
              collapse = ", "
            )
          )
        )
        rescue_vars <- character(0)
        plan <- plan_without
      }
    }
  }
  separation <- separation_all[setdiff(names(separation_all), rescue_vars)]
  prefit_kept <- setdiff(ALL_PREDICTORS, names(separation))
  
  if (length(prefit_kept) == 0) {
    run_log$headline <- sprintf(
      "**No regression model was fitted for %s.** The sample is too small to measure the effect of any factor reliably.",
      region_name
    )
    run_log$model_lines <- c(
      EXCLUSION_INTRO,
      "",
      paste0("- ", exclusion_reasons(separation)),
      "",
      "Table 1 still shows how every factor is distributed among Zero-Dose and Vaccinated children."
    )
    skip_model_steps("No regression model could be fitted (see the model section above).")
    return(invisible(NULL))
  }
  
  # Merge plan and floor (EPV_MODE = "collapse" only).
  # 1) Events per coefficient still below MIN_EPV_FLOOR even after every merge:
  #    no adjusted regression is fitted.
  # 2) Below MIN_EPV: the merged groups are used in the FINAL model. The model
  #    with the original categories is fitted afterwards as a sensitivity check.
  if (identical(EPV_MODE, "collapse")) {
    if (!is.null(plan) && plan$epv < MIN_EPV_FLOOR) {
      run_log$headline <- sprintf(
        "**No regression model was fitted for %s.** There are too few children in the smaller outcome group for the number of factors.",
        region_name
      )
      run_log$model_lines <- c(
        sprintf(
          "Even after merging categories as far as the pipeline allows, there would be only %.1f children in the smaller outcome group per estimated coefficient (the minimum for fitting a model is %d). Fitting it anyway would give unreliable estimates.",
          plan$epv,
          as.integer(MIN_EPV_FLOOR)
        ),
        "",
        "Table 1, the prevalence files and the map are still produced. To fit a model anyway, set `EPV_MODE <- \"warn\"` in the script, or lower `MIN_EPV_FLOOR`."
      )
      skip_model_steps(
        sprintf(
          "Events per coefficient (%.1f) is below the minimum of %d.",
          plan$epv,
          as.integer(MIN_EPV_FLOOR)
        )
      )
      return(invisible(NULL))
    }
    if (!is.null(plan) &&
        length(plan$rescued_vars) == 0 &&
        length(plan$applied) == 0)
      plan <- NULL   # nothing needed merging
  }
  use_merged <- !is.null(plan)
  final_design <- model_design
  if (use_merged)
    final_design$variables <- plan$data
  final_data <- final_design$variables
  
  fit <- run_step(run_log, "Regression model", function()
    fit_stable_model(final_design, prefit_kept), detail = "Survey-weighted logistic regression.")
  if (!fit$ok) {
    run_log$headline <- sprintf(
      "**The regression model could not be fitted for %s.** The reason is in the checklist below.",
      region_name
    )
    skip_model_steps("The regression model could not be fitted.")
    return(invisible(NULL))
  }
  
  postfit_dropped <- fit$value$dropped
  reasons <- exclusion_reasons(separation, postfit_dropped)
  
  if (is.null(fit$value$model)) {
    run_log$headline <- sprintf(
      "**No regression model was produced for %s.** Every factor gave unstable results.",
      region_name
    )
    run_log$model_lines <- c(
      EXCLUSION_INTRO,
      "",
      paste0("- ", reasons),
      "",
      "Table 1 still shows how every factor is distributed among Zero-Dose and Vaccinated children."
    )
    skip_model_steps("No stable regression model could be fitted (see the model section above).")
    return(invisible(NULL))
  }
  
  kept_names <- vapply(fit$value$kept, display_name_of, character(1))
  if (length(reasons) > 0) {
    run_log$headline <- sprintf(
      "**A regression model was fitted for %s, with %d factor(s) left out.** See the model section below.",
      region_name,
      length(unique(c(
        names(separation), postfit_dropped
      )))
    )
    run_log$model_lines <- c(
      sprintf("The model includes: %s.", paste(kept_names, collapse = ", ")),
      "",
      sprintf(
        "These factors were left out of %s's model because there were too few children in some groups to measure their effect reliably:",
        region_name
      ),
      "",
      paste0("- ", reasons),
      "",
      EXCLUSION_INTRO,
      "Table 1 still shows how these factors are distributed among Zero-Dose and Vaccinated children."
    )
  } else {
    run_log$headline <- sprintf(
      "**A regression model was fitted for %s using all %d factors.**",
      region_name,
      length(kept_names)
    )
    run_log$model_lines <- c(sprintf("The model includes: %s.", paste(kept_names, collapse = ", ")))
  }
  
  model <- fit$value$model
  epv_info <- tryCatch(
    check_events_per_coefficient(model, final_data),
    error = function(e)
      NULL
  )
  if (!is.null(epv_info)) {
    run_log$model_lines <- c(run_log$model_lines, "", epv_info$line)
    if (epv_info$below)
      add_caution(run_log, epv_info$caution)
  }
  rescued_now <- character(0)
  rescue_steps <- list()
  rescue_reason_sentences <- character(0)
  if (use_merged) {
    rescued_now <- intersect(plan$rescued_vars, fit$value$kept)
    rescue_steps <- Filter(function(st)
      st$var %in% rescued_now, EPV_COLLAPSE_STEPS)
    rescue_reason_sentences <- vapply(rescued_now, function(v)
      sprintf(
        "%s could not be estimated with its original groups: %s.",
        display_name_of(v),
        describe_separation_levels(separation_all[[v]])
      ), character(1))
    if (length(rescued_now) > 0) {
      run_log$model_lines <- c(
        run_log$model_lines,
        "",
        sprintf(
          "Merged to keep a factor in the model: %s A factor cannot be estimated when one of its groups has no Zero-Dose (or no Vaccinated) children, so it would have been left out. To keep it in the model, %s. After merging, every group has both Zero-Dose and Vaccinated children.",
          paste(rescue_reason_sentences, collapse = " "),
          paste(
            vapply(rescue_steps, function(st)
              st$text, character(1)),
            collapse = "; and "
          )
        )
      )
    }
    if (length(plan$ladder_applied) > 0 &&
        length(rescued_now) == 0) {
      run_log$model_lines <- c(
        run_log$model_lines,
        "",
        sprintf(
          "Merged categories: with the original (unmerged) categories there would have been %.1f events per coefficient (below the rule of thumb of %d), so %s. The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The number of coefficients falls from %d to %d. The model with the original categories is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.",
          plan$epv_before,
          as.integer(MIN_EPV),
          paste(plan$ladder_applied, collapse = "; and "),
          as.integer(plan$n_coef_before),
          as.integer(plan$n_coef)
        )
      )
    } else if (length(plan$ladder_applied) > 0) {
      run_log$model_lines <- c(
        run_log$model_lines,
        "",
        sprintf(
          "Merged categories: with those groups merged there would have been %.1f events per coefficient (below the rule of thumb of %d), so %s.",
          plan$epv_after_rescue,
          as.integer(MIN_EPV),
          paste(plan$ladder_applied, collapse = "; and ")
        )
      )
    }
    if (length(rescued_now) > 0) {
      run_log$model_lines <- c(
        run_log$model_lines,
        "",
        sprintf(
          "The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The final model has %d estimated coefficients (%.1f events per coefficient). The model with the original categories, which has to leave out %s because it cannot be estimated with them, is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.",
          as.integer(plan$n_coef),
          plan$epv,
          paste(
            vapply(rescued_now, display_name_of, character(1)),
            collapse = ", "
          )
        )
      )
    }
  }
  note_long <- c(
    build_exclusion_note(separation, postfit_dropped, region_name, verbose = TRUE),
    sample_note,
    if ("distance_barrier" %in% fit$value$kept)
      DISTANCE_NOTE
  )
  if (use_merged) {
    outcome_c <- final_data$is_zero_dose[!is.na(final_data$is_zero_dose)]
    smaller_n <- min(sum(outcome_c == 1), sum(outcome_c == 0))
    note_long <- c(
      build_exclusion_note(separation, postfit_dropped, region_name, verbose = TRUE),
      paste0(
        "Note: ",
        if (length(rescued_now) > 0)
          paste0(
            paste(rescue_reason_sentences, collapse = " "),
            if (length(rescued_now) > 1)
              " Their groups were combined so that they could stay in the model. "
            else
              " Its groups were combined so that it could stay in the model. "
          )
        else
          "",
        if (length(plan$ladder_applied) > 0)
          "Because the sample is small, some categories were combined so that the model stays stable. "
        else
          "",
        paste(c(
          vapply(rescue_steps, function(st)
            st$note, character(1)),
          plan$applied_notes
        ), collapse = " "),
        " The first group under each factor is the reference group (aOR = 1.00). Odds ratios for the combined factors cannot be compared directly with results from regions where the original categories were used."
      ),
      if (!is.null(epv_info))
        paste0(
          if (length(rescued_now) > 0) {
            sprintf(
              "Note: The model has %d estimated coefficients and %s children in the smaller outcome group (%.1f per coefficient). A commonly used rule of thumb is at least %d events per coefficient (Peduzzi et al., 1996).",
              as.integer(plan$n_coef),
              format(smaller_n, big.mark = ","),
              epv_info$epv,
              as.integer(MIN_EPV)
            )
          } else {
            sprintf(
              "Note: The model has %d estimated coefficients and %s children in the smaller outcome group (%.1f per coefficient; %.1f with the original categories). A commonly used rule of thumb is at least %d events per coefficient (Peduzzi et al., 1996).",
              as.integer(plan$n_coef),
              format(smaller_n, big.mark = ","),
              epv_info$epv,
              plan$epv_before,
              as.integer(MIN_EPV)
            )
          },
          if (epv_info$below)
            " This model is below that rule of thumb, so its estimates are imprecise and the confidence intervals are wide."
          else
            ""
        ),
      sample_note,
      if ("distance_barrier" %in% fit$value$kept)
        DISTANCE_NOTE
    )
  }
  # Explanatory text goes into the Word tables and the log, not into the images
  # (see FIGURE_NOTES_IN_IMAGE).
  note_short <- if (FIGURE_NOTES_IN_IMAGE)
    build_exclusion_note(separation, postfit_dropped, region_name, verbose = FALSE)
  else
    NULL
  
  if (use_merged) {
    run_step(run_log, model_steps[1], function()
      export_table2_collapsed(
        model,
        final_data,
        fit$value$kept,
        label,
        note_long,
        plan$merged_vars
      ), detail = "tables/")
  } else {
    run_step(run_log, model_steps[1], function()
      export_table2(model, label, note_long), detail = "tables/")
  }
  
  est_info <- tryCatch(
    list(est = coef(model), ci_matrix = confint(model)),
    error = function(e) {
      add_caution(
        run_log,
        paste0(
          "Confidence intervals could not be calculated: ",
          conditionMessage(e)
        )
      )
      NULL
    }
  )
  if (is.null(est_info)) {
    add_step(
      run_log,
      model_steps[2],
      "Skipped",
      "Needs confidence intervals, which could not be calculated."
    )
    add_step(
      run_log,
      model_steps[3],
      "Skipped",
      "Needs confidence intervals, which could not be calculated."
    )
  } else if (use_merged) {
    lab_final <- tryCatch(
      collapsed_label_table(
        est_info$est,
        est_info$ci_matrix,
        final_data,
        fit$value$kept,
        plan$merged_vars
      ),
      error = function(e)
        NULL
    )
    run_step(run_log, model_steps[2], function()
      export_forest_plot_collapsed(
        est_info$est,
        est_info$ci_matrix,
        lab_final,
        final_data,
        fit$value$kept,
        label,
        display_title,
        note_short
      ), detail = "figures/")
    run_step(run_log, model_steps[3], function()
      export_collapsed_estimates(
        est_info$est,
        est_info$ci_matrix,
        final_data,
        fit$value$kept,
        plan$merged_vars,
        label
      ), detail = "analysis_ready_data/model_estimates/")
  } else {
    run_step(run_log, model_steps[2], function()
      export_forest_plot(
        est_info$est,
        est_info$ci_matrix,
        label,
        display_title,
        note_short
      ), detail = "figures/")
    run_step(run_log, model_steps[3], function()
      export_forest_plot_data(est_info$est, est_info$ci_matrix, label), detail = "analysis_ready_data/model_estimates/")
  }
  persona_run <- run_step(run_log, model_steps[4], function()
    export_personas(
      model,
      label,
      region_name,
      note_short,
      merged_steps = if (use_merged)
        Filter(function(s)
          s$var %in% plan$merged_vars, EPV_COLLAPSE_STEPS)
      else
        NULL
    ), detail = "figures/ and analysis_ready_data/model_estimates/")
  # When notes are not printed on the figure, a note about tied personas goes to the log.
  if (persona_run$ok &&
      is.list(persona_run$value) &&
      !is.null(persona_run$value$tie_note) && !FIGURE_NOTES_IN_IMAGE) {
    add_caution(run_log, persona_run$value$tie_note)
  }
  
  # Sensitivity check: the same factors, fitted only on children with every
  # factor known. subset() keeps the full survey design (strata and clusters).
  if (n_left_out > 0) {
    run_step(run_log, model_steps[5], function() {
      cc_design <- subset(design, model_sample == 1)
      if (use_merged)
        cc_design$variables <- apply_collapse_steps(cc_design$variables, plan$merged_vars)
      cc_model <- fit_zero_dose_model(cc_design, fit$value$kept)
      cc_est <- coef(cc_model)
      if (use_merged) {
        export_collapsed_estimates(
          cc_est,
          confint(cc_model),
          cc_design$variables,
          fit$value$kept,
          plan$merged_vars,
          label,
          file_stub = "adjusted_odds_ratios_complete_case"
        )
      } else {
        export_forest_plot_data(cc_est, confint(cc_model), label, file_stub = "adjusted_odds_ratios_complete_case")
      }
      main_est <- coef(model)
      shared <- setdiff(intersect(names(cc_est), names(main_est)), "(Intercept)")
      shared <- shared[!endsWith(shared, UNKNOWN_LEVEL)]
      shared <- shared[is.finite(cc_est[shared]) &
                         is.finite(main_est[shared])]
      if (length(shared) > 0) {
        changes <- abs(exp(cc_est[shared] - main_est[shared]) - 1) * 100
        worst <- names(which.max(changes))
        worst_label <- coef_lookup$report_label[match(worst, coef_lookup$coef_name)]
        if (is.na(worst_label))
          worst_label <- worst
        run_log$model_lines <- c(
          run_log$model_lines,
          "",
          sprintf(
            "Sensitivity check: refitting on the %s children with every factor known (instead of all %s) changes the adjusted odds ratios by up to %.0f%%. The largest change is for %s. Estimates are in adjusted_odds_ratios_complete_case.csv.",
            format(n_complete_case, big.mark = ","),
            format(n_all_children, big.mark = ","),
            max(changes),
            worst_label
          )
        )
      }
    }, detail = "analysis_ready_data/model_estimates/")
  } else {
    add_step(
      run_log,
      model_steps[5],
      "Skipped",
      "Every child has every factor known, so the complete-case model is identical to the main model."
    )
  }
  
  # When categories were merged, the model with the ORIGINAL categories is kept
  # as a sensitivity check (CSV only).
  if (use_merged) {
    run_step(run_log, "Original-categories sensitivity model (CSV)", function() {
      # Factors that were rescued by merging cannot be estimated with the original groups.
      full_model <- fit_zero_dose_model(model_design,
                                        setdiff(fit$value$kept, plan$rescued_vars))
      f_est <- coef(full_model)
      export_forest_plot_data(f_est, confint(full_model), label, file_stub = "adjusted_odds_ratios_full_categories")
      main_est <- coef(model)
      unmerged <- setdiff(intersect(names(f_est), names(main_est)), "(Intercept)")
      unmerged <- unmerged[!endsWith(unmerged, UNKNOWN_LEVEL)]
      unmerged <- unmerged[!vapply(unmerged, function(cn)
        coef_to_predictor(cn, fit$value$kept) %in% plan$merged_vars, logical(1))]
      unmerged <- unmerged[is.finite(f_est[unmerged]) &
                             is.finite(main_est[unmerged])]
      change_text <- ""
      if (length(unmerged) > 0) {
        changes <- abs(exp(f_est[unmerged] - main_est[unmerged]) - 1) * 100
        worst <- names(which.max(changes))
        worst_label <- coef_lookup$report_label[match(worst, coef_lookup$coef_name)]
        if (is.na(worst_label))
          worst_label <- worst
        change_text <- sprintf(
          " For the factors that were not merged, refitting with the original categories changes the adjusted odds ratios by up to %.0f%% (largest: %s).",
          max(changes),
          worst_label
        )
      }
      rescued_out <- intersect(plan$rescued_vars, fit$value$kept)
      stable_text <- if (plan$epv_before < MIN_EPV)
        ", so its estimates are less stable"
      else
        ""
      omit_text <- if (length(rescued_out) > 0)
        sprintf(
          " This model leaves out %s, which cannot be estimated with the original groups.",
          paste(
            vapply(rescued_out, display_name_of, character(1)),
            collapse = ", "
          )
        )
      else
        ""
      run_log$model_lines <- c(
        run_log$model_lines,
        "",
        sprintf(
          "Sensitivity check (original categories): the same model with the original categories has %.1f events per coefficient%s.%s%s The estimates for the merged factors cannot be compared directly, because their groups are different. Estimates are in adjusted_odds_ratios_full_categories.csv.",
          plan$epv_before,
          stable_text,
          omit_text,
          change_text
        )
      )
    }, detail = "analysis_ready_data/model_estimates/")
  }
  invisible(NULL)
}

# ---- One region (a state, a zone, or the pooled overview) --------------------
process_region <- function(label,
                           region_name,
                           display_title,
                           data,
                           design = NULL,
                           fit_model = TRUE) {
  message("\n--- ", region_name, " (n=", nrow(data), ") ---")
  run_log <- new_run_log(label, region_name)
  log_path <- make_output_path(label, "analysis_note", "analysis_log", "md", region_first = TRUE)
  
  finish <- function() {
    write_analysis_log(run_log, log_path)
    announce_region_result(run_log, log_path)
    invisible(run_log)
  }
  
  if (nrow(data) < 30) {
    run_log$headline <- sprintf(
      "**%s was skipped.** Only %d children were available, and at least 30 are needed for stable tables and models.",
      region_name,
      nrow(data)
    )
    add_step(run_log,
             "All outputs",
             "Skipped",
             "Fewer than 30 children in this region.")
    return(finish())
  }
  
  if (is.null(design)) {
    d <- run_step(run_log, "Survey design", function()
      build_design(data), detail = "Built from cluster (v001), strata (v023) and sample weight.")
    design <- d$value
    if (!d$ok || is.null(design)) {
      run_log$headline <- sprintf(
        "**Nothing could be produced for %s**, because the survey design could not be built.",
        region_name
      )
      return(finish())
    }
  }
  
  tryCatch({
    n_all <- nrow(data)
    n_zero <- sum(data$is_zero_dose == 1, na.rm = TRUE)
    n_unknown <- sum(data$dose1_status_known == 0, na.rm = TRUE)
    prev <- suppressWarnings(survey::svyciprop( ~ is_zero_dose, design, method = PROP_CI_METHOD))
    ci <- pmin(pmax(as.numeric(attr(prev, "ci")), 0), 1)
    run_log$sample_lines <- c(
      sprintf(
        "%s children aged 12-23 months were analysed.",
        format(n_all, big.mark = ",")
      ),
      sprintf(
        "%s of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).",
        format(n_zero, big.mark = ",")
      ),
      sprintf(
        "Among the Zero-Dose children, %s had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.",
        format(n_unknown, big.mark = ",")
      ),
      sprintf(
        "Estimated Zero-Dose prevalence (survey-weighted): %.1f%% (95%% CI %.1f%% to %.1f%%).",
        as.numeric(prev) * 100,
        ci[1] * 100,
        ci[2] * 100
      )
    )
  }, error = function(e) {
    add_caution(run_log,
                paste0(
                  "The sample summary could not be calculated: ",
                  conditionMessage(e)
                ))
  })
  
  t1 <- run_step(run_log, "Table 1: descriptive characteristics (Word + CSV)", function()
    build_table1(design, data, label), detail = "tables/")
  if (t1$ok) {
    add_caution(run_log, t1$value$approx_note)
    run_log$captured <- c(run_log$captured, t1$value$notes)
  }
  
  rates <- run_step(run_log, "State-level rates and overall prevalence (CSV)", function()
    export_state_rates(design, label, display_title), detail = "analysis_ready_data/spatial/ and analysis_ready_data/prevalence/")
  if (rates$ok) {
    run_step(run_log, "Figure 3: prevalence map", function()
      draw_prevalence_map(rates$value, label, display_title), detail = "figures/")
  } else {
    add_step(
      run_log,
      "Figure 3: prevalence map",
      "Skipped",
      "It needs the state-level rates, which could not be produced."
    )
  }
  
  if (fit_model) {
    run_step(run_log, "Prevalence by characteristic (CSV)", function()
      export_prevalence_pbi(design, data, label), detail = "analysis_ready_data/prevalence/")
    tryCatch(
      run_model_section(run_log, design, data, label, region_name, display_title),
      error = function(e) {
        add_step(run_log,
                 "Regression section",
                 "FAILED",
                 conditionMessage(e))
        message(
          "      [!] The regression section hit an unexpected problem for ",
          region_name,
          ". The reason is in the analysis log."
        )
      }
    )
  } else {
    run_log$model_lines <- "No regression model is fitted for the combined selection. A model is fitted separately for each region (see their own folders)."
  }
  
  finish()
}

write_run_manifest()
write_outputs_readme()

if (IS_MULTI) {
  ov_title <- overview_title(SELECTIONS, UNITS)
  message(
    "\n=== Multi-region selection detected: building pooled overview ('",
    ov_title,
    "') ==="
  )
  process_region(
    "_overview",
    ov_title,
    ov_title,
    master_data,
    design = master_design,
    fit_model = FALSE
  )
}

for (unit in UNITS) {
  process_region(
    label = unit_label(unit),
    region_name = unit_full_name(unit),
    display_title = unit_display_title(unit),
    data = filter_unit_data(master_data, unit),
    design = NULL,
    fit_model = TRUE
  )
}

message(
  "\n=== SUCCESS! ANALYSIS PIPELINE COMPLETED EXECUTION for SELECTIONS -> '",
  OUTPUT_LABEL,
  "' ==="
)
message(
  "All outputs are under outputs/",
  RUN_DIR_LABEL,
  "/. Start with each region's analysis_note/ folder."
)
message("Outputs guide: outputs/README.md")