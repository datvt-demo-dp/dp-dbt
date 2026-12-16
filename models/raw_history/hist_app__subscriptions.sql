{{
    config(
        materialized='incremental',
        incremental_strategy='delete+insert',
        unique_key='subscription_id',
        tags=['raw_history', 'scd2'],
        cluster_by=['subscription_id']
    )
}}

/*
    Type 2 history of every subscription, derived from the CDC log.

    Plan, price and status are all tracked: revenue reporting has to be able to
    answer what a subscription cost on a given day, not only what it costs now.
*/

{{
    scd2_from_cdc(
        source_relation=ref('stg_app__subscriptions'),
        primary_key='subscription_id',
        tracked_columns=['plan', 'mrr_usd', 'status', 'cancelled_at'],
        changed_at_column='updated_at',
        carried_columns=['user_id', 'started_at', 'created_at', 'updated_at']
    )
}}
