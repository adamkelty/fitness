{#
  A composite key is unique: no two rows share the same values across
  `columns`. (dbt_utils ships this as unique_combination_of_columns; it is
  four lines, so it lives here rather than adding a package.)
#}
{% test unique_combination(model, columns) %}
select {{ columns | join(', ') }}, count(*) as n
from {{ model }}
group by all
having count(*) > 1
{% endtest %}
