"""Compare the dbt warehouse's gold tables with the pandas pipeline's gold parquet.

A port is only finished when it gives the same answers. This joins each pair
of tables on their natural key and reports, per table:

  - rows only in the old output, rows only in the new one
  - for rows in both, every column whose values differ beyond float noise

Usage:
    uv run python -m pipeline.parity            # every table, summary
    uv run python -m pipeline.parity fact_run   # one table, with example rows

Surrogate keys (gear_key, type_key) are numbered differently by design, so
they are compared through the natural key they stand for, not by value.
"""

import sys

import duckdb
import numpy as np
import pandas as pd

from pipeline.config import DATA_DIR, GOLD_DIR

WAREHOUSE = DATA_DIR / "warehouse.duckdb"

# table -> natural key columns
KEYS = {
    "dim_date": ["date_key"],
    "fact_run": ["workout_id"],
    "fact_run_split": ["workout_id", "mile"],
    "fact_sleep_night": ["date_key"],
    "fact_daily_health": ["date_key"],
    "dim_gear": ["gear_id"],
    "dim_activity_type": ["type_name"],
    "fact_activity": ["activity_id"],
}
SKIP_COLUMNS = {"gear_key", "type_key"}

# Differences that are deliberate improvements, not port errors. Each names
# why; they are still printed, but do not fail the check.
EXPECTED_DIFFS = {
    ("fact_daily_health", "body_mass_lb"): (
        "pandas took the LAST row in file order, which the export writes newest "
        "first, so it was an arbitrary reading of the day. dbt takes the first "
        "(morning) weigh-in on purpose."
    ),
}

REL_TOL = 1e-9
ABS_TOL = 1e-9


def _same(a: pd.Series, b: pd.Series) -> pd.Series:
    """Element-wise equality where NULL == NULL and floats match within tolerance."""
    both_null = a.isna() & b.isna()
    if pd.api.types.is_numeric_dtype(a) and pd.api.types.is_numeric_dtype(b):
        a_f, b_f = a.astype(float), b.astype(float)
        close = np.isclose(a_f, b_f, rtol=REL_TOL, atol=ABS_TOL)
        return pd.Series(close, index=a.index) | both_null
    return (a.astype(str) == b.astype(str)) | both_null


def compare(old: pd.DataFrame, new: pd.DataFrame, keys: list[str]) -> dict:
    """Join two frames on `keys`; report missing rows and mismatched columns."""
    cols = [c for c in old.columns if c in new.columns and c not in keys and c not in SKIP_COLUMNS]
    merged = old.merge(new, on=keys, how="outer", suffixes=("_old", "_new"), indicator=True)
    both = merged[merged["_merge"] == "both"]
    mismatches = {}
    for c in cols:
        ok = _same(both[f"{c}_old"], both[f"{c}_new"])
        if not ok.all():
            mismatches[c] = both.loc[~ok, keys + [f"{c}_old", f"{c}_new"]]
    return {
        "old_rows": len(old),
        "new_rows": len(new),
        "only_old": merged.loc[merged["_merge"] == "left_only", keys],
        "only_new": merged.loc[merged["_merge"] == "right_only", keys],
        "mismatches": mismatches,
        "columns_compared": cols,
        "columns_only_old": sorted(set(old.columns) - set(new.columns) - SKIP_COLUMNS),
    }


def _normalise(df: pd.DataFrame) -> pd.DataFrame:
    df = df.copy()
    for c in df.columns:
        if isinstance(df[c].dtype, pd.DatetimeTZDtype) or pd.api.types.is_datetime64_any_dtype(df[c]):
            df[c] = pd.to_datetime(df[c]).dt.tz_localize(None) if getattr(df[c].dt, "tz", None) else df[c]
            df[c] = df[c].dt.date
    return df


def run(tables: list[str]) -> bool:
    con = duckdb.connect(str(WAREHOUSE), read_only=True)
    all_ok = True
    for name in tables:
        old = _normalise(pd.read_parquet(GOLD_DIR / f"{name}.parquet"))
        new = _normalise(con.sql(f"select * from main.{name}").df())
        if name == "fact_activity":
            # Compare gear and type by what they mean, not by their numbering.
            for label, dim, key, nat in [("gear", "dim_gear", "gear_key", "gear_id"),
                                         ("type", "dim_activity_type", "type_key", "type_name")]:
                old = old.merge(pd.read_parquet(GOLD_DIR / f"{dim}.parquet")[[key, nat]], on=key, how="left")
                new = new.merge(con.sql(f"select {key}, {nat} from main.{dim}").df(), on=key, how="left")
        r = compare(old, new, KEYS[name])
        expected = {c for c in r["mismatches"] if (name, c) in EXPECTED_DIFFS}
        unexpected = set(r["mismatches"]) - expected
        ok = not len(r["only_old"]) and not len(r["only_new"]) and not unexpected
        all_ok &= ok
        status = "MATCH" if ok else "DIFF"
        print(f"{status:5} {name}: old {r['old_rows']} rows, new {r['new_rows']} rows, "
              f"{len(r['columns_compared'])} columns compared")
        if len(r["only_old"]):
            print(f"      {len(r['only_old'])} rows only in old")
        if len(r["only_new"]):
            print(f"      {len(r['only_new'])} rows only in new")
        for c, rows in r["mismatches"].items():
            tag = "expected: " + EXPECTED_DIFFS[(name, c)] if c in expected else "UNEXPECTED"
            print(f"      {c}: {len(rows)} rows differ ({tag})")
        if r["columns_only_old"]:
            print(f"      not in new: {', '.join(r['columns_only_old'])}")
        if len(tables) == 1 and not ok:
            for label in ("only_old", "only_new"):
                if len(r[label]):
                    print(f"\n{label}:\n{r[label].head(10).to_string(index=False)}")
            for c, rows in r["mismatches"].items():
                print(f"\n{c}:\n{rows.head(10).to_string(index=False)}")
    return all_ok


if __name__ == "__main__":
    chosen = sys.argv[1:] or list(KEYS)
    sys.exit(0 if run(chosen) else 1)
