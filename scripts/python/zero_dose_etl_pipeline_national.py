import sys
from pathlib import Path

import numpy as np
import pandas as pd

# ==========================================
# ANALYSIS SELECTION CONFIGURATION
# Change ONLY this block to control what the pipeline runs for.
#
# Three ways to set SELECTIONS:
#
#   1) A single zone:
#        SELECTIONS = [{"type": "zone", "code": 1}]
#
#   2) A single state:
#        SELECTIONS = [{"type": "state", "code": 10}]
#
#   3) Any custom combination of zones AND/OR states (multi-select):
#        SELECTIONS = [
#            {"type": "zone", "code": 1},
#            {"type": "state", "code": 10},
#            {"type": "state", "code": 36},
#        ]
#
#   4) The whole country:
#        SELECTIONS = "national"
#
# A child is included if they fall in ANY of the listed zones/states (a union,
# not an intersection) - e.g. "zone 1 + state 36" includes every child in the
# North West zone PLUS every child in Lagos state. This cleaned CSV is then
# read by the companion R script (zero_dose_analysis_script_national.R), which
# MUST use the exact same SELECTIONS value to find the matching file and to
# know how to split the combined cohort back into per-region models.
# =================================================================================================

SELECTIONS = [ {"type": "zone", "code": 5} ]  #South South only
# ==============================================================================================
# VERIFIED REFERENCE TABLES
# Pulled directly from this project's NGKR8BFL.dta value labels
# (attr(raw$v024, "labels") / attr(raw$sstate, "labels")) - never guessed.
# =======================================================================================

ZONE_NAMES = {
    1: "North West",
    2: "North East",
    3: "North Central",
    4: "South East",
    5: "South South",
    6: "South West",
}

# State code 96 ("abroad") is intentionally NOT included here - it is not a
# real administrative unit, has no shapefile polygon, and is excluded from
# every geographic breakdown (see EXCLUDED_STATE_CODES below).
STATE_NAMES = {
    1: "Sokoto", 
    2: "Zamfara", 
    3: "Katsina", 
    4: "Jigawa", 
    5: "Yobe", 
    6: "Borno",
    7: "Adamawa", 
    8: "Gombe", 
    9: "Bauchi", 
    10: "Kano", 
    11: "Kaduna", 
    12: "Kebbi",
    13: "Niger", 
    14: "Federal Capital Territory", 
    15: "Nasarawa", 
    16: "Plateau",
    17: "Taraba", 
    18: "Benue", 
    19: "Kogi", 
    20: "Kwara", 
    21: "Oyo", 
    22: "Osun",
    23: "Ekiti", 
    24: "Ondo", 
    25: "Edo", 
    26: "Anambra", 
    27: "Enugu", 
    28: "Ebonyi",
    29: "Cross River", 
    30: "Akwa Ibom", 
    31: "Abia", 
    32: "Imo", 
    33: "Rivers",
    34: "Bayelsa", 
    35: "Delta", 
    36: "Lagos", 
    37: "Ogun",
}
# NOTE: code 14 is spelled out in full ("Federal Capital Territory") rather
# than the DHS label's abbreviation ("fct"), specifically to match the
# shapefile's adm1_name field exactly - this was a verified mismatch,
# confirmed against data/raw/boundaries/nga_admin1.shp.

EXCLUDED_STATE_CODES = [96]  # "abroad" - not a real state, dropped everywhere

# Which zone each state belongs to. Verified directly against the
# NGKR8BFL.dta codebook ordering.
STATE_TO_ZONE = {
    1: 1, 2: 1, 3: 1, 4: 1, 10: 1, 11: 1, 12: 1,                      # North West
    5: 2, 6: 2, 7: 2, 8: 2, 9: 2, 17: 2,                              # North East
    13: 3, 14: 3, 15: 3, 16: 3, 18: 3, 19: 3, 20: 3,                  # North Central
    26: 4, 27: 4, 28: 4, 31: 4, 32: 4,                                # South East
    29: 5, 30: 5, 33: 5, 34: 5, 35: 5,                                # South South
    21: 6, 22: 6, 23: 6, 24: 6, 25: 6, 36: 6, 37: 6,                  # South West
}


def _slugify(label: str) -> str:
    """Turns a human label into a safe filename fragment, e.g.
    'Federal Capital Territory' -> 'federal_capital_territory'."""
    return label.lower().replace(" ", "_").replace("/", "_")


