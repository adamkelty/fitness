-- Strava's per-mile splits, minus the short partial mile each run ends on
-- (under a third of a mile, its pace is an artifact of leftover distance).
select
    *,
    moving_time_min / distance_mi as pace_min_per_mi
from {{ ref('stg_strava__splits') }}
where distance_mi >= 0.33
