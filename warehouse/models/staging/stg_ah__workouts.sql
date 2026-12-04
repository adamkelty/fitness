-- One typed row per Apple Health workout. Text-with-units columns from the
-- export ("36569 cm", "31 degF", "6500 %") become plain numbers here, once,
-- so nothing downstream ever parses a string.
select
    workout_id,
    activity_type,
    source_name,
    {{ apple_ts('start_date') }}                                     as start_ts,
    {{ apple_ts('end_date') }}                                       as end_ts,
    {{ local_date(apple_ts('start_date')) }}                         as local_date,
    indoor = '1'                                                     as indoor,
    try_cast(duration_min as double)                                 as duration_min,
    try_cast(DistanceWalkingRunning_sum as double)                   as distance_mi,
    try_cast(HeartRate_average as double)                            as avg_heartrate,
    try_cast(HeartRate_maximum as double)                            as max_heartrate,
    try_cast(RunningPower_average as double)                         as avg_power_w,
    try_cast(RunningGroundContactTime_average as double)             as avg_gct_ms,
    try_cast(RunningVerticalOscillation_average as double)           as avg_vert_osc_cm,
    try_cast(RunningStrideLength_average as double)                  as avg_stride_m,
    try_cast(ActiveEnergyBurned_sum as double)                       as active_kcal,
    try_cast(StepCount_sum as double)                                as steps,
    try_cast(avg_mets as double)                                     as avg_mets,
    try_cast(DistanceCycling_sum as double)                          as distance_cycling_mi,
    try_cast(nullif(regexp_extract(elevation_ascended, '([\d.]+)', 1), '') as double) / 30.48
                                                                     as elevation_gain_ft,
    try_cast(nullif(regexp_extract(weather_temp, '([\d.]+)', 1), '') as double)
                                                                     as weather_temp_f,
    try_cast(nullif(regexp_extract(weather_humidity, '([\d.]+)', 1), '') as double) / 100
                                                                     as weather_humidity_pct
from {{ source('apple_health', 'workouts') }}
