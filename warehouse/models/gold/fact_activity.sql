-- Strava activities (rides with power live here).
-- NOTE: date_key is the UTC date, carried over unchanged from the pandas
-- pipeline so the two can be compared row for row. An evening ride lands on
-- the next day; switching to Strava's start_date_local is a follow-up.
select
    a.activity_id,
    {{ date_key("cast(a.start_ts at time zone 'UTC' as date)") }} as date_key,
    g.gear_key,
    t.type_key,
    a.distance_km,
    a.moving_time_min,
    a.elapsed_time_min,
    a.elevation_gain_m,
    a.avg_speed_kmh,
    a.max_speed_kmh,
    a.avg_heartrate,
    a.max_heartrate,
    a.avg_watts,
    a.weighted_avg_watts,
    a.suffer_score,
    a.kudos_count,
    a.achievement_count,
    a.commute,
    a.trainer
from {{ ref('strava_activities') }} as a
left join {{ ref('dim_gear') }} as g using (gear_id)
left join {{ ref('dim_activity_type') }} as t on t.type_name = a.type