def _validate_selections(selections):
    if selections == "national":
        return
    if not isinstance(selections, list) or len(selections) == 0:
        raise ValueError(
            "SELECTIONS must be either the string 'national' or a non-empty "
            "list of {'type': 'zone'|'state', 'code': <int>} dicts."
        )
    for sel in selections:
        if sel.get("type") == "zone":
            if sel.get("code") not in ZONE_NAMES:
                raise ValueError(f"Unknown zone code {sel.get('code')}. Valid: {sorted(ZONE_NAMES)}")
        elif sel.get("type") == "state":
            if sel.get("code") not in STATE_NAMES:
                raise ValueError(f"Unknown state code {sel.get('code')}. Valid: {sorted(STATE_NAMES)}")
        else:
            raise ValueError(f"Selection type must be 'zone' or 'state', got {sel.get('type')!r}")


def resolve_selection_label(selections) -> str:
    """Builds the combined output-file label for a given SELECTIONS value.
    Single-zone/single-state selections collapse to the plain region name
    (unchanged from the original single-scope pipeline); multi-selects join
    every unit's slug with underscores, in the order given."""
    if selections == "national":
        return "national"
    parts = []
    for sel in selections:
        if sel["type"] == "zone":
            parts.append(_slugify(ZONE_NAMES[sel["code"]]))
        else:
            parts.append(_slugify(STATE_NAMES[sel["code"]]))
    return "_".join(parts)


def build_selection_mask(df: pd.DataFrame, selections) -> pd.Series:
    """Returns a boolean mask: True for any child falling in ANY selected
    zone or state (a union). 'national' selects everyone."""
    if selections == "national":
        return pd.Series(True, index=df.index)
    mask = pd.Series(False, index=df.index)
    for sel in selections:
        if sel["type"] == "zone":
            mask = mask | (df["v024"] == sel["code"])
        else:
            mask = mask | (df["sstate"] == sel["code"])
    return mask


_validate_selections(SELECTIONS)
OUTPUT_LABEL = resolve_selection_label(SELECTIONS)

# ==========================================
# PATHS
# ==========================================

BASE_DIR = Path(__file__).resolve().parents[2]

INPUT_DTA = BASE_DIR / "data" / "raw" / "dhs" / "NGKR8BFL.dta"
OUTPUT_CSV = BASE_DIR / "data" / "processed" / f"zero-dose_{OUTPUT_LABEL}_cleaned_data.csv"
# Data-quality audit, not an analysis table: lives in its own folder, apart from
# the R script's tables/figures. Input and cleaned-data paths above are unchanged.
AUDIT_CSV = BASE_DIR / "outputs" / "data_missingness_summary" / f"zero_dose_missingness_by_state_{OUTPUT_LABEL}.csv"

# ==========================================
# SCHEMA CONFIG (unchanged from the Northwest pipeline - verified identical
# meaning nationally; see METHODOLOGY.md for the full variable codebook)
# ==========================================

ANALYTICAL_COLUMNS = [
    'caseid', 'v001', 'v002', 'v023', 'v024', 'sstate', 'v005',
    'h3', 'h51', 'v025', 'v467d', 'm14', 'm15', 'b4', 'v106', 'v190', 'b8',
    'b5', 'b19', 'midx'
]

SCHEMA_EXPECTED_TYPES = {
    'caseid': 'object', 'v001': 'numeric', 'v002': 'numeric', 'v024': 'numeric',
    'sstate': 'numeric', 'v005': 'numeric', 'h3': 'numeric', 'h51': 'numeric',
    'v023': 'numeric', 'v025': 'numeric', 'v467d': 'numeric', 'm14': 'numeric',
    'm15': 'numeric', 'b4': 'numeric', 'v106': 'numeric', 'v190': 'numeric', 'b8': 'numeric',
    'b5': 'numeric', 'b19': 'numeric', 'midx': 'numeric'
}

# NOTE: h3 and h51 are deliberately NOT in this map. Their 8 ("don't know") and
# 9 ("missing") codes must stay visible until the dose-1 outcome has been
# built and audited (see DOSE 1 DEFINITION below). Erasing them to NaN first
# would make it impossible to count them separately from blank values.
# Every "don't know" (8 / 98) and "missing" (9 / 99) code becomes blank here, so
# an unknown answer is never silently read as "no" or as a real category.
MISSINGNESS_MAP = {
    'v467d': [8, 9],
    'm15': [98, 99],
    'v106': [8, 9],
    'm14': [98, 99],
}

