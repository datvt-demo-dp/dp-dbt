/*
    One row per advertising campaign as it is now.

    Built from the snapshot's current version rather than from staging, so the
    dimension and the point-in-time history can never disagree about what a
    campaign's current state is.
*/

with current_campaigns as (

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
        valid_from as current_since,
        is_deleted
    from {{ ref('ads_campaigns_snapshot') }}
    where valid_to is null

)

select
    current_campaigns.campaign_id,
    current_campaigns.campaign_name,
    current_campaigns.channel,
    current_campaigns.objective,
    current_campaigns.status,
    current_campaigns.daily_budget_usd,
    current_campaigns.country_code,
    current_campaigns.started_on,
    current_campaigns.created_at,
    current_campaigns.current_since,
    coalesce(current_campaigns.is_deleted, false) as is_deleted

from current_campaigns
