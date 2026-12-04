-- Every sample of every type in one view (one bronze file per type, read as a
-- glob). `value` stays text because sleep stages are categories, not numbers;
-- `value_num` is the numeric reading where there is one.
select
    type                         as record_type,
    source_name,
    unit,
    {{ apple_ts('start_date') }} as start_ts,
    {{ apple_ts('end_date') }}   as end_ts,
    value,
    try_cast(value as double)    as value_num
from {{ source('apple_health', 'records') }}
