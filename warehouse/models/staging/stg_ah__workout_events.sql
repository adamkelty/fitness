select
    workout_id,
    event_type,
    {{ apple_ts('date') }} as event_ts
from {{ source('apple_health', 'workout_events') }}
