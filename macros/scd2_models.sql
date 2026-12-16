{#-
    The Type 2 history models and their business keys.

    Kept in one place so every SCD2 invariant test covers every history model
    automatically: adding a history model should not mean remembering to add it
    to five separate tests.
-#}
{% macro scd2_models() -%}
    {{ return([
        {'model': 'hist_app__users', 'key': 'user_id'},
        {'model': 'hist_app__subscriptions', 'key': 'subscription_id'},
    ]) }}
{%- endmacro %}