# ==========================================
# DOSE 1 DEFINITION (fixed - follows the official DHS convention)
#
# Every living child aged 12-23 months stays in the sample. A child counts as
# VACCINATED for dose 1 if EITHER the legacy DPT1 variable (h3) OR the current
# Pentavalent1 variable (h51) shows a receipt code:
#     1 = date on card, 2 = mother's report, 3 = marked on card (no date)
# Everything else - "no" (0), "don't know" (8), "missing" (9) or blank on both
# variables - counts as NOT vaccinated (zero-dose). No child is dropped for an
# unknown vaccination status.
#
# `dose1_status_known` is written to the cleaned file as a record: 1 if at
# least one variable has a real answer (0, 1, 2 or 3), 0 if both are 8, 9 or
# blank. Filtering to dose1_status_known == 1 reproduces a complete-case cohort.
# ==========================================
DOSE1_SOURCE_COLUMNS = ['h3', 'h51']
DOSE1_RECEIVED_CODES = [1, 2, 3]
DOSE1_ANSWERED_CODES = [0, 1, 2, 3]
DOSE1_EXPECTED_CODES = [0, 1, 2, 3, 8, 9]

# ==========================================
# PREDICTORS WITH UNKNOWN VALUES (fixed - also follows the DHS convention)
#
# No child is ever removed, and no value is ever imputed, because a predictor
# is "don't know" or missing. Unknown predictor values stay BLANK in the
# cleaned file, so the companion R script can show them as "Unknown" in the
# descriptive tables, prevalence figures and maps (matching the DHS report).
#
# `model_sample` is written to the cleaned file as 1 when EVERY predictor is
# known and 0 when at least one is unknown. The R script's main regression keeps
# every child (unknown values form an explicit "Unknown" level); model_sample
# marks the complete-case sample used for the sensitivity model.
# ==========================================
PREDICTOR_SOURCE_COLUMNS = ['v025', 'v467d', 'm14', 'm15', 'b4', 'v106', 'v190']

# Verified against the actual m15 value labels in NGKR8BFL.dta: codes 33
# ("pharmacy") and 34 ("patent and proprietary medicine vendors") are
# DELIBERATELY excluded even though they fall inside the 31-38 private-sector
# numeric range - neither is a legitimate childbirth facility with skilled
# attendance.
CLINICAL_FACILITY_CODES = [
    21, 22, 23, 24, 25, 26, 27,  # Public Sector
    31, 32, 35, 36, 37, 38,      # Private Sector (33, 34 excluded - see above)
    41, 42, 46,                  # NGO / Faith-Based
]

DESIGN_AND_ID_COLUMNS = ['caseid', 'v001', 'v002', 'v023', 'v024', 'sstate']

# ==========================================
# PIPELINE MODULES
# ==========================================

# Sample sizes at each stage, for the STROBE flow diagram. Filled in as the
# pipeline runs and written out at the end by export_cohort_flow().
COHORT_FLOW = []


def _record_flow(step: str, df: pd.DataFrame, substep: bool = False):
    """Logs how many children (unweighted) and what weighted total (sum of
    v005 / 1,000,000, or sample_weight once it exists) are present at a stage.
    A `substep` row describes a subgroup of the row above it, not a removal."""
    if 'sample_weight' in df.columns:
        weighted = float(df['sample_weight'].sum())
    elif 'v005' in df.columns:
        weighted = float(df['v005'].sum() / 1000000)
    else:
        weighted = float('nan')
    COHORT_FLOW.append({
        'step': step, 'n_children': int(len(df)),
        'weighted_n': round(weighted, 1), 'substep': substep,
    })


def export_cohort_flow(output_path: Path):
    rows = []
    previous_n = None
    for rec in COHORT_FLOW:
        removed = ""
        if not rec['substep']:
            if previous_n is not None:
                removed = previous_n - rec['n_children']
            previous_n = rec['n_children']
        rows.append({
            'step': rec['step'],
            'unweighted_n': rec['n_children'],
            'weighted_n': rec['weighted_n'],
            'removed_at_this_step': removed,
        })
    flow = pd.DataFrame(rows)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    flow.to_csv(output_path, index=False)
    print("\n[Flow] Cohort flow (for the STROBE diagram):")
    print(flow.to_string(index=False))
    print(f"[Flow] File generated: {output_path}")


def load_raw_data(file_path: Path) -> pd.DataFrame:
    if not file_path.exists():
        raise FileNotFoundError(f"Critical Error: Source file not found at '{file_path}'")
    print(f"[1/7] Ingesting raw stata file: {file_path}...")
    return pd.read_stata(file_path, convert_categoricals=False)


