{{
    config(
        materialized='incremental',
        incremental_strategy='delete+insert',
        unique_key='user_id',
        tags=['raw_history', 'scd2'],
        cluster_by=['user_id']
    )
}}

/*
    Type 2 history of every user, derived from the CDC log.

    One row per user per version, with `[valid_from, valid_to)` and
    `is_current`. A deleted user keeps a final version with `is_deleted = true`,
    so a point-in-time join still knows what the user looked like and when they
    stopped existing.

    `plan`, `status` and `country_code` are the tracked attributes: a change to
    one of them is what a cohort or retention question is actually about. A
    change to `email` or `full_name` alone does not create a version, because it
    would multiply the history without telling anyone anything.
*/

{{
    scd2_from_cdc(
        source_relation=ref('stg_app__users'),
        primary_key='user_id',
        tracked_columns=['plan', 'status', 'country_code', 'acquisition_campaign_id'],
        changed_at_column='updated_at',
        carried_columns=['email', 'full_name', 'signup_channel', 'created_at', 'updated_at']
    )
}}
