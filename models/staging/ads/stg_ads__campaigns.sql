{{
    config(
        materialized='view',
        tags=['staging', 'ads']
    )
}}

/*
    Campaign metadata, one row per campaign per distinct `updated_at`.

    The API's `updated_since` filter is inclusive, so the campaign sitting on
    the previous run's high-water mark lands again every run. Those are exact
    repeats of a version already held, not new versions, so they collapse here.
    Genuine changes keep their own row, which is what the snapshot downstream
    turns into a history.
*/

with landing as (

    select * from {{ source('landing', 'ads_campaigns') }}

),

renamed as (

    select
        campaign_id,
        trim(name) as campaign_name,
        lower(trim(channel)) as channel,
        lower(trim(objective)) as objective,
        lower(trim(status)) as status,
        cast(daily_budget_usd as decimal(12, 2)) as daily_budget_usd,
        upper(trim(country)) as country_code,
        cast(started_on as date) as started_on,
        created_at,
        updated_at,

        _dlt_load_id

    from landing

)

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
from renamed
{{ deduplicate_landing(
    'renamed',
    ['campaign_id', 'updated_at'],
    [dlt_load_seq() ~ ' desc']
) }}