def isolate_cohort(df: pd.DataFrame) -> pd.DataFrame:
    """Filters to every child in ANY selected zone/state (or everyone, for
    'national'), and always drops the 'abroad' state code, since it has no
    shapefile polygon and cannot be assigned to any zone or state breakdown."""
    print(f"[2/7] Subsetting for SELECTIONS={SELECTIONS!r} (label: {OUTPUT_LABEL})...")

    _record_flow("All children in the raw file", df)

    df = df[~df['sstate'].isin(EXCLUDED_STATE_CODES)].copy()
    _record_flow("After removing 'abroad' (state code 96)", df)

    mask = build_selection_mask(df, SELECTIONS)
    df = df[mask].copy()
    _record_flow("In the selected zone(s)/state(s)", df)

    if len(df) == 0:
        raise ValueError(
            f"Zero records found for SELECTIONS={SELECTIONS!r}. "
            "Verify the dataset contains valid records for this selection."
        )

    missing_cols = [col for col in ANALYTICAL_COLUMNS if col not in df.columns]
    if missing_cols:
        raise KeyError(f"The following required variables are missing from the dataset: {missing_cols}")

    return df[ANALYTICAL_COLUMNS].copy()


def validate_schema(df: pd.DataFrame, schema: dict):
    print("[3/7] Initiating programmatic schema verification...")
    for col, expected in schema.items():
        if col not in df.columns:
            raise KeyError(f"Validation Failed: Required column '{col}' is missing.")
        if expected == 'numeric':
            if not pd.api.types.is_numeric_dtype(df[col]):
                raise TypeError(f"Validation Failed: Column '{col}' must be numeric.")
        elif expected in ('string', 'object'):
            if not pd.api.types.is_string_dtype(df[col]):
                raise TypeError(f"Validation Failed: Column '{col}' must be a string/text type.")
    print("      SUCCESS: Structural schema verification completed.")


def filter_children_12_23(df: pd.DataFrame) -> pd.DataFrame:
    """DHS denominator for vaccination coverage: LIVING children (b5 == 1)
    whose age in months (b19) is 12 to 23. Runs before any predictor is
    looked at, so no predictor can ever remove a child here. b8 (age in
    completed years) is kept only as a cross-check."""
    print("[3b/7] Applying the DHS denominator: living children (b5 == 1) aged 12-23 months (b19)...")
    living = df[df['b5'] == 1].copy()
    _record_flow("Living children (b5 == 1)", living)
    cohort = living[living['b19'].between(12, 23)].copy()
    if len(cohort) == 0:
        raise ValueError(
            "DHS age filter (b5 == 1 and b19 between 12 and 23) resulted in zero records. "
            "Verify the dataset contains valid records for this selection."
        )
    _record_flow("Living children aged 12-23 months (b5 == 1, b19 12-23)", cohort)
    print(f"      Removed: {len(df) - len(living)} deceased children (b5 != 1), "
          f"{len(living) - len(cohort)} living children outside 12-23 months.")
    n_diff = int((cohort['b8'] != 1).sum())
    if n_diff == 0:
        print("      PASS: b8 agrees with b19 for every child (b8 == 1 for all).")
    else:
        print(f"      WARNING: b8 is not 1 for {n_diff} children whose b19 is 12-23 - check the data.")
    return cohort


def report_unknown_codes(df: pd.DataFrame, output_path: Path) -> pd.DataFrame:
    """Reference record of WHERE unknown predictor answers come from, using the
    raw codes (run before normalize_missing_values): don't-know / missing codes
    versus blanks, and for blanks whether the child is the mother's most recent
    birth (midx == 1) or an earlier one (midx > 1, where DHS often did not ask).
    FOR RECORD ONLY: nothing is changed, nobody is removed."""
    print("\n[Audit] Where do unknown predictor answers come from? (reference only)")
    # Which codes mean "don't know" / "missing" for each variable. For m14 (number
    # of visits) 8 and 9 are REAL counts, so they are never treated as unknown.
    unknown_codes = {'v106': [8, 9], 'v467d': [8, 9], 'm14': [98, 99], 'm15': [98, 99]}
    rows = []
    for col, codes in unknown_codes.items():
        blank = df[col].isna()
        row = {'variable': col, 'total_children_12_23m': int(len(df))}
        for code in (8, 9, 98, 99):
            row[f'code_{code}'] = int((df[col] == code).sum()) if code in codes else np.nan
        row['blank_last_birth_midx_1'] = int((blank & (df['midx'] == 1)).sum())
        row['blank_earlier_birth_midx_gt_1'] = int((blank & (df['midx'] > 1)).sum())
        row['blank_midx_missing'] = int((blank & df['midx'].isna()).sum())
        rows.append(row)
    record = pd.DataFrame(rows)
    count_cols = [c for c in record.columns if c.startswith(('code_', 'blank_'))]
    record[count_cols] = record[count_cols].astype('Int64')
    record['total_unknown'] = record[count_cols].sum(axis=1).astype(int)
    record['percentage_unknown'] = (record['total_unknown'] / record['total_children_12_23m'] * 100).round(2)
    print(record.to_string(index=False))
    output_path.parent.mkdir(parents=True, exist_ok=True)
    record.to_csv(output_path, index=False)
    print(f"[Audit] File generated: {output_path}")
    return record


