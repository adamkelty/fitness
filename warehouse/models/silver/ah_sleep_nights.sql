-- One row per night.
--
-- A night belongs to the date it STARTED: shifting the end time back 12 hours
-- puts a 23:00-07:00 sleep on the evening's date. Several apps can log the
-- same night; keep the one with sleep stages (the watch) over in-bed-only
-- apps, then the one with more sleep.

with samples as (

    select
        source_name,
        replace(value, 'HKCategoryValueSleepAnalysis', '')         as stage,
        date_diff('second', start_ts, end_ts) / 60.0               as minutes,
        cast(timezone('{{ var("local_tz") }}', end_ts) - interval 12 hour as date) as night_of
    from {{ ref('stg_ah__records') }}
    where record_type = 'SleepAnalysis'

),

per_source as (

    select
        night_of,
        source_name,
        sum(minutes) filter (where stage = 'AsleepCore')        as core_min,
        sum(minutes) filter (where stage = 'AsleepDeep')        as deep_min,
        sum(minutes) filter (where stage = 'AsleepREM')         as rem_min,
        sum(minutes) filter (where stage = 'AsleepUnspecified') as unspecified_min,
        sum(minutes) filter (where stage = 'Awake')             as awake_min,
        sum(minutes) filter (where stage = 'InBed')             as in_bed_min
    from samples
    group by night_of, source_name

),

ranked as (

    select
        *,
        coalesce(core_min, 0) + coalesce(deep_min, 0)
          + coalesce(rem_min, 0) + coalesce(unspecified_min, 0) as asleep_min,
        coalesce(deep_min, 0) > 0                               as has_stages
    from per_source

)

select
    night_of,
    source_name,
    asleep_min,
    core_min,
    deep_min,
    rem_min,
    awake_min,
    in_bed_min
from ranked
qualify row_number() over (
    partition by night_of
    order by has_stages desc, asleep_min desc, source_name
) = 1
