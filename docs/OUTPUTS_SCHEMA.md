# Outputs schema (column dictionary)

This file describes every data file the pipeline writes. Folder layout is explained in
`outputs/README.md` (rewritten on every run). Filenames end with the region label,
for example `_kano` or `_north_west`; `<region>` below stands for that label.

**Conventions used in every file**

- "Zero-dose" = no first dose of DPT/Pentavalent (`h3` or `h51` showing receipt) on the card or by the mother's report. Unknown vaccination status counts as zero-dose (DHS convention).
- Percentages are survey-weighted unless the column says "unweighted". Counts (`n`) are unweighted numbers of children.
- `Unknown` is a real group, not a missing value: it holds children whose value was "don't know", missing, or not asked. Nobody is dropped for an unknown predictor.
- Confidence intervals for percentages use the `"beta"` method (bounded between 0 and 100). Odds-ratio intervals are Wald intervals on the log-odds scale, then exponentiated.
- Files in `analysis_ready_data/` hold plain numbers. Files in `tables/` hold text for reading (for example `1.00 (Ref.)`) and should not be used for calculations.

---

## 1. Cleaned child-level file (Python output, NOT committed)

`data/processed/zero-dose_<label>_cleaned_data.csv`. One row per child aged 12-23 months. **Never share or commit this file.**

| Column | Meaning |
|---|---|
| `caseid`, `v001`, `v002` | DHS identifiers (case, cluster/PSU, household). Identifying: keep private. |
| `v023` | Sampling stratum (survey design). |
| `zone_code`, `zone_name` | Geopolitical zone (1 North West, 2 North East, 3 North Central, 4 South East, 5 South South, 6 South West). |
| `state_code`, `state_name` | State (DHS `sstate`). |
| `sample_weight` | `v005 / 1,000,000`. |
| `is_zero_dose` | Outcome. 1 = zero-dose, 0 = vaccinated. |
| `dose1_status_known` | 1 if `h3` or `h51` had a real answer (0, 1, 2, 3); 0 if both were 8, 9 or blank (counted as zero-dose, kept). Record only. |
| `maternal_education` | No Education, Primary, Secondary, Higher. Blank if unknown. |
| `wealth_index` | Poorest, Poorer, Middle, Richer, Richest. Blank if unknown. |
| `is_rural` | 1 rural, 0 urban. |
| `distance_barrier` | 1 = distance is a "big problem" for the mother getting medical help, 0 = "not a big problem" or "no problem". Blank if unknown. |
| `facility_delivery` | 1 delivered in a clinical facility, 0 home/other. Blank if unknown. |
| `received_anc` | 1 = at least one antenatal visit, 0 = none. Blank if "don't know" or not asked. |
| `is_female` | 1 female, 0 male. |
| `b8` | Child's age in completed years from DHS (kept as a cross-check). |
| `model_sample` | 1 if every predictor is known; used only by the complete-case sensitivity model. Nobody is removed. |

Blank predictor values become the `Unknown` level in the R script.

---

## 2. Python audit files: `outputs/data_missingness_summary/`

| File | One row per | Columns |
|---|---|---|
| `zero_dose_cohort_flow_<label>.csv` | step in the sample flow | `step`, `unweighted_n`, `weighted_n`, `removed_at_this_step` (blank for sub-rows that only describe a subgroup of the row above) |
| `zero_dose_unknown_code_breakdown_<label>.csv` | variable (`v106`, `v467d`, `m14`, `m15`) | `total_children_12_23m`; `code_8`, `code_9` (for `v106`, `v467d`), `code_98`, `code_99` (for `m14`, `m15`); `blank_last_birth_midx_1`, `blank_earlier_birth_midx_gt_1`, `blank_midx_missing`; `total_unknown`, `percentage_unknown`. For `m14`, a blank on an earlier birth usually means the question was not asked. |
| `zero_dose_outcome_rule_check_<label>.csv` | outcome rule (`h3` alone, `h3` or `h51`) | `children`, `zero_dose_unweighted_n`, `zero_dose_unweighted_pct`, `zero_dose_weighted_pct` |
| `zero_dose_predictor_missingness_<label>.csv` | predictor | `variable`, `children_with_unknown_value`, `percentage`, `treatment` |
| `zero_dose_missingness_by_state_<label>.csv` | state (plus an "All selected states" row) | `total_children_12_23m`; `h3_code_8`, `h3_code_9`, `h3_blank`; `h51_code_8`, `h51_code_9`, `h51_blank`; `both_unknown_counted_as_zero_dose`, `both_unknown_percentage`, `h3_h51_disagree`; `treatment` |

---

## 3. R results: `outputs/<run_label>/<region>/`

### `tables/` (formatted for reports)

**`Table_1_Weighted_Characteristics_<region>.csv`** (one row per category)

| Column | Meaning |
|---|---|
| `Characteristics`, `Category` | The factor and its level (including `Unknown` where it exists). |
| `Vaccinated   n = N`, `Zero-Dose   n = N` | Text cell `n (weighted %)`; `N` in the header is the unweighted group size. |
| `P_Value` | Rao-Scott adjusted chi-square p-value for the factor (one value per factor, repeated on each row; includes the `Unknown` level). |
| `... (n)`, `... (%)` columns | The same cells split into plain numbers. |

**`Table_2_Zero_Dose_Regression_Results_<region>.csv`** (adjusted odds ratios, formatted)

