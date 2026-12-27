# Analysis log: Kano State

- **Run:** kano_sokoto
- **Date:** 2026-12-27 15:07

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for Kano State using all 7 factors.**

## Who is in this analysis

- 271 children aged 12-23 months were analysed.
- 117 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 2 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 42.4% (95% CI 33.7% to 51.4%).
- All 271 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (16) (a child can be unknown on more than one). A complete-case model (255 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Maternal Education Level, Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

Events per coefficient: 117 Zero-Dose children (10.6 per coefficient) and 154 Vaccinated children (14.0 per coefficient), for 11 estimated coefficients. A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). The smaller value, 10.6, meets this rule of thumb.

Merged categories: with the original (unmerged) categories there would have been 9.0 events per coefficient (below the rule of thumb of 10), so household wealth was merged from five groups into three (Poorest/Poorer, Middle, Richer/Richest). The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The number of coefficients falls from 13 to 11. The model with the original categories is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.

Sensitivity check: refitting on the 255 children with every factor known (instead of all 271) changes the adjusted odds ratios by up to 28%. The largest change is for Maternal Education: Higher (vs No Edu). Estimates are in adjusted_odds_ratios_complete_case.csv.

Sensitivity check (original categories): the same model with the original categories has 9.0 events per coefficient, so its estimates are less stable. For the factors that were not merged, refitting with the original categories changes the adjusted odds ratios by up to 74% (largest: Maternal Education: Higher (vs No Edu)). The estimates for the merged factors cannot be compared directly, because their groups are different. Estimates are in adjusted_odds_ratios_full_categories.csv.

## Things to be aware of

- Map label positions are approximate, because the map uses longitude/latitude coordinates. The colours and values on the map are not affected.

## What was produced

| Output | Status | Details |
|---|---|---|
| Survey design | Produced | Built from cluster (v001), strata (v023) and sample weight. |
| Table 1: descriptive characteristics (Word + CSV) | Produced | tables/ |
| State-level rates and overall prevalence (CSV) | Produced | analysis_ready_data/spatial/ and analysis_ready_data/prevalence/ |
| Figure 3: prevalence map | Produced | figures/ |
| Prevalence by characteristic (CSV) | Produced | analysis_ready_data/prevalence/ |
| Regression model | Produced | Survey-weighted logistic regression. |
| Table 2: regression results (Word + CSV) | Produced | tables/ |
| Figure 1: forest plot | Produced | figures/ |
| Adjusted odds ratios (CSV) | Produced | analysis_ready_data/model_estimates/ |
| Figure 2: vulnerability spectrum | Produced | figures/ and analysis_ready_data/model_estimates/ |
| Complete-case sensitivity model (CSV) | Produced | analysis_ready_data/model_estimates/ |
| Original-categories sensitivity model (CSV) | Produced | analysis_ready_data/model_estimates/ |

## Where to find the files

- `tables/`: Table 1 and Table 2 (Word and CSV), formatted for reports.
- `figures/`: Figures 1 to 3 (PNG).
- `analysis_ready_data/`: plain numeric CSV files. These can be used in Power BI, QGIS, Excel, R or anything else.

