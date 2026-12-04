# fitness

A personal fitness and health warehouse: Apple Health and Strava in, a tested
star schema out, for training analysis now and voice questions later.

## Layout

```
 pipeline/bronze/     Python extractors: export.zip and the Strava API -> raw parquet
 data/bronze/         raw files, never edited (gitignored)
 warehouse/           dbt project: staging -> silver -> gold, in data/warehouse.duckdb
 pipeline/parity.py   compares dbt gold with the old pandas gold, row for row
 analysis/            marathon report, charts, dashboard
```

```
 bronze (raw parquet)  ->  staging (typed views)  ->  silver (clean, one grain)  ->  gold (star schema)
```

- **staging** reads bronze files directly and only types and renames: text
  timestamps with offsets become real instants, "36569 cm" becomes feet.
- **silver** applies the rules: dedupe runs recorded by two apps, stitch a
  paused run back together, pick one sleep source per night, roll samples up
  to a day. `ah_run_splits` is the one Python model (see its docstring).
- **gold** is the star schema: `dim_date`, `dim_gear`, `dim_activity_type`,
  `fact_run`, `fact_run_split`, `fact_sleep_night`, `fact_daily_health`,
  `fact_activity`.

## Run it

```bash
uv sync
uv run python -m pipeline.run_apple_health   # after dropping a fresh export.zip in data/apple_health/
uv run python -m pipeline.run                # Strava pull (needs STRAVA_* in .env)

uv run python -m pipeline.warehouse          # dbt build: every model and every test
uv run python -m pipeline.warehouse run -s ah_daily+   # any dbt command passes through
uv run python -m pipeline.parity             # dbt gold vs. pandas gold
uv run pytest -q
```

Query the warehouse directly with `duckdb data/warehouse.duckdb`.

## Tests

- **dbt data tests** (`_silver.yml`, `_gold.yml`): every grain key is unique,
  every fact's `date_key` exists in `dim_date`. They run on every build.
- **dbt unit test** on `ah_runs`: synthetic rows proving a paused run is
  stitched, a Strava copy is dropped and a doubles day stays two runs.
- **pytest**: the parity comparer itself.

Tests use synthetic data only. This repo is public; real data stays in `data/`.
