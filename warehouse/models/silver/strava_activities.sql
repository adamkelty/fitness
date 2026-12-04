select *
from {{ ref('stg_strava__activities') }}
qualify row_number() over (partition by activity_id order by start_ts) = 1
