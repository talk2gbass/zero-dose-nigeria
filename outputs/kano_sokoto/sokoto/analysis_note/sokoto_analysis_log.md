# Analysis log: Sokoto State

- **Run:** kano_sokoto
- **Date:** 2026-12-24 23:14

## Result at a glance

**Finished, with notes.** Nothing crashed. Please read the notes below before using the results.

**A regression model was fitted for Sokoto State, with 1 factor(s) left out.** See the model section below.

## Who is in this analysis

- 210 children aged 12-23 months were analysed.
- 181 of them were Zero-Dose (no first dose of the DPT/Pentavalent vaccine recorded on their vaccination card or reported by their mother).
- Among the Zero-Dose children, 5 had an unknown vaccination status (no usable answer on either vaccine record, because the mother did not know or the question was not recorded). Following the DHS convention they are counted as Zero-Dose and kept in the analysis.
- Estimated Zero-Dose prevalence (survey-weighted): 86.5% (95% CI 77.6% to 92.9%).
- All 210 children are included in the regression model. For some factors the value was unknown or not asked; those children form a separate Unknown group instead of being removed: Received Antenatal Care (ANC) (3) (a child can be unknown on more than one). A complete-case model (207 children, every factor known) is also fitted as a sensitivity check.

## Regression model (Table 2, Figures 1 and 2)

The model includes: Household Wealth Quintile, Residential Locality, Distance to Health Facility, Clinical Care at Delivery, Received Antenatal Care (ANC), Gender of Child.

These factors were left out of Sokoto State's model because there were too few children in some groups to measure their effect reliably:

- **Maternal Education Level**: Primary (5 children, none were Vaccinated); Higher (2 children, none were Vaccinated).

A factor is left out when one of its groups has no Zero-Dose children (or no Vaccinated children), because the model then cannot calculate a trustworthy effect for it.
Table 1 still shows how these factors are distributed among Zero-Dose and Vaccinated children.

Sensitivity check: refitting on the 207 children with every factor known (instead of all 210) changes no adjusted odds ratio by more than 30%. Estimates are in adjusted_odds_ratios_complete_case.csv.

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
| Regression model | Produced | Survey-weighted logistic regression. |
| Table 2: regression results (Word + CSV) | Produced | tables/ |
| Figure 1: forest plot | Produced | figures/ |
| Adjusted odds ratios (CSV) | Produced | analysis_ready_data/model_estimates/ |
| Figure 2: vulnerability spectrum | Produced | figures/ and analysis_ready_data/model_estimates/ |
| Complete-case sensitivity model (CSV) | Produced | analysis_ready_data/model_estimates/ |

## Other technical messages

These did not stop anything. They are kept here for the record.

- [Prevalence by characteristic (CSV)] [38;5;232mThere was 1 warning in `dplyr::summarise()`.[39m [38;5;232m[36mℹ[38;5;232m In argument: `zero_dose_pct = *...`. [36mℹ[38;5;232m In group 4: `Category = Higher`.[39m Caused by warning in `qt()`: [33m![39m NaNs produced

## Where to find the files

- `tables/`: Table 1 and Table 2 (Word and CSV), formatted for reports.
- `figures/`: Figures 1 to 3 (PNG).
- `analysis_ready_data/`: plain numeric CSV files. These can be used in Power BI, QGIS, Excel, R or anything else.