def normalize_missing_values(df: pd.DataFrame, missing_map: dict) -> pd.DataFrame:
    df_clean = df.copy()
    for col, placeholders in missing_map.items():
        if col not in df_clean.columns:
            print(f"      Warning: Column '{col}' not found in data. Skipping missingness normalization for this variable.")
            continue
        df_clean[col] = df_clean[col].replace(placeholders, np.nan)
    return df_clean


def build_combined_dose1_outcome(df: pd.DataFrame, rule_check_path: Path = None) -> pd.DataFrame:
    """Builds the dose-1 outcome using the fixed DHS rule (see DOSE 1
    DEFINITION in the config section). A child received dose 1 if EITHER the
    legacy DPT1 variable (h3) OR the current Pentavalent1 variable (h51) shows
    a receipt code (1/2/3). Everything else - including 8, 9 and blank on both
    variables - counts as NOT vaccinated, so the outcome never contains a
    blank and no child is dropped.

    Also adds `dose1_status_known` (1 if at least one variable has a real
    answer, 0 if both are 8/9/blank), kept purely as a record. Must run on the
    RAW h3/h51 codes, so 8 and 9 are still distinguishable from blanks."""
    df = df.copy()

    for col in DOSE1_SOURCE_COLUMNS:
        unexpected = df.loc[df[col].notna() & ~df[col].isin(DOSE1_EXPECTED_CODES), col]
        if len(unexpected) > 0:
            print(
                f"      WARNING: '{col}' contains unexpected code(s) {sorted(unexpected.unique().tolist())} "
                f"({len(unexpected)} children). They are counted as NOT vaccinated - please check the codebook."
            )

    received = df['h3'].isin(DOSE1_RECEIVED_CODES) | df['h51'].isin(DOSE1_RECEIVED_CODES)
    answered = df['h3'].isin(DOSE1_ANSWERED_CODES) | df['h51'].isin(DOSE1_ANSWERED_CODES)

    df['dose1_combined'] = received.astype(int)
    df['dose1_status_known'] = answered.astype(int)

    n_unknown = int((df['dose1_status_known'] == 0).sum())
    print(
        f"      Dose-1 rule applied: {n_unknown} of {len(df)} children ({n_unknown / len(df):.2%}) have no usable "
        "answer on h3 or h51; they are counted as zero-dose and kept in the sample."
    )
    _record_flow(
        "  of which: no usable answer on h3 or h51 (counted as zero-dose, kept)",
        df[df['dose1_status_known'] == 0], substep=True
    )

    # Reference check for reviewers: does adding h51 change the DHS (h3-only)
    # zero-dose figure? The pipeline's outcome stays the h3-or-h51 rule.
    weights = df['v005'] / 1000000
    zero_h3_only = ~df['h3'].isin(DOSE1_RECEIVED_CODES)
    zero_pipeline = df['dose1_combined'] == 0
    check_rows = []
    for rule_name, zero_mask in (("h3 alone (DHS DPT1)", zero_h3_only),
                                 ("h3 or h51 (pipeline rule)", zero_pipeline)):
        check_rows.append({
            'rule': rule_name,
            'children': int(len(df)),
            'zero_dose_unweighted_n': int(zero_mask.sum()),
            'zero_dose_unweighted_pct': round(float(zero_mask.mean() * 100), 2),
            'zero_dose_weighted_pct': round(float(weights[zero_mask].sum() / weights.sum() * 100), 2),
        })
    rule_check = pd.DataFrame(check_rows)
    n_rule_diff = int((zero_h3_only != zero_pipeline).sum())
    print("      [Check] Zero-dose under each rule:")
    print(rule_check.to_string(index=False))
    if n_rule_diff == 0:
        print("      PASS: h3 alone and h3-or-h51 classify every child identically.")
    else:
        print(f"      NOTE: the two rules classify {n_rule_diff} children differently (h51 shows receipt where h3 does not).")
    if rule_check_path is not None:
        rule_check_path.parent.mkdir(parents=True, exist_ok=True)
        rule_check.to_csv(rule_check_path, index=False)
        print(f"      [Check] File generated: {rule_check_path}")
    return df


def run_data_integrity_audits(df: pd.DataFrame):
    print("[4/7] Running clinical data-integrity audits...")
    if len(df) == 0:
        print("      WARNING: Empty dataframe - cannot calculate sex ratio.")
        return
    female_proportion = (df['b4'] == 2).sum() / len(df)
    print(f"      AUDIT -> Calculated female infant proportion: {female_proportion:.4f}")
    if not (0.45 <= female_proportion <= 0.55):
        print("      WARNING!: Skewed biological sex ratio detected. Confirm SELECTIONS parameters!")
    else:
        print("      PASS!: Child sex distribution aligns with baseline biological expectations.")
    if not df['v190'].dropna().isin([1, 2, 3, 4, 5]).all():
        print("     WARNING: Out-of-bounds values found within Wealth Index (v190)!")
    else:
        print("      PASS: Wealth Index values occupy expected [1-5] boundaries.")


