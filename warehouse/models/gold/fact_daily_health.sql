select
    {{ date_key('day') }} as date_key,
    * exclude (day)
from {{ ref('ah_daily') }}
