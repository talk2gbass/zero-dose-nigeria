# Analysis log: Sokoto State

- **Run:** kano_sokoto
- **Date:** 2026-12-27 15:08

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**No regression model was fitted for Sokoto State.** There are too few children in the smaller outcome group for the number of factors.

## Who is in this analysis

- 210 children aged 12-23 months were analysed.
- 181 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 5 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 86.5% (95% CI 77.6% to 92.9%).
- All 210 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (3) (a child can be unknown on more than one). A complete-case model (207 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

Even after merging categories as far as the pipeline allows, there would be only 3.6 children in the smaller outcome group per estimated coefficient (the minimum for fitting a model is 5). Fitting it anyway would give unreliable estimates.

Table 1, the prevalence files and the map are still produced. To fit a model anyway, set `EPV_MODE <- "warn"` in the script, or lower `MIN_EPV_FLOOR`.

## Things to be aware of

- Table 1 p-values for Place of Delivery, Residential Locality, Maternal Education, Antenatal Care, Household Wealth Quintile are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.
- Maternal Education Level: very few children in Primary (5), Higher (2). Results for these groups may be unstable (wide confidence intervals).
- Household Wealth Quintile: very few children in Richest (6). Results for these groups may be unstable (wide confidence intervals).
- Received Antenatal Care (ANC): very few children in Unknown (3). Results for these groups may be unstable (wide confidence intervals).
- Map label positions are approximate, because the map uses longitude/latitude coordinates. The colours and values on the map are not affected.

## What was produced

| Output | Status | Details |
|---|---|---|
| Survey design | Produced | Built from cluster (v001), strata (v023) and sample weight. |
| Table 1: descriptive characteristics (Word + CSV) | Produced | tables/ |
| State-level rates and overall prevalence (CSV) | Produced | analysis_ready_data/spatial/ and analysis_ready_data/prevalence/ |
| Figure 3: prevalence map | Produced | figures/ |
| Prevalence by characteristic (CSV) | Produced | analysis_ready_data/prevalence/ |
| Table 2: regression results (Word + CSV) | Skipped | Events per coefficient (3.6) is below the minimum of 5. |
| Figure 1: forest plot | Skipped | Events per coefficient (3.6) is below the minimum of 5. |
| Adjusted odds ratios (CSV) | Skipped | Events per coefficient (3.6) is below the minimum of 5. |
| Figure 2: vulnerability spectrum | Skipped | Events per coefficient (3.6) is below the minimum of 5. |
| Complete-case sensitivity model (CSV) | Skipped | Events per coefficient (3.6) is below the minimum of 5. |

## Other technical messages

These did not stop anything. They are kept here for the record.

- [Prevalence by characteristic (CSV)] [38;5;232mThere was 1 warning in `dplyr::summarise()`.[39m [38;5;232m[36mℹ[38;5;232m In argument: `zero_dose_pct = *...`. [36mℹ[38;5;232m In group 4: `Category = Higher`.[39m Caused by warning in `qt()`: [33m![39m NaNs produced

## Where to find the files

- `tables/`: Table 1 and Table 2 (Word and CSV), formatted for reports.
- `figures/`: Figures 1 to 3 (PNG).
- `analysis_ready_data/`: plain numeric CSV files. These can be used in Power BI, QGIS, Excel, R or anything else.

