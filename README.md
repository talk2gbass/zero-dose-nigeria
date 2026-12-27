# Zero-Dose Immunization in Nigeria: a Reproducible DHS Pipeline

A two-script pipeline (Python, then R) that estimates zero-dose immunization
prevalence and its predictors among children aged 12-23 months, using the
**2023-24 Nigeria Demographic and Health Survey (NDHS)**. One setting chooses the
area: a single state or zone, any custom mix of states and zones, or the whole
country. The pipeline is designed so that its counts and percentages reproduce
the official DHS tables (for example, Table 15 of the NDHS 2023-24 report).

A child is **zero-dose** when no first dose of the DPT/Pentavalent vaccine is
recorded on the vaccination card or reported by the mother. A child whose
vaccination status is unknown (don't know or missing) is counted as zero-dose,
following the DHS convention, and is kept in the analysis.

## What you get

For each selected region the pipeline writes:

- **Table 1**: weighted characteristics of vaccinated and zero-dose children (Word and CSV).
- **Table 2**: survey-weighted logistic regression, adjusted odds ratios (Word and CSV). In small regions some categories are merged automatically, and the footnote says which.
- **Figures**: forest plot, risk-vulnerability personas, and a state-level prevalence map.
- **Analysis-ready CSVs**: prevalence, odds ratios, persona probabilities and state rates, usable in Power BI, QGIS, Excel or R.
- **An analysis log** in plain language: who is in the analysis, what was produced, what was left out and why.
- **A run manifest** recording the selection, rules, R version and package versions.

Every column of every CSV is described in [`docs/OUTPUTS_SCHEMA.md`](docs/OUTPUTS_SCHEMA.md).

## Data source

The analysis uses the Children's Recode file of the 2023-24 Nigeria DHS
(`NGKR8BFL.dta`), available from [The DHS Program](https://dhsprogram.com).

**No DHS data are included in this repository.** DHS microdata are covered by a
Data Use Agreement that does not allow redistribution, even in recoded form.
To reproduce the analysis, request access to the Nigeria 2023-24 DHS yourself,
then follow [`data/README.md`](data/README.md). State boundaries for the map come
from the [Humanitarian Data Exchange (COD-AB Nigeria)](https://data.humdata.org/en/dataset/cod-ab-nga).

## Repository structure

```
zero-dose-nigeria/
├── data/                     not committed (DHS data); see data/README.md
│   ├── raw/dhs/              NGKR8BFL.dta goes here
│   ├── raw/boundaries/       nga_admin1.shp (for Figure 3)
│   └── processed/            cleaned CSV written by the Python script
├── docs/
│   └── OUTPUTS_SCHEMA.md     column dictionary for every output file
├── scripts/
│   ├── python/               zero_dose_etl_pipeline_national.py
│   └── R/                    zero_dose_analysis_script_national.R
├── outputs/                  aggregate results only (tables, figures, CSVs, logs)
├── METHODOLOGY.md            definitions, codebook, rules, model, limitations
├── requirements.txt          Python packages (pinned)
├── install_r_packages.R      R packages
├── CITATION.cff
├── LICENSE
└── README.md
```

## How to run it

**Tested with** Python 3.14.10 and R 4.5.3 (see `requirements.txt` and `run_manifest.json` for package versions).

1. Place `NGKR8BFL.dta` at `data/raw/dhs/NGKR8BFL.dta` (and the boundary shapefile at `data/raw/boundaries/nga_admin1.shp` if you want Figure 3).
2. Install the packages: `python -m pip install -r requirements.txt`, then in R `source("install_r_packages.R")`.
3. **Choose the area.** Set `SELECTIONS` at the top of the Python script, and set the **same value** at the top of the R script. Examples:
   - one state (Kano): `[{"type": "state", "code": 10}]`
   - one zone (North West): `[{"type": "zone", "code": 1}]`
   - any mix (Kano and Sokoto): `[{"type": "state", "code": 10}, {"type": "state", "code": 1}]`
   - the whole country: `"national"`

   In R the same choices are written as `list(list(type = "state", code = 10))` or `"national"`.
4. Run the Python script first. It builds the cleaned file in `data/processed/`.
5. Run the R script second. It reads that file and writes everything under `outputs/<run_label>/`.

Each different selection gets its own folder, so runs never overwrite one another.

## Methods in brief

- **Sample:** living children (`b5 == 1`) aged 12-23 months (`b19`), the DHS definition. Nobody is removed for an unknown vaccination status or an unknown predictor value.
- **Outcome:** zero-dose unless `h3` (DPT1) **or** `h51` (Pentavalent 1) shows receipt (codes 1, 2, 3).
- **Predictors:** maternal education, household wealth quintile, residence (urban/rural), distance to a health facility (mother's report), place of delivery, antenatal care, and child's sex.
- **Unknown values** stay as an explicit `Unknown` group, so every table uses the same children as the DHS tables. A complete-case model is fitted as a sensitivity check.
- **Design:** survey-weighted logistic regression (`quasibinomial`) accounting for clusters, strata and weights.
- **Small regions:** the script counts events per coefficient (children in the smaller outcome group divided by the number of estimated coefficients). Below the common rule of thumb of 10, wealth and then education are merged into fewer groups, and the merged model is the final model. A factor with an empty group (for example, no zero-dose children among a small education group) is kept by merging when possible, instead of being dropped. Below a floor of 5 no model is fitted. The original-category model is saved as a sensitivity check.
- **Full detail:** see [`METHODOLOGY.md`](METHODOLOGY.md).

## Settings you can change

At the top of the R script (see [`METHODOLOGY.md`](METHODOLOGY.md), section 8):

| Setting | Default | What it does |
|---|---|---|
| `EPV_MODE` | `"collapse"` | `"collapse"` merges categories when events per coefficient is low. `"warn"` never merges or skips; it only reports the ratio. |
| `MIN_EPV` | 10 | Rule of thumb for events per coefficient. |
| `MIN_EPV_FLOOR` | 5 | Below this, even after merging, no model is fitted for the region. |
| `FIGURE_NOTES_IN_IMAGE` | `FALSE` | `TRUE` prints explanatory notes under Figures 1 and 2. The default keeps the images clean. |

## License

The code is released under the [MIT License](LICENSE). The license covers the
code only. It does not cover DHS data, which remain governed by The DHS
Program's Data Use Agreement, or the boundary shapefile, which keeps its own terms.

## Citation and author

See [`CITATION.cff`](CITATION.cff). Please also cite the Nigeria DHS 2023-24 itself.

**Jibrin Godwin**, GitHub: [talk2gbass](https://github.com/talk2gbass)
