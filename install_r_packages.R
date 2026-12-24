# Installs every R package the analysis script needs (the same list as
# `required_packages` at the top of zero_dose_analysis_script_national.R).
# Run once:  source("install_r_packages.R")
#
# For exact reproducibility, use renv (records the exact versions in renv.lock):
#   install.packages("renv")
#   renv::init()        # first time only
#   renv::snapshot()    # after packages are installed; commit renv.lock
# Anyone who clones the repo then runs renv::restore().
#
# Every run also writes the R version and package versions it used to
# outputs/<run_label>/run_manifest.json.

required_packages <- c(
  "survey", "srvyr", "gt", "gtsummary", "dplyr",
  "ggplot2", "scales", "officer", "flextable", "here", "sf", "tibble", "purrr",
  "ggrepel"
)

missing <- setdiff(required_packages, rownames(installed.packages()))
if (length(missing) > 0) {
  install.packages(missing)
} else {
  message("All required packages are already installed.")
}
