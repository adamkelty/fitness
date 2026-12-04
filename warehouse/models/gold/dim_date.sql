-- One row per calendar day, spanning every fact table (Strava reaches back
-- before Apple Health does).
with bounds as (

    select min(d) as first_day, max(d) as last_day
    from (
        select local_date as d from {{ ref('ah_runs') }}
        union all select night_of from {{ ref('ah_sleep_nights') }}
        union all select day from {{ ref('ah_daily') }}
        union all select cast(start_ts at time zone 'UTC' as date) from {{ ref('strava_activities') }}
    )

),

days as (

    select cast(unnest(generate_series(first_day, last_day, interval 1 day)) as date) as date
    from bounds

)

select
    {{ date_key('date') }}         as date_key,
    date,
    year(date)                     as year,
    month(date)                    as month,
    monthname(date)                as month_name,
    day(date)                      as day,
    dayname(date)                  as day_of_week,
    weekofyear(date)               as week_of_year,
    quarter(date)                  as quarter,
    isodow(date) >= 6              as is_weekend
from days