def check_for_missingness_bias(df: pd.DataFrame, state_col: str, output_path: Path):
    """Reference record of how many children had no usable dose-1 answer, by
    state. FOR RECORD ONLY: under the DHS rule these children are counted as
    zero-dose and kept - nothing is dropped. Must run on the raw h3/h51 codes
    (after build_combined_dose1_outcome, before any imputation or dropping)."""
    print("\n[Audit] Dose-1 vaccination status record by State (reference only - no child is removed)...")

    received = [1, 2, 3]
    work = pd.DataFrame({
        state_col: df[state_col].values,
        'h3_code_8': (df['h3'] == 8).values,
        'h3_code_9': (df['h3'] == 9).values,
        'h3_blank': df['h3'].isna().values,
        'h51_code_8': (df['h51'] == 8).values,
        'h51_code_9': (df['h51'] == 9).values,
        'h51_blank': df['h51'].isna().values,
        'both_unknown': (df['dose1_status_known'] == 0).values,
        'h3_h51_disagree': (
            (df['h3'].isin(received) & (df['h51'] == 0)) |
            ((df['h3'] == 0) & df['h51'].isin(received))
        ).values,
    })

    summary = work.groupby(state_col).agg(
        total_children_12_23m=('both_unknown', 'size'),
        h3_code_8=('h3_code_8', 'sum'),
        h3_code_9=('h3_code_9', 'sum'),
        h3_blank=('h3_blank', 'sum'),
        h51_code_8=('h51_code_8', 'sum'),
        h51_code_9=('h51_code_9', 'sum'),
        h51_blank=('h51_blank', 'sum'),
        both_unknown_counted_as_zero_dose=('both_unknown', 'sum'),
        h3_h51_disagree=('h3_h51_disagree', 'sum'),
    )
    summary.index = summary.index.map(lambda x: STATE_NAMES.get(x, f"Unknown({x})"))
    summary.index.name = 'State'
    summary.loc['All selected states'] = summary.sum()
    summary = summary.astype(int)

    summary['both_unknown_percentage'] = (
        summary['both_unknown_counted_as_zero_dose'] / summary['total_children_12_23m'] * 100
    ).round(2)
    summary = summary[[
        'total_children_12_23m', 'h3_code_8', 'h3_code_9', 'h3_blank',
        'h51_code_8', 'h51_code_9', 'h51_blank',
        'both_unknown_counted_as_zero_dose', 'both_unknown_percentage', 'h3_h51_disagree'
    ]]
    summary['treatment'] = "Counted as unvaccinated (zero-dose); child kept in the analysis"

    printable = summary.drop(columns='treatment')
    states_sorted = printable.drop(index='All selected states').sort_values(by='both_unknown_percentage', ascending=False)
    print(pd.concat([states_sorted, printable.loc[['All selected states']]]).to_string())
    output_path.parent.mkdir(parents=True, exist_ok=True)
    summary.to_csv(output_path)
    print(f"\n[Audit] File generated: {output_path}")

    overall = summary.loc['All selected states']
    print(
        f"[Audit] {overall['both_unknown_counted_as_zero_dose']} of {overall['total_children_12_23m']} children "
        f"({overall['both_unknown_percentage']:.2f}%) have no usable answer on h3 or h51 (counted as zero-dose, kept)."
    )
    if overall['h3_h51_disagree'] > 0:
        print(f"[Audit] NOTE: h3 and h51 disagree for {overall['h3_h51_disagree']} children "
              "(one says 'no', the other says 'received'). Either variable showing receipt counts as vaccinated.")
    else:
        print("[Audit] PASS: h3 and h51 never contradict each other.")


