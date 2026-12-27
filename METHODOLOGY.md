# Methodology

This document describes how raw NDHS 2023-24 microdata becomes the final outputs
in this repository: every variable used, every recoding decision, every
missing-data rule and every modelling choice. It is written so that another
analyst can audit or reproduce the pipeline without reading the code line by
line. The code remains the final authority, and this document is kept in sync
with it.

**Guiding principle.** Every number the pipeline produces (n, N and percentages)
should match what the official DHS tables show for the same children. For that
reason the pipeline follows the DHS definitions and **never removes a child**
because a vaccination status or a predictor is unknown.

## 1. Data source and sample

- **Source:** Nigeria DHS 2023-24, Children's Recode (`NGKR8BFL.dta`).
- **Area:** set by `SELECTIONS`: one or more zones (`v024`) and/or states (`sstate`), or the whole country. A child is included if they fall in *any* selected zone or state. State code 96 ("abroad") is always dropped because it is not a real administrative unit.
- **Living children:** `b5 == 1`.
- **Age:** `b19` (age in months) from 12 to 23. This is the DHS denominator for basic vaccination coverage.
- **Cross-check:** `b8 == 1` (age in years) is checked against the filter and reported, but is not used to select children.
- **Cohort flow:** every step (all children, after removing "abroad", in the selected area, living, aged 12-23 months, complete-case subset) is written to `zero_dose_cohort_flow_<label>.csv` with unweighted and weighted counts, ready for a STROBE-style diagram.

## 2. Variable codebook

