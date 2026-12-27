# Analysis log: South West Zone

- **Run:** national
- **Date:** 2026-12-27 17:07

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for South West Zone using all 7 factors.**

## Who is in this analysis

- 482 children aged 12-23 months were analysed.
- 83 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 7 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 16.2% (95% CI 12.8% to 20.2%).
- All 482 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (63) (a child can be unknown on more than one). A complete-case model (419 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Maternal Education Level, Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

Events per coefficient: 83 Zero-Dose children (9.2 per coefficient) and 399 Vaccinated children (44.3 per coefficient), for 9 estimated coefficients. A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). The smaller value, 9.2, is below this rule of thumb but above this pipeline's minimum of 5, so the model was fitted. Interpret its estimates with caution.

Merged categories: with the original (unmerged) categories there would have been 6.4 events per coefficient (below the rule of thumb of 10), so household wealth was merged from five groups into three (Poorest/Poorer, Middle, Richer/Richest); and maternal education was merged from four groups into two (No Education/Primary, Secondary/Higher). The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The number of coefficients falls from 13 to 9. The model with the original categories is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.

Sensitivity check: refitting on the 419 children with every factor known (instead of all 482) changes the adjusted odds ratios by up to 50%. The largest change is for Wealth Quintile: Middle (vs Poorest). Estimates are in adjusted_odds_ratios_complete_case.csv.

Sensitivity check (original categories): the same model with the original categories has 6.4 events per coefficient, so its estimates are less stable. For the factors that were not merged, refitting with the original categories changes the adjusted odds ratios by up to 11% (largest: Clinical Facility Delivery (vs Home/Other)). The estimates for the merged factors cannot be compared directly, because their groups are different. Estimates are in adjusted_odds_ratios_full_categories.csv.

## Things to be aware of

- Table 1 p-values for Maternal Education, State, Household Wealth Quintile are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.
- Only 9.2 children in the smaller outcome group per estimated coefficient (rule of thumb: at least 10). The model was still fitted, but estimates may be unstable and confidence intervals wide. Interpret with caution.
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

