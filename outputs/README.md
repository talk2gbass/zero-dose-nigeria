# Outputs guide

Everything under `outputs/` is a RESULT of the pipeline. Child-level data stays in `data/` and should not be shared.

```
outputs/
  data_missingness_summary/   missing-data audit (from the Python script)
  <run_label>/                one folder per selection, so runs never overwrite each other
    run_manifest.json         the selection, date and package versions used
    _combined/                pooled results (only when 2+ regions are selected)
    <region>/                 one folder per state or zone
      tables/                 Table 1 and Table 2 (.docx and .csv)
      figures/                Figures 1-3 (.png)
      analysis_note/          <region>_analysis_log.md  (read this first)
      analysis_ready_data/    plain numeric CSVs
        prevalence/  model_estimates/  spatial/
```

## Which files are for what?

- **`analysis_note/`**: a plain-language log of what was produced, what was left out and why. Read it first.
- **`tables/`**: formatted for reading in reports. The CSVs contain text such as `Reference`, `1.00 (Ref.)` and `<0.001`, so they are NOT meant for calculations or dashboards.
- **`analysis_ready_data/`**: plain numbers, ready for Power BI, QGIS, Excel, R or any other tool. These are not specific to any one tool.
- **`figures/`**: images for papers and slides.

## Reading the results

- **`Unknown` is a real group, not a missing value.** A child whose answer for a factor was "don't know" or not asked is kept and shown as its own `Unknown` row (Table 1, the prevalence files and the model). Nobody is dropped for an unknown predictor value, so the numbers match the DHS tables.
- **Table 2 and the forest plot leave `Unknown` out.** Its estimate is not interpreted. It is still in `analysis_ready_data/model_estimates/adjusted_odds_ratios_<region>.csv`, and the Table 2 footnote says so.
- **`adjusted_odds_ratios_complete_case_<region>.csv` is the sensitivity model.** It is the same model fitted only on children with every factor known. Compare it with the main model to see whether the `Unknown` groups change the conclusions.
- **Column meanings** for every CSV are listed in `docs/OUTPUTS_SCHEMA.md` in the repository.

