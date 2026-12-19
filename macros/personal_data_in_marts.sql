{#-
    Lists the columns of the built marts that share a name with a column tagged
    `meta: {pii: true}`. Reads the project graph, so it needs no list to maintain.
-#}
{% macro personal_data_in_marts() -%}
    {% set pii_columns = [] %}
    {% set marts = [] %}
    {% if execute %}
        {% for node in graph.nodes.values() if node.resource_type == 'model' %}
            {% for column in node.columns.values() if column.config.meta.get('pii') %}
                {% do pii_columns.append(column.name | upper) %}
            {% endfor %}
            {% if node.fqn[1] == 'marts' %}
                {% do marts.append((node.schema ~ '.' ~ node.alias) | upper) %}
            {% endif %}
        {% endfor %}
        {% if not pii_columns %}
            {{ exceptions.raise_compiler_error("No column is tagged `pii`, so this checks nothing.") }}
        {% endif %}
    {% endif %}
    select
        table_schema,
        table_name,
        column_name
    from {{ target.database if execute else 'db' }}.information_schema.columns
    where column_name in ('{{ pii_columns | unique | join("', '") }}')
        and table_schema || '.' || table_name in ('{{ marts | join("', '") }}')
{%- endmacro %}
