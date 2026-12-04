select
    {{ date_key('night_of') }} as date_key,
    source_name,
    asleep_min,
    core_min,
    deep_min,
    rem_min,
    awake_min,
    in_bed_min
from {{ ref('ah_sleep_nights') }}
