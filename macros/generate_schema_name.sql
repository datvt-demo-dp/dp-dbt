{#-
    Schema naming.

    dbt's default prefixes the custom schema with the profile's schema, which
    would give `marts_staging`. Here the custom schema *is* the schema, so the
    warehouse layout matches the pipeline's own vocabulary: LANDING,
    RAW_HISTORY, SNAPSHOTS, STAGING, INTERMEDIATE, MARTS.

    On `local` each one is prefixed with the developer's own name, so
    DAT_DEV_MARTS sits beside MARTS and cannot be confused with it.

    The `ci` target is the other exception. A pull-request build must not write into
    the shared nonprod schemas, so there every model goes into one throwaway
    schema named after the pull request, which is dropped when it closes.
-#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- set default_schema = target.schema -%}

    {%- if target.name == 'ci' -%}
        {{ default_schema | trim }}

    {%- elif target.name == 'local' -%}
        {{ env_var('DBT_DEV_PREFIX') }}_{{ custom_schema_name or default_schema | trim }}

    {%- elif custom_schema_name is none -%}
        {{ default_schema | trim }}

    {%- else -%}
        {{ custom_schema_name | trim }}

    {%- endif -%}
{%- endmacro %}
