{#-
    An inline series of integers, 0..n inclusive.

    Hand-rolled rather than `dbt_utils.generate_series`, which emits its own
    `with` clause: nesting that inside another CTE is valid in principle but
    brittle in practice. A literal UNION ALL of a couple of dozen rows cannot
    surprise anyone.
-#}
{% macro integer_series(upper_bound, column_name='n') -%}
    {%- for i in range(0, upper_bound + 1) %}
    select {{ i }} as {{ column_name }}{% if not loop.last %}
    union all{% endif %}
    {%- endfor %}
{%- endmacro %}
