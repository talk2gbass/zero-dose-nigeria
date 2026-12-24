# data/ (not stored in this repository)

Nothing in this folder is committed to GitHub except this file. The DHS files are
child-level and carry household identifiers (`caseid`, `v001`, `v002`), and the DHS
data-use terms do not allow redistribution.

## What you need to place here

```
data/
  raw/
    dhs/
      NGKR8BFL.dta              Nigeria DHS 2023-24, Children's Recode (KR)
    boundaries/
      nga_admin1.shp (+ .dbf, .shx, .prj, ...)    state boundaries, for Figure 3 only
  processed/                    created by the Python script (cleaned CSVs)
```

## Where to get them

- **NGKR8BFL.dta**: register for free at https://dhsprogram.com, request access to the
  Nigeria 2023-24 survey, and download the Children's Recode in Stata format.
- **Boundaries**: Nigeria admin level 1 (states) from the Humanitarian Data Exchange,
  https://data.humdata.org/en/dataset/cod-ab-nga . Rename or point the script to the
  state-level file as `nga_admin1.shp`. The script matches on the `adm1_name` field.
  If the shapefile is missing, Figure 3 is skipped and every other output is still produced.

## Order of use

1. Run the Python script first. It writes `data/processed/zero-dose_<label>_cleaned_data.csv`.
2. Run the R script second, with the same `SELECTIONS` setting.
