# fitness — working notes for Claude Code

Personal fitness and health warehouse for one athlete (running on Apple Watch,
cycling on a Garmin Edge 1000 with a Quarq power meter). The owner builds
reporting and gold layers in Microsoft Fabric and is growing into data
engineering: **explain the reasoning and the trade-off**, prefer the approach
they can read and own. Sister project: `adamkelty/tamias` (finance), whose
patterns this follows.

## Rules

- **The repo is public.** No health data, exports, or derived numbers in git,
  tests, docs or commit messages. Tests use synthetic rows.
- Bronze is raw and never edited. Every transformation is a dbt model.
- A change to silver or gold logic is checked with `python -m pipeline.parity`
  before it ships; a deliberate change goes in `parity.EXPECTED_DIFFS` with
  its reason.
- Apple Health is the source of truth for runs. Strava is the source for
  cycling power: Garmin rides reach Apple Health through Garmin Connect with
  no power at all.

## Run it

```bash
uv run python -m pipeline.warehouse    # dbt build (models + tests)
uv run python -m pipeline.parity
uv run pytest -q
```

## Known gaps

- `fact_activity.date_key` is the UTC date (kept for parity); evening rides
  land on the next day. Use Strava's `start_date_local`.
- Strava streams do not yet request `watts` or `cadence`.
- `analysis/` still reads `data/gold/*.parquet` from the old pandas pipeline.
