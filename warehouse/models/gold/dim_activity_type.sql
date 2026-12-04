select
    row_number() over (order by type) as type_key,
    type                              as type_name
from (select distinct type from {{ ref('strava_activities') }} where type is not null)
