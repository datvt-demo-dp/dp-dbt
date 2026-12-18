{#-
    Creates a pull request's throwaway schema, if it is not there yet.

    `dbt build` creates the schemas it writes into, but `dbt test` does not, and
    a unit test materialises its inputs as temporary views in the target schema.
    Slim CI runs the unit tests first, before anything is built, so on a new
    pull request -- or one that changes no model -- the schema does not exist
    yet and every unit test errors with "Schema ... does not exist".

    Guarded to the `DBT_PR_` prefix, as `drop_pr_schema` is, so a mistake in the
    workflow cannot make this touch a shared schema.
-#}
{% macro create_pr_schema(schema_name=none) %}
    {%- set schema_name = schema_name or target.schema -%}
    {%- if not schema_name.upper().startswith('DBT_PR_') -%}
        {{ exceptions.raise_compiler_error(
            "create_pr_schema only creates schemas named DBT_PR_*; refusing to create "
            ~ schema_name
        ) }}
    {%- endif -%}

    {% if execute %}
        {% do run_query(
            "create schema if not exists " ~ target.database ~ "." ~ schema_name
        ) %}
        {{ log("Schema " ~ target.database ~ "." ~ schema_name ~ " is ready", info=True) }}
    {% endif %}
{% endmacro %}
