select
    activity_id,
    split                              as mile,
    distance_m / 1609.344              as distance_mi,
    moving_time_s / 60                 as moving_time_min,
    average_heartrate                  as avg_heartrate,
    elevation_difference_m * 3.28084   as elev_change_ft
from {{ source('strava', 'splits') }}
