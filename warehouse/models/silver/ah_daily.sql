-- One row per local day of recovery and activity metrics.
--
-- Each metric declares how a day's samples roll up:
--   sum_max_source  phone and watch both count steps/energy; adding them
--                   double-counts, so sum per source and keep the larger
--   mean            average of the day's readings (resting HR, HRV, ...)
--   last            the latest reading (VO2max)
--   first           the earliest reading: for weight, the morning weigh-in,
--                   before food and training move it by 2-4 lb

{% set metrics = [
    ('steps',                'StepCount',                     'sum_max_source'),
    ('active_kcal',          'ActiveEnergyBurned',            'sum_max_source'),
    ('exercise_min',         'AppleExerciseTime',             'sum_max_source'),
    ('resting_hr',           'RestingHeartRate',              'mean'),
    ('hrv_ms',               'HeartRateVariabilitySDNN',      'mean'),
    ('respiratory_rate',     'RespiratoryRate',               'mean'),
    ('spo2',                 'OxygenSaturation',              'mean'),
    ('vo2max',               'VO2Max',                        'last'),
    ('body_mass_lb',         'BodyMass',                      'first'),
    ('wrist_temp_f',         'AppleSleepingWristTemperature', 'mean'),
    ('hr_recovery_1min',     'HeartRateRecoveryOneMinute',    'mean'),
    ('time_in_daylight_min', 'TimeInDaylight',                'sum_max_source'),
] %}

with samples as (

    select
        record_type,
        source_name,
        start_ts,
        value_num,
        {{ local_date('start_ts') }} as day
    from {{ ref('stg_ah__records') }}
    where record_type in (
        {%- for _, rtype, _ in metrics %}'{{ rtype }}'{{ ', ' if not loop.last }}{% endfor -%}
    )

),

per_source as (

    select record_type, day, source_name, sum(value_num) as total
    from samples
    group by all

),

daily_long as (

    {% for name, rtype, how in metrics %}
    select day, '{{ name }}' as metric,
    {%- if how == 'sum_max_source' %}
        max(total) as value
    from per_source
    {%- elif how == 'mean' %}
        avg(value_num) as value
    from samples
    {%- elif how == 'first' %}
        arg_min(value_num, start_ts) as value
    from samples
    {%- else %}
        arg_max(value_num, start_ts) as value
    from samples
    {%- endif %}
    where record_type = '{{ rtype }}'
    group by day
    {{ 'union all' if not loop.last }}
    {% endfor %}

)

select
    day,
    {% for name, _, _ in metrics %}
    max(value) filter (where metric = '{{ name }}') as {{ name }}{{ ',' if not loop.last }}
    {% endfor %}
from daily_long
group by day