def report_predictor_missingness(df: pd.DataFrame, outcome_col: str, output_path: Path) -> pd.DataFrame:
    """Records how many children have an unknown value on each predictor.
    FOR RECORD ONLY: nobody is dropped and nothing is imputed. Unknown values
    stay blank and are carried to the cleaned file (see PREDICTORS WITH
    UNKNOWN VALUES in the config section)."""
    print("[5/7] Recording unknown predictor values (reference only - no child is removed, nothing is imputed)...")

    # Under the DHS rule the outcome is never blank, so no child is dropped for
    # an unknown vaccination status. A blank here would mean a bug upstream.
    if df[outcome_col].isnull().any():
        raise ValueError(
            f"Unexpected blank values in '{outcome_col}'. Under the DHS rule the dose-1 outcome must never be blank."
        )

    rows = []
    for col in PREDICTOR_SOURCE_COLUMNS:
        n_unknown = int(df[col].isnull().sum())
        rows.append({
            'variable': col,
            'children_with_unknown_value': n_unknown,
            'percentage': round(n_unknown / len(df) * 100, 2),
            'treatment': "Kept as unknown; included in descriptive results and shown as an 'Unknown' level in the regression",
        })
        if n_unknown > 0:
            print(f"      Unknown values kept: '{col}' - {n_unknown} children ({n_unknown / len(df):.2%}).")
    record = pd.DataFrame(rows)
    if record['children_with_unknown_value'].sum() == 0:
        print("      PASS: No unknown predictor values.")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    record.to_csv(output_path, index=False)
    print(f"      [Audit] File generated: {output_path}")
    return record


def transform_and_engineer(df: pd.DataFrame, apply_engineering: bool = True) -> pd.DataFrame:
    print("[6/7] Transforming features (the 12-23 month sample was already fixed by filter_children_12_23)...")
    df_final = df.copy()

    if not apply_engineering:
        return df_final

    # Survey-design variables and weights must be complete. Predictors are
    # allowed to be unknown (they stay blank and are flagged by model_sample).
    design_vars = ['v001', 'v002', 'v023', 'v024', 'sstate', 'v005', 'b8']
    missing_design = [var for var in design_vars if df_final[var].isna().any()]
    if missing_design:
        raise ValueError(
            f"Unexpected missing values in survey-design variables or weights: {missing_design}"
        )
    print("      PASS: Survey-design variables and weights are complete.")

    # A blank outcome would silently become 0 ("vaccinated") below, so stop instead.
    if df_final['dose1_combined'].isna().any():
        raise ValueError("Unexpected blank values in the dose-1 outcome 'dose1_combined'.")

    def _binary_or_unknown(condition: pd.Series, source: pd.Series) -> pd.Series:
        """1/0 from `condition`, but blank (not 0) wherever the source value is unknown."""
        return condition.astype(float).where(source.notna()).astype('Int64')

    df_final['is_zero_dose'] = (df_final['dose1_combined'] == 0).astype(int)
    df_final['is_rural'] = _binary_or_unknown(df_final['v025'] == 2, df_final['v025'])
    df_final['distance_barrier'] = _binary_or_unknown(df_final['v467d'] == 1, df_final['v467d'])
    df_final['is_female'] = _binary_or_unknown(df_final['b4'] == 2, df_final['b4'])
    df_final['facility_delivery'] = _binary_or_unknown(df_final['m15'].isin(CLINICAL_FACILITY_CODES), df_final['m15'])
    df_final['received_anc'] = _binary_or_unknown(df_final['m14'] > 0, df_final['m14'])
    df_final['sample_weight'] = df_final['v005'] / 1000000

    # zone_code/state_code are BOTH always retained, regardless of selection -
    # the companion R script relies on these to re-split a combined, multi-
    # selection cohort back into its individual zone/state units.
    target_columns = [
        'caseid', 'v001', 'v002', 'v023', 'v024', 'sstate',
        'sample_weight', 'is_zero_dose', 'dose1_status_known', 'v106', 'v190', 'is_rural',
        'distance_barrier', 'facility_delivery', 'received_anc', 'is_female', 'b8'
    ]
    df_final = df_final[target_columns].copy()

    df_final = df_final.rename(columns={
        'v106': 'maternal_education', 'v190': 'wealth_index',
        'sstate': 'state_code', 'v024': 'zone_code'
    })

    # An unknown education/wealth value stays blank; only a code that is
    # present but not in the codebook is an error.
    education_labels = {0: "No Education", 1: "Primary", 2: "Secondary", 3: "Higher"}
    education_codes = df_final['maternal_education'].copy()
    df_final['maternal_education'] = education_codes.map(education_labels)
    if (education_codes.notna() & df_final['maternal_education'].isnull()).any():
        raise ValueError("Unexpected maternal education codes detected.")

    wealth_labels = {1: "Poorest", 2: "Poorer", 3: "Middle", 4: "Richer", 5: "Richest"}
    wealth_codes = df_final['wealth_index'].copy()
    df_final['wealth_index'] = wealth_codes.map(wealth_labels)
    if (wealth_codes.notna() & df_final['wealth_index'].isnull()).any():
        raise ValueError("Unexpected wealth index codes detected.")

    # model_sample: 1 if every predictor is known (usable by the regression),
    # 0 if at least one is unknown. Nobody is removed - this is only a flag.
    predictor_columns = [
        'maternal_education', 'wealth_index', 'is_rural', 'distance_barrier',
        'facility_delivery', 'received_anc', 'is_female'
    ]
    df_final['model_sample'] = df_final[predictor_columns].notna().all(axis=1).astype(int)
    n_unknown = int((df_final['model_sample'] == 0).sum())
    print(
        f"      {n_unknown} of {len(df_final)} children ({n_unknown / len(df_final):.2%}) have at least one unknown "
        "predictor value; they are kept in the cleaned file; model_sample = 0 marks them for the complete-case sensitivity model only."
    )

    df_final['state_name'] = df_final['state_code'].map(STATE_NAMES)
    if df_final['state_name'].isnull().sum() > 0:
        raise ValueError("Unexpected state codes detected (check EXCLUDED_STATE_CODES / STATE_NAMES).")

    df_final['zone_name'] = df_final['zone_code'].map(ZONE_NAMES)
    if df_final['zone_name'].isnull().sum() > 0:
        raise ValueError("Unexpected zone codes detected.")

    return df_final


