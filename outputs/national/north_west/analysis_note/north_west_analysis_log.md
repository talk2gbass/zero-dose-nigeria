# Analysis log: North West Zone

- **Run:** national
- **Date:** 2026-12-27 17:06

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for North West Zone using all 7 factors.**

## Who is in this analysis

- 1,483 children aged 12-23 months were analysed.
- 855 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 7 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 53.9% (95% CI 49.7% to 58.1%).
- All 1,483 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (54) (a child can be unknown on more than one). A complete-case model (1,429 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Maternal Education Level, Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

Events per coefficient: 855 Zero-Dose children (65.8 per coefficient) and 628 Vaccinated children (48.3 per coefficient), for 13 estimated coefficients. A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). The smaller value, 48.3, meets this rule of thumb.

Sensitivity check: refitting on the 1,429 children with every factor known (instead of all 1,483) changes the adjusted odds ratios by up to 16%. The largest change is for Maternal Education: Higher (vs No Edu). Estimates are in adjusted_odds_ratios_complete_case.csv.

## Things to be aware of

- Table 1 p-values for State are approximate, because some groups contain very few children. Treat them as a guide, not an exact value.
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

## Where to find the files

- `tables/`: Table 1 and Table 2 (Word and CSV), formatted for reports.
- `figures/`: Figures 1 to 3 (PNG).
- `analysis_ready_data/`: plain numeric CSV files. These can be used in Power BI, QGIS, Excel, R or anything else.

