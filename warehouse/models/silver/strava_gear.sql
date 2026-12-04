select
    *,
    -- Strava prefixes gear ids: 'b' for bikes, 'g' for shoes.
    case left(gear_id, 1) when 'b' then 'Bike' when 'g' then 'Shoe' else 'Other' end as gear_type
from {{ ref('stg_strava__gear') }}
qualify row_number() over (partition by gear_id order by gear_id) = 1
