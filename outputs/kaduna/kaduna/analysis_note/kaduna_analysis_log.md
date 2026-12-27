# Analysis log: Kaduna State

- **Run:** kaduna
- **Date:** 2026-12-27 16:59

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for Kaduna State using all 7 factors.**

## Who is in this analysis

- 221 children aged 12-23 months were analysed.
- 101 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 0 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 45.6% (95% CI 35.1% to 56.4%).
- All 221 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (8) (a child can be unknown on more than one). A complete-case model (213 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Maternal Education Level, Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

Events per coefficient: 101 Zero-Dose children (11.2 per coefficient) and 120 Vaccinated children (13.3 per coefficient), for 9 estimated coefficients. A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). The smaller value, 11.2, meets this rule of thumb.

Merged to keep a factor in the model: Maternal Education Level could not be estimated with its original groups: Higher (21 children, none were Zero-Dose). A factor cannot be estimated when one of its groups has no Zero-Dose (or no Vaccinated) children, so it would have been left out. To keep it in the model, maternal education was merged from four groups into two (No Education/Primary, Secondary/Higher). After merging, every group has both Zero-Dose and Vaccinated children.

Merged categories: with those groups merged there would have been 9.2 events per coefficient (below the rule of thumb of 10), so household wealth was merged from five groups into three (Poorest/Poorer, Middle, Richer/Richest).

The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The final model has 9 estimated coefficients (11.2 events per coefficient). The model with the original categories, which has to leave out Maternal Education Level because it cannot be estimated with them, is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.

Sensitivity check: refitting on the 213 children with every factor known (instead of all 221) changes the adjusted odds ratios by up to 15%. The largest change is for Distance to Facility: Big problem (vs Not a big problem). Estimates are in adjusted_odds_ratios_complete_case.csv.

Sensitivity check (original categories): the same model with the original categories has 10.1 events per coefficient. This model leaves out Maternal Education Level, which cannot be estimated with the original groups. For the factors that were not merged, refitting with the original categories changes the adjusted odds ratios by up to 39% (largest: Clinical Facility Delivery (vs Home/Other)). The estimates for the merged factors cannot be compared directly, because their groups are different. Estimates are in adjusted_odds_ratios_full_categories.csv.

## Things to be aware of

- Table 1 p-values for Antenatal Care are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.
- Received Antenatal Care (ANC): very few children in Unknown (8). Results for these groups may be unstable (wide confidence intervals).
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

