{#-
    An inline series of integers, 0..n inclusive.

    Hand-rolled rather than `dbt_utils.generate_series`, which emits its own
    `with` clause: nesting that inside another CTE is valid in principle but
    brittle in practice, and none of this SQL can be executed until Snowflake
    credentials exist. A literal UNION ALL of a dozen rows is something that
    cannot surprise anyone.
-#}
{% macro integer_series(upper_bound, column_name='n') -%}
    {%- for i in range(0, upper_bound + 1) %}
    select {{ i }} as {{ column_name }}{% if not loop.last %}
    union all{% endif %}
    {%- endfor %}
{%- endmacro %}


{#-
    A contiguous run of dates, built from Snowflake's row generator.

    `max_days` has to be a literal, which is why it is a macro argument rather
    than something derived from the data; the run is then trimmed to the range
    the data actually covers.
-#}
{% macro date_series(start_expression, end_expression, max_days=4000, column_name='date_day') -%}
    select
        cast(dateadd('day', seq4(), {{ start_expression }}) as date) as {{ column_name }}
    from table(generator(rowcount => {{ max_days }}))
{%- endmacro %}
