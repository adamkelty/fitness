-- One row per physical run, all sources and years.
--
-- Two problems are solved here, in this order:
--
-- 1. DEDUPE. The same run is often recorded twice (watch + Strava, watch +
--    Nike Run Club). When recordings overlap in time, keep the source we trust
--    most: Watch, then Nike Run Club, then Strava, then anything else.
--    A recording is dropped if any better-ranked recording overlaps it.
--
-- 2. STITCH. A pause or GPS drop can split one run into several watch
--    workouts. Consecutive segments from the same source, on the same day,
--    less than 35 minutes apart, are merged back into one run. A doubles day
--    (AM and PM runs) is hours apart, so it stays two runs.
--    This is the classic "gaps and islands" pattern: flag where a new run
--    starts, then a running sum of the flags numbers the runs.

{% set stitch_gap_min = 35 %}

with runs as (

    select
        *,
        case
            when lower(source_name) like '%watch%'         then 0
            when lower(source_name) like '%nike run club%' then 1
            when lower(source_name) like '%strava%'        then 2
            else 3
        end as source_rank
    from {{ ref('stg_ah__workouts') }}
    where activity_type = 'Running'

),

deduped as (

    select a.*
    from runs as a
    where not exists (
        select 1
        from runs as b
        where (b.source_rank, b.start_ts, b.workout_id)
              < (a.source_rank, a.start_ts, a.workout_id)
          and b.start_ts < a.end_ts
          and b.end_ts > a.start_ts
    )

),

flagged as (

    select
        *,
        case
            when lag(source_name) over w = source_name
             and lag(local_date) over w = local_date
             and date_diff('second', lag(end_ts) over w, start_ts) / 60.0 <= {{ stitch_gap_min }}
            then 0
            else 1
        end as starts_new_run
    from deduped
    window w as (order by start_ts, workout_id)

),

grouped as (

    select
        *,
        sum(starts_new_run) over (order by start_ts, workout_id) as run_number
    from flagged

)

select
    first(workout_id order by start_ts)                       as workout_id,
    list(workout_id order by start_ts)                        as segment_ids,
    list({'start_ts': start_ts, 'end_ts': end_ts} order by start_ts) as segments,
    count(*)                                                  as n_segments,
    first(source_name order by start_ts)                      as source_name,
    min(start_ts)                                             as start_ts,
    max(end_ts)                                               as end_ts,
    first(local_date order by start_ts)                       as local_date,
    first(indoor order by start_ts)                           as indoor,
    sum(duration_min)                                         as duration_min,
    sum(distance_mi)                                          as distance_mi,
    sum(duration_min) / sum(distance_mi)                      as pace_min_per_mi,
    -- Averages across segments are weighted by each segment's duration.
    {% for col in ['avg_heartrate', 'avg_power_w', 'avg_gct_ms', 'avg_vert_osc_cm', 'avg_stride_m', 'avg_mets'] %}
    sum({{ col }} * duration_min) filter (where {{ col }} is not null and duration_min > 0)
      / sum(duration_min) filter (where {{ col }} is not null and duration_min > 0)
                                                              as {{ col }},
    {% endfor %}
    max(max_heartrate)                                        as max_heartrate,
    sum(active_kcal)                                          as active_kcal,
    sum(steps)                                                as steps,
    sum(elevation_gain_ft)                                    as elevation_gain_ft,
    first(weather_temp_f order by start_ts)                   as weather_temp_f,
    first(weather_humidity_pct order by start_ts)             as weather_humidity_pct
from grouped
group by run_number
