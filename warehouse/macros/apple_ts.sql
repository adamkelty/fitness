{#
  Apple Health writes timestamps as text with an offset: '2026-09-05 07:00:12 -0400'.
  Parsing with %z keeps the exact instant (TIMESTAMPTZ), whatever zone the
  phone was in when it was recorded.
#}
{% macro apple_ts(col) -%}
    strptime({{ col }}, '%Y-%m-%d %H:%M:%S %z')
{%- endmacro %}

{# The calendar day an instant falls on, in var('local_tz'). #}
{% macro local_date(ts) -%}
    cast(timezone('{{ var("local_tz") }}', {{ ts }}) as date)
{%- endmacro %}

{# yyyymmdd integer key that every fact uses to join dim_date. #}
{% macro date_key(d) -%}
    cast(strftime({{ d }}, '%Y%m%d') as integer)
{%- endmacro %}
