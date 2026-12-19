{#-
    Dates in UTC, whatever the session's time zone.

    Landed timestamps are TIMESTAMP_LTZ, so `cast(x as date)`, `date_trunc` and
    `current_date()` all follow the Snowflake session, which defaults to Los
    Angeles: anything after 16:00 or 17:00 there belongs to the next UTC day.
-#}
{% macro utc_timestamp(column_name) -%}
    cast(convert_timezone('UTC', {{ column_name }}) as timestamp_ntz)
{%- endmacro %}

{% macro utc_date(column_name) -%}
    cast(convert_timezone('UTC', {{ column_name }}) as date)
{%- endmacro %}

{#-
    Today, or DBT_AS_OF_DATE when it is set. A fixed dataset needs a fixed
    today, or its newest cohorts change in every chart as real days pass.
-#}
{% macro utc_today() -%}
    {%- set as_of = env_var('DBT_AS_OF_DATE', '') -%}
    {%- if as_of -%}
        cast('{{ as_of }}' as date)
    {%- else -%}
        {{ utc_date('current_timestamp()') }}
    {%- endif -%}
{%- endmacro %}

{#-
    When a snapshot closes a deleted row. dbt's default is the UTC clock time
    with no zone, which the snapshot's TIMESTAMP_LTZ columns would read as
    session time, hours in the future. This is the same instant, with its zone.
-#}
{% macro snowflake__snapshot_get_time() -%}
    to_timestamp_ltz(current_timestamp())
{%- endmacro %}
