select
    id               as gear_id,
    name,
    brand_name,
    model_name,
    distance / 1000  as lifetime_distance_km
from {{ source('strava', 'gear') }}
