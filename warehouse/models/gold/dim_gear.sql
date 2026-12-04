select
    row_number() over (order by gear_id) as gear_key,
    gear_id,
    name,
    brand_name,
    model_name,
    gear_type
from {{ ref('strava_gear') }}