def export_clean_contract(df: pd.DataFrame, output_path: Path):
    print(f"[7/7] Locking analytic contract in storage...")
    output_path.parent.mkdir(parents=True, exist_ok=True)
    df.to_csv(output_path, index=False)
    print(f"      SUCCESS: Clean analytical file generated: '{output_path}' ({len(df)} records).")


def run_pipeline(input_file: Path, output_file: Path, audit_file: Path):
    try:
        COHORT_FLOW.clear()
        flow_file = audit_file.with_name(f"zero_dose_cohort_flow_{OUTPUT_LABEL}.csv")
        predictor_record_file = audit_file.with_name(f"zero_dose_predictor_missingness_{OUTPUT_LABEL}.csv")
        unknown_codes_file = audit_file.with_name(f"zero_dose_unknown_code_breakdown_{OUTPUT_LABEL}.csv")
        rule_check_file = audit_file.with_name(f"zero_dose_outcome_rule_check_{OUTPUT_LABEL}.csv")
        raw_data = load_raw_data(input_file)
        cohort = isolate_cohort(raw_data)
        validate_schema(cohort, SCHEMA_EXPECTED_TYPES)
        # DHS denominator first (living, 12-23 months), before any predictor is touched.
        cohort = filter_children_12_23(cohort)
        report_unknown_codes(cohort, unknown_codes_file)  # raw codes, before they are blanked
        normalized_cohort = normalize_missing_values(cohort, MISSINGNESS_MAP)
        run_data_integrity_audits(normalized_cohort)
        analytic_age_cohort = build_combined_dose1_outcome(normalized_cohort, rule_check_path=rule_check_file)
        check_for_missingness_bias(analytic_age_cohort, state_col='sstate', output_path=audit_file)
        report_predictor_missingness(analytic_age_cohort, outcome_col='dose1_combined', output_path=predictor_record_file)
        clean_analytic_file = transform_and_engineer(analytic_age_cohort, apply_engineering=True)
        _record_flow(
            "  of which: at least one unknown predictor (kept; left out of the complete-case sensitivity model only)",
            clean_analytic_file[clean_analytic_file['model_sample'] == 0], substep=True
        )
        _record_flow("Cleaned file written (descriptive sample and main regression - nobody removed)", clean_analytic_file)
        # Complete-case sensitivity sample, built one predictor at a time so the
        # STROBE diagram can show how many children each variable would remove.
        remaining = clean_analytic_file
        for pred_col, pred_label in (
            ('maternal_education', "mother's education"), ('distance_barrier', "distance to facility"),
            ('facility_delivery', "place of delivery"), ('received_anc', "antenatal care"),
            ('wealth_index', "wealth index"), ('is_rural', "residence"), ('is_female', "child's sex"),
        ):
            before_n = len(remaining)
            remaining = remaining[remaining[pred_col].notna()]
            _record_flow(
                f"  complete-case, step by step: known {pred_label} (-{before_n - len(remaining)} children)",
                remaining, substep=True
            )
        _record_flow("Complete-case sensitivity sample (every predictor known)", clean_analytic_file[clean_analytic_file['model_sample'] == 1])
        export_cohort_flow(flow_file)
        export_clean_contract(clean_analytic_file, output_file)
        print(f"\n SUCCESS! PIPELINE EXECUTED COMPLETELY for SELECTIONS={SELECTIONS!r} ({OUTPUT_LABEL}).")
    except Exception as error:
        print(f"\n PIPELINE CRASHED: {str(error)}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    run_pipeline(
        input_file=INPUT_DTA,
        output_file=OUTPUT_CSV,
        audit_file=AUDIT_CSV
    )