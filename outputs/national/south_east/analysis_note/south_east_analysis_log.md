# Analysis log: South East Zone

- **Run:** national
- **Date:** 2026-12-27 17:07

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for South East Zone, with 1 factor(s) left out.** See the model section below.

## Who is in this analysis

- 544 children aged 12-23 months were analysed.
- 41 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 0 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 7.5% (95% CI 4.9% to 10.8%).
- All 544 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (71) (a child can be unknown on more than one). A complete-case model (473 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

These factors were left out of South East Zone's model because there were too few children in some groups to measure their effect reliably:

- **Maternal Education Level**: the whole factor was left out because of its small groups: No Education (8 children, none were Zero-Dose).

A factor is left out when one of its groups has no Zero-Dose children (or no Vaccinated children), because the model then cannot calculate a trustworthy effect for it.
Table 1 still shows how these factors are distributed among Zero-Dose and Vaccinated children.

Events per coefficient: 41 Zero-Dose children (5.1 per coefficient) and 503 Vaccinated children (62.9 per coefficient), for 8 estimated coefficients. A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). The smaller value, 5.1, is below this rule of thumb but above this pipeline's minimum of 5, so the model was fitted. Interpret its estimates with caution.

Merged categories: with the original (unmerged) categories there would have been 4.1 events per coefficient (below the rule of thumb of 10), so household wealth was merged from five groups into three (Poorest/Poorer, Middle, Richer/Richest). The merged categories are used in the final model (Table 2, Figure 1, Figure 2 and adjusted_odds_ratios.csv). The number of coefficients falls from 10 to 8. The model with the original categories is kept as a sensitivity check in adjusted_odds_ratios_full_categories.csv.

Sensitivity check: refitting on the 473 children with every factor known (instead of all 544) changes the adjusted odds ratios by up to 12%. The largest change is for Distance to Facility: Big problem (vs Not a big problem). Estimates are in adjusted_odds_ratios_complete_case.csv.

Sensitivity check (original categories): the same model with the original categories has 4.1 events per coefficient, so its estimates are less stable. For the factors that were not merged, refitting with the original categories changes the adjusted odds ratios by up to 14% (largest: Rural Locality (vs Urban)). The estimates for the merged factors cannot be compared directly, because their groups are different. Estimates are in adjusted_odds_ratios_full_categories.csv.

## Things to be aware of

- Table 1 p-values for Maternal Education, Antenatal Care, State, Household Wealth Quintile are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.
- Maternal Education Level: very few children in No Education (8). Results for these groups may be unstable (wide confidence intervals).
- Maternal Education Level could not be kept in the model by merging its groups, because the extra coefficients would leave too few events per coefficient. It was left out instead.
- Only 5.1 children in the smaller outcome group per estimated coefficient (rule of thumb: at least 10). The model was still fitted, but estimates may be unstable and confidence intervals wide. Interpret with caution.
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

