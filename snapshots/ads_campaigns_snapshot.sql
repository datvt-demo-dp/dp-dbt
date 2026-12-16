{% snapshot ads_campaigns_snapshot %}

/*
    Type 2 history of advertising campaigns, built with a dbt snapshot.

    Kept deliberately alongside the CDC-derived history in `raw_history/`, to
    contrast the two approaches on the sources each actually suits.

    A snapshot is the right tool here: the advertising API has no change log, so
    there is no history to replay -- polling is the only way to know a campaign
    changed, and `updated_at` is the only signal. It is also the honest tool,
    because its limits match the source's. A campaign changed twice between two
    runs is genuinely indistinguishable from one changed once, and no model
    could recover the difference.

    It would be the wrong tool for the application database, where the change
    log exists and keeps every intermediate version. See
    `macros/scd2_from_cdc.sql` for why.

    The cost is that this table cannot be rebuilt: drop it and the history is
    gone, because it lives nowhere else. It is therefore excluded from
    `dbt build --full-refresh` and runs as its own Airflow task before the
    model build, so a long build can never delay the poll.
*/

{{
    config(
        target_schema='snapshots',
        unique_key='campaign_id',
        strategy='timestamp',
        updated_at='updated_at',
        invalidate_hard_deletes=True,
        tags=['snapshot', 'ads']
    )
}}

select
    campaign_id,
    campaign_name,
    channel,
    objective,
    status,
    daily_budget_usd,
    country_code,
    started_on,
    created_at,
    updated_at
from {{ ref('stg_ads__campaigns') }}

{% endsnapshot %}
