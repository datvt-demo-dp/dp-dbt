{#-
    Drops a pull request's throwaway schema.

    Called by the PR-close workflow. Without it every pull request leaves a
    schema behind in the Snowflake account for ever, and a trial account runs
    out of patience long before it runs out of storage.

    Guarded to the `DBT_PR_` prefix: a run-operation takes its argument from the
    workflow, and a mistake there must not be able to drop `MARTS`.
-#}
{% macro drop_pr_schema(schema_name) %}
    {%- if not schema_name.upper().startswith('DBT_PR_') -%}
        {{ exceptions.raise_compiler_error(
            "drop_pr_schema only drops schemas named DBT_PR_*; refusing to drop "
            ~ schema_name
        ) }}
    {%- endif -%}

    {%- set relation = api.Relation.create(
        database=target.database, schema=schema_name
    ) -%}

    {% if execute %}
        {{ log("Dropping " ~ relation, info=True) }}
        {% do run_query(
            "drop schema if exists " ~ target.database ~ "." ~ schema_name ~ " cascade"
        ) %}
        {{ log("Dropped " ~ relation, info=True) }}
    {% endif %}
{% endmacro %}