| Column | Meaning |
|---|---|
| `Characteristics`, `Category` | Factor and level. Reference level reads `... (Reference)`. If categories were merged, the levels are the merged groups (for example `Poorest/Poorer`, `Secondary/Higher`) and the heading reads `Wealth Index (quintiles combined)`. |
| `aOR` | Adjusted odds ratio as text; `1.00 (Ref.)` for the reference level. `Not in model` replaces it for a factor that was left out of the model. |
| `CI_95`, `Lower CI_95`, `Upper CI_95` | 95% confidence interval as text and split; `Reference` for the reference row. |
| `P_Value` | p-value as text. |

The `Unknown` groups are **not** shown in Table 2 (their estimates are not interpreted). They are in `adjusted_odds_ratios_<region>.csv`.

The Word version has footnotes that explain what was left out, what was merged and why, the events per coefficient, the `Unknown` group, and the distance wording. See `METHODOLOGY.md`, section 8.

### `analysis_ready_data/prevalence/`

**`prevalence_by_characteristic_<region>.csv`**: one row per category (`Unknown` included).

| Column | Meaning |
|---|---|
| `Characteristic`, `Category` | Factor and level. |
| `zero_dose_pct`, `zero_dose_pct_low`, `zero_dose_pct_upp` | Weighted zero-dose percentage with its 95% CI (0 to 100). |
| `n` | Unweighted number of children in the category. |

**`overall_prevalence_<region>.csv`** (one row)

| Column | Meaning |
|---|---|
| `Indicator` | "<Region> Zero-Dose Prevalence". |
| `Prevalence` | Weighted zero-dose percentage. |
| `SE` | Standard error of that percentage, in percentage points. |

**`overall_summary_<region>.csv`** (one row)

| Column | Meaning |
|---|---|
| `n_unweighted` | Number of children. |
| `N_weighted` | Weighted number of children. |
| `zero_dose_pct`, `zero_dose_pct_low`, `zero_dose_pct_upp` | Weighted zero-dose percentage with 95% CI. |
| `vaccinated_pct` | `100 - zero_dose_pct`. |

### `analysis_ready_data/model_estimates/`

**`adjusted_odds_ratios_<region>.csv`**: main (final) model, fitted on all children. Includes the `Unknown` rows. If categories were merged, this is the merged model.
**`adjusted_odds_ratios_complete_case_<region>.csv`**: sensitivity model, same model fitted only on children with every predictor known (`model_sample == 1`). It uses the same merged groups as the final model.
**`adjusted_odds_ratios_full_categories_<region>.csv`**: written only when categories were merged. The same model with the original (unmerged) categories. A factor that had to be merged to stay in the model cannot be estimated with its original groups, so it has no rows here. Compare it with the final model to see how much the merging changes the other estimates.

All three have the same columns:

| Column | Meaning |
|---|---|
| `Characteristics`, `Category` | Factor and level (the reference level has no row). For merged factors the level is the merged group, for example `Secondary/Higher`. |
| `report_label` | Short label used in the forest plot, for example `Maternal Education: Primary (vs No Edu)` or, after merging, `Maternal Education: Secondary/Higher (vs No Education/Primary)`. |
| `aOR`, `Lower`, `Upper` | Adjusted odds ratio and 95% CI (plain numbers). |

A factor left out of the model because of complete separation (a group with no Zero-Dose or no Vaccinated children) has no rows, and its whole set of levels is absent. The reason is in the analysis log and the Table 2 footnote.

**`predicted_probabilities_by_persona_<region>.csv`**: one row per example profile, sorted lowest to highest.

| Column | Meaning |
|---|---|
| `Persona`, `Profile` | Name and plain-language description of the example child. |
| `Probability`, `Probability_pct` | Predicted probability of being zero-dose (0-1 and 0-100). |
| `Rank_low_to_high` | 1 = lowest predicted probability. |
| remaining columns | The factor settings that define the profile (for example `maternal_education`, `wealth_index`, `is_rural`, `distance_barrier`, `facility_delivery`, `received_anc`, `is_female`). If categories were merged, education and wealth hold the merged group. |

### `analysis_ready_data/spatial/`

**`zero_dose_rates_by_state_<region>.csv`**: one row per state.

| Column | Meaning |
|---|---|
| `state_code`, `state_name` | DHS state code and name. |
| `zero_dose_percentage` | Weighted zero-dose percentage. |
| `zero_dose_se_percentage` | Its standard error, in percentage points. |
| `total_children_sampled` | Unweighted number of children. |
| `actual_zero_dose_cases` | Unweighted number of zero-dose children. |

### `figures/` and `analysis_note/`

- `Figure_1_Forest_Plot_<region>.png`, `Figure_2_Risk_Vulnerability_Spectrum_<region>.png`, `Figure_3_Spatial_Prevalence_Map_<region>.png`. Figures 1 and 2 carry no explanatory text inside the image (set `FIGURE_NOTES_IN_IMAGE <- TRUE` in the R script to add it). The notes are in the Table 2 footnote and the analysis log.
- `<region>_analysis_log.md`: plain-language record of who is in the analysis, what was produced, what was left out and why. Read it first.

### `outputs/<run_label>/run_manifest.json`

Records the selection, input file, number of records, the sample and outcome rules, the run date, the R version and the version of every R package used.
