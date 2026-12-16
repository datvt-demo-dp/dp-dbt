{{
    config(
        materialized='view',
        tags=['staging', 'ads']
    )
}}

/*
    Daily campaign performance, one row per campaign per day.

    The platform restates recent days as attribution settles, and the landing
    zone keeps every version. The highest `revision` is the platform's current
    truth for that day, so that is the one that survives here; the earlier
    revisions stay in the landing zone if anyone ever needs to explain why a
    number moved.
*/

with landing as (

    select * from {{ source('landing', 'ads_campaign_daily_stats') }}

),

renamed as (

    select
        campaign_id,
        cast(stat_date as date) as stat_date,
        cast(impressions as integer) as impressions,
        cast(clicks as integer) as clicks,
        cast(spend_usd as decimal(14, 2)) as spend_usd,
        cast(conversions as integer) as conversions,
        cast(revision as integer) as revision,
        updated_at,

        _dlt_load_id

    from landing

)

select
    campaign_id,
    stat_date,
    impressions,
    clicks,
    spend_usd,
    conversions,
    revision,
    updated_at
from renamed
{{ deduplicate_landing(
    'renamed',
    ['campaign_id', 'stat_date'],
    ['revision desc', dlt_load_seq() ~ ' desc']
) }}
