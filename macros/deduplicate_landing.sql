{#-
    The landing zone is append-only and at-least-once: a source row can appear
    more than once, because an API filter is inclusive at its boundary or
    because a load was retried. Staging therefore keeps one row per key per
    version, choosing the most recently landed copy.

    `order_by` decides which copy wins; it should end with something that
    breaks ties deterministically, or two identical runs will disagree.
-#}
{% macro deduplicate_landing(relation_alias, partition_by, order_by) -%}
    qualify row_number() over (
        partition by {{ partition_by | join(', ') }}
        order by {{ order_by | join(', ') }}
    ) = 1
{%- endmacro %}


{#-
    dlt's `_dlt_load_id` is the load's start time as an epoch float, held as a
    string. Cast it before comparing or ordering: lexicographic order on a
    string of digits is wrong as soon as the integer part changes width.
-#}
{% macro dlt_load_seq(column_name='_dlt_load_id') -%}
    cast({{ column_name }} as double)
{%- endmacro %}


{#- The same value as a timestamp: when the platform observed the row. -#}
{% macro dlt_loaded_at(column_name='_dlt_load_id') -%}
    {#- number(38,6), not double: Snowflake's to_timestamp_ntz rejects a FLOAT. -#}
    to_timestamp_ntz(cast({{ column_name }} as number(38, 6)))
{%- endmacro %}