| DHS variable | Meaning | Role in the analysis |
|---|---|---|
| `caseid`, `v002` | Case and household identifiers | Carried in the cleaned file, never analysed. Identifying: the file is never committed. |
| `v001` | Cluster number | Survey design: PSU |
| `v023` | Sample stratum | Survey design: strata |
| `v005` | Sample weight (6 implied decimals) | Divided by 1,000,000 to give `sample_weight` |
| `v024` | Geopolitical zone | Selection and reporting (`zone_code`, `zone_name`) |
| `sstate` | State | Selection and reporting (`state_code`, `state_name`) |
| `b5`, `b19` | Child alive; age in months | Sample definition (section 1) |
| `b8` | Child's age in years | Cross-check only |
| `midx` | Birth index (1 = most recent birth) | Audit only: explains blanks in antenatal care |
| `h3` | DPT1 status (legacy variable) | Outcome (section 3) |
| `h51` | Pentavalent 1 status (current variable) | Outcome (section 3) |
| `v106` | Highest maternal education | `maternal_education` (No Education, Primary, Secondary, Higher) |
| `v190` | Wealth index quintile | `wealth_index` (Poorest to Richest) |
| `v025` | Type of residence | `is_rural` (1 = rural, 0 = urban) |
| `v467d` | Distance to a health facility is a problem (mother's answer) | `distance_barrier` (section 4) |
| `m15` | Place of delivery | `facility_delivery` (section 5) |
| `m14` | Number of antenatal visits | `received_anc` (1 if `m14 > 0`) |
| `b4` | Child's sex | `is_female` (1 = female, 0 = male) |

## 3. Outcome: zero-dose status

**Rule.** A child is **vaccinated** if `h3` *or* `h51` shows a receipt code:

- `1` = date on card
- `2` = mother's report
- `3` = marked on card, no date

Every other child is **zero-dose**, including children whose answer was `0` (not received), `8` (don't know), `9` (missing) or blank on both variables. This follows the DHS convention: nobody leaves the denominator, and unknown status counts as not vaccinated.

```
dose1_combined = 1 if h3 in {1,2,3} or h51 in {1,2,3}, else 0
is_zero_dose   = 1 - dose1_combined
dose1_status_known = 1 if h3 or h51 has a real answer (0,1,2,3); 0 if both are 8, 9 or blank
```

**Why both variables.** The survey carries the legacy DPT1 variable (`h3`) and the current Pentavalent 1 variable (`h51`). Using `h3` alone could misclassify a child whose card records the vaccine under `h51`.

**Checks written to disk.**

- `zero_dose_outcome_rule_check_<label>.csv` compares zero-dose under `h3` alone and under the `h3`-or-`h51` rule, weighted and unweighted. In the Northwest and South South runs the two rules classified every child identically.
- `zero_dose_missingness_by_state_<label>.csv` counts, by state, the codes 8, 9 and blank on each variable, the children with no usable answer on either (counted as zero-dose and kept), and any child for whom the two variables contradict each other.

**Validation against the DHS report.** In the Northwest run the pipeline gave 1,483 children (1,948.5 weighted) and a weighted zero-dose percentage of 53.92%, matching Table 15 of the NDHS 2023-24 report. In the South South run, 87.2% vaccinated matched the same table.

## 4. Missing values and the `Unknown` group

**Codes turned into "unknown" (blank) in the Python script:**

| Variable | Codes treated as unknown |
|---|---|
| `v467d`, `v106` | 8 (don't know), 9 (missing) |
| `m14`, `m15` | 98 (don't know), 99 (missing) |

For `m14`, the codes 8 and 9 are **real visit counts** and are never treated as unknown. `h3` and `h51` are deliberately not recoded, so that 8, 9 and blank can be counted separately before the outcome is built.

**No imputation and no dropping.** A predictor that is unknown stays blank in the cleaned file. The R script then shows it as an explicit **`Unknown`** group:

- **Table 1** shows `Unknown` as its own row with a weighted percentage, so each factor adds to 100%.
- **The main regression** uses all children. `Unknown` is an extra level added *last*, so reference categories do not change.
- **Table 2 and the forest plot leave `Unknown` out.** Its estimate is not interpreted. The footnote tells the reader that it is in `adjusted_odds_ratios_<region>.csv`.
- **Sensitivity model.** The same model is also fitted on children with every predictor known (`model_sample == 1`), written to `adjusted_odds_ratios_complete_case_<region>.csv`. The analysis log reports the largest change in any adjusted odds ratio.

**Where unknowns come from.** `zero_dose_unknown_code_breakdown_<label>.csv` separates "don't know" codes from blanks, and splits blanks by `midx` (the mother's most recent birth versus an earlier one). For antenatal care, an `Unknown` mixes two different situations: the mother did not know (code 98), and the question was not asked (blank, mostly for earlier births). Neither is recoded as "received ANC" or "no ANC", because that would assume the answer.

## 5. Predictor coding

- **Distance to a health facility** (`v467d`, the mother's answer to whether distance is a problem when she needs medical help for herself). Code 1 "Big problem" is coded as the barrier (`distance_barrier = 1`). Codes 0 "No problem" and 2 "Not a big problem" are both coded 0 and labelled **"Not a big problem"**. This is a self-reported perception, not a measured distance.
- **Facility delivery** (`m15`). Clinical facilities are explicit code lists: public sector 21-27; private sector 31, 32, 35-38; NGO and faith-based 41, 42, 46. Codes 33 (pharmacy) and 34 (patent and proprietary medicine vendors) are deliberately **excluded** even though they sit inside the private-sector range, because neither is a legitimate childbirth facility. Faith-based facilities count as clinical delivery. The reference group (`Home/Other`) is home deliveries and any other code.
- **Antenatal care.** `received_anc = 1` if `m14 > 0`.
- **Reference categories.** No Education, Poorest, Urban, Not a big problem, Home/Other, No ANC, Male. Where categories are merged (section 8.2), the first merged group is the reference: No Education/Primary and Poorest/Poorer.

## 6. Survey design

```r
svydesign(ids = ~v001, strata = ~v023, weights = ~sample_weight, nest = TRUE)
options(survey.lonely.psu = "adjust")
```

- `lonely.psu = "adjust"` lets variance estimation continue when a stratum has a single PSU after subsetting to the selected area.
- Each region in a multi-region run is analysed with a design rebuilt from that region's children. This assumes strata nest within states and zones, which holds for the standard DHS sample frame. Check the NDHS sampling chapter if you apply the pipeline to a custom combination.
- Before estimation the design is validated: positive weights and no missing stratum codes.

## 7. Table 1: weighted descriptive characteristics

Built with `gtsummary::tbl_svysummary()` on the survey design, split by zero-dose status. Cells show **unweighted n** and **weighted column percentage**. P-values come from `add_p()` on a survey design, a design-based Rao-Scott adjusted chi-square test, and include the `Unknown` level. The footnotes define Zero-Dose and Vaccinated, explain `Unknown`, and explain the distance wording. The output is written to Word and CSV.

## 8. Table 2: survey-weighted logistic regression

```r
svyglm(is_zero_dose ~ maternal_education + wealth_index + is_rural +
         distance_barrier + facility_delivery + received_anc + is_female,
       design = design, family = quasibinomial(link = "logit"))
```

- `quasibinomial`, not `binomial`, is the standard choice for survey-weighted logistic regression.
- Coefficients are exponentiated to give adjusted odds ratios (aOR) with 95% Wald confidence intervals on the log-odds scale. Reference rows read `1.00 (Ref.)`, with `Reference` in the interval and p-value cells so no cell looks missing. A factor that is not in the model shows `Not in model` in place of the reference row.
- There is no multilevel model.

**Stability safeguards.** Small regions can break a regression, so the script checks the data before and after fitting, and records every decision in the analysis log:

- **Advisory check:** a category with fewer than 10 children triggers a caution that estimates may be unstable.
- **Separation check:** a predictor with a category in which one outcome group is empty (no zero-dose or no vaccinated child) cannot be estimated. For education and wealth the pipeline first tries to merge the groups (section 8.2). If the factor still has an empty group after merging, or cannot be merged (the two-group factors), the **whole factor** is left out of the model. The footnote under Table 2 and the analysis log name the factor and the group that caused it, and Table 2 shows "Not in model" for that factor.
- **Post-fit check:** a coefficient with an implausibly large size (absolute value above 10 on the log-odds scale) removes that predictor, and the model is refitted.
- The `Unknown` group never causes a predictor to be removed.

### 8.1 Events per coefficient

For each region the script counts the children in each outcome group (Zero-Dose and Vaccinated) and divides each count by the number of estimated coefficients (intercept excluded, `Unknown` levels included). The smaller of the two ratios is the one that matters, and both are reported in the analysis log.

A commonly used rule of thumb in logistic regression is at least 10 events per estimated coefficient (Peduzzi et al., 1996). Later work found that problems are often modest between about 5 and 9 events per variable (Vittinghoff and McCulloch, 2007), and no single number is a strict cut-off. The pipeline therefore uses two limits, both set at the top of the R script:

| Setting | Default | Meaning |
|---|---|---|
| `MIN_EPV` | 10 | Rule of thumb. Below it, categories are merged (section 8.2) and the log carries a caution. |
| `MIN_EPV_FLOOR` | 5 | Minimum for fitting a model. Below it, even after every merge, no adjusted model is fitted for the region. Table 1, the prevalence files and the map are still produced. |

The counts are of children, not of survey clusters, so they do not reflect the loss of information caused by the clustered design. Read the ratio as a guide, not as a guarantee.

### 8.2 Merged categories

`EPV_MODE` (default `"collapse"`) controls what happens. With `"warn"` nothing is merged or skipped, and the log only reports the ratio.

The merges are a fixed list in the script (`EPV_COLLAPSE_STEPS`). They depend only on counts, never on the estimates, and are the same for every analyst:

| Order | Factor | Original groups | Merged groups |
|---|---|---|---|
| 1 | Household wealth | Poorest, Poorer, Middle, Richer, Richest | Poorest/Poorer, Middle, Richer/Richest |
| 2 | Maternal education | No Education, Primary, Secondary, Higher | No Education/Primary, Secondary/Higher |

`Unknown` groups are never merged. Table 1 and the prevalence files always keep the original DHS categories.

**Merging for events per coefficient.** If the ratio is 10 or more, nothing is merged. Otherwise the merges are applied in order, stopping as soon as the ratio reaches 10 or the list runs out.

**Merging to rescue a factor.** If a factor has a group with no Zero-Dose (or no Vaccinated) children, it cannot be estimated and would be left out entirely. Before that happens, the pipeline tries the merge for that factor. If the merged groups are no longer empty, the factor stays in the model with the merged groups. If keeping it would push events per coefficient below `MIN_EPV_FLOOR`, the factor is left out instead, and the log says so.

**The merged model is the final model.** Table 2, Figure 1, Figure 2 and `adjusted_odds_ratios_<region>.csv` all come from it. The first merged group of a factor is its reference group, so reference groups differ from regions where nothing was merged. The footnote under Table 2 states what was merged and why. Odds ratios for merged factors cannot be compared directly with those from regions that used the original groups.

**Sensitivity checks written when merging happened.**

- `adjusted_odds_ratios_full_categories_<region>.csv`: the same model with the original categories. A factor that was rescued by merging cannot be estimated with its original groups, so it is absent from this file.
- `adjusted_odds_ratios_complete_case_<region>.csv`: fitted on children with every factor known, using the same merged groups as the final model.

**Worked examples** (NDHS 2023-24 runs).

- *South South:* 69 Zero-Dose children. With the original groups the model has 13 coefficients (5.3 per coefficient). Merging wealth and then education gives 9 coefficients (7.7 per coefficient). This is below 10 but above the floor of 5, so the model is fitted and the log asks for caution.
- *Kaduna:* the Higher education group has 21 children, none Zero-Dose. Education would have been left out. Merged into Secondary/Higher it stays in the model, which raises the model to 11 coefficients (9.2 per coefficient). Wealth is then merged as well, giving 9 coefficients (11.2 per coefficient).
- *North West:* 855 Zero-Dose children and 13 coefficients (65.8 per coefficient). Nothing is merged.

## 9. Prevalence and confidence intervals

Percentages are survey-weighted means. Their 95% confidence intervals use the `"beta"` method (`PROP_CI_METHOD` in the R script), so they always stay between 0% and 100% and remain valid at 0% or 100%. The plain Wald interval can fall below 0 or above 100 for small groups. A final clip at 0 and 100 acts as a safety net.

## 10. Figures

- **Figure 1, forest plot.** Adjusted odds ratios on a log axis, in a fixed logical order (child sex, ANC, delivery place, distance, locality, wealth, education) so that levels of the same factor stay together. `Unknown` groups are not drawn. Long row labels are wrapped onto two or three lines, and the axis marks double each time (0.125, 0.25, 0.5, 1, 2, 4) so they are evenly spaced on the log scale. A single label table (`coef_lookup`) feeds the figure, Table 2 and the CSV, so labels cannot drift apart. When categories were merged, the labels follow the merged groups.
- **Figure 2, personas.** Four illustrative profiles, each a model-based predicted probability of being zero-dose (not an observed subgroup). All are girls.
  1. Advantaged Baseline: Higher education, Richest, Urban, distance not a big problem, facility delivery, received ANC
  2. Simple Rural Disadvantage: Higher education, Poorest, Rural, distance not a big problem, facility delivery, received ANC
  3. Compounded Social Exclusion: No education, Poorest, Rural, distance not a big problem, facility delivery, no ANC
  4. Triple Jeopardy: No education, Poorest, Rural, distance a big problem, home delivery, no ANC

  Personas are unnumbered and sorted by predicted probability. If factors are left out of a regional model, the profile text shortens. If categories were merged, each profile uses the merged group (for example, Higher education becomes Secondary/Higher and Poorest becomes Poorest/Poorer). If fewer than three distinct profiles remain, the figure is skipped and the log says so.

  **Figures are clean images.** Explanatory text (what was merged, what was left out) is not printed inside Figures 1 and 2, because text in an image cannot be edited. It is in the Table 2 footnote and the analysis log. Set `FIGURE_NOTES_IN_IMAGE <- TRUE` in the R script to print it under the figures as well.
- **Figure 3, map.** State-level weighted zero-dose prevalence joined to the admin-1 shapefile by lower-cased state name (`adm1_name`). This is a name match, not a code match, so it is sensitive to spelling differences (for example, "Federal Capital Territory" is spelled in full to match). If the shapefile is missing, the map is skipped and every data file is still written.

## 11. Outputs and reproducibility

- Outputs are organised as `outputs/<run_label>/<region>/{tables, figures, analysis_note, analysis_ready_data}` with a `run_manifest.json` per run. Columns are documented in `docs/OUTPUTS_SCHEMA.md`.
- Child-level data stay in `data/` and are never committed.
- Tested with Python 3.14.10 (pandas 3.1.1, numpy 2.5.5) and R 4.5.3 (survey 4.5, srvyr 1.3.1, gtsummary 2.6.1, gt 1.4.0, dplyr 1.2.1, ggplot2 4.0.4, flextable 0.10.4, sf 1.1.3, and others listed in each `run_manifest.json`).

## 12. Known limitations

- **Cross-sectional survey.** Results describe association, not causation.
- **Recall.** Where there was no card, vaccination status depends on the mother's memory.
- **Unknown vaccination status counts as zero-dose.** This is the DHS convention. It is usually a small share (under 0.5% in the Northwest run), but it can slightly inflate zero-dose prevalence, and the analysis log reports the count for every region.
- **Unknown predictor groups are not interpreted.** In particular, the antenatal-care `Unknown` mixes "don't know" and "not asked", so its estimate has no single meaning.
- **Small regions.** A single state can have few zero-dose children, which gives wide intervals. The pipeline then merges categories (section 8.2), which makes the estimates less detailed (for example, wealth in three groups instead of five) and not directly comparable with regions that kept the original groups. Even after merging, a region can stay below the rule of thumb of 10 events per coefficient, and its estimates should be read with caution. A factor with an empty group that cannot be rescued is left out. The analysis log lists what was merged or left out and why.
- **Self-reported distance.** `distance_barrier` reflects perception, not measured travel distance.
- **Regional scope.** Estimates apply to the selected area and should not be generalised to other areas without re-running the pipeline there.
- **Name-matching map join.** Re-verify the join if you change the shapefile source.
- **Design assumption.** Regional designs assume strata nest within the selected states and zones (section 6).

## 13. References

- Peduzzi P, Concato J, Kemper E, Holford TR, Feinstein AR. A simulation study of the number of events per variable in logistic regression analysis. *J Clin Epidemiol*. 1996;49(12):1373-1379.
- Vittinghoff E, McCulloch CE. Relaxing the rule of ten events per variable in logistic and Cox regression. *Am J Epidemiol*. 2007;165(6):710-718.

## 14. Author

Jibrin Godwin. Methodology documented alongside the pipeline to support independent reproduction and review.
