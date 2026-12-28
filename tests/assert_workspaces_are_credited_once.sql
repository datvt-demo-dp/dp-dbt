/*
    Following people from an ad to a workspace loses nobody and counts nobody
    twice: spend, signups, workspaces and revenue add up to the models they came
    from. And no workspace was created before its creator signed up.
*/

with mart as (

    select
        sum(spend_usd) as spend_usd,
        sum(case when campaign_id is not null then signups else 0 end) as ad_signups,
        sum(signups) as signups,
        sum(workspaces_created) as workspaces,
        sum(current_mrr_usd) as mrr_usd
    from {{ ref('mart_acquisition_funnel') }}

),

daily as (

    select
        sum(spend_usd) as spend_usd,
        sum(signups) as ad_signups
    from {{ ref('fct_campaign_performance_daily') }}

),

users as (

    select count(*) as signups from {{ ref('int_user_cohorts') }}

),

latest_change as (

    select
        workspace_id,
        mrr_usd
    from {{ ref('stg_app__workspace_subscription_changes') }}
    qualify row_number() over (partition by workspace_id order by effective_date desc) = 1

),

source_workspaces as (

    select
        count(*) as workspaces,
        coalesce(sum(latest_change.mrr_usd), 0) as mrr_usd
    from {{ ref('stg_app__workspaces') }} as workspaces
    left join latest_change
        on workspaces.workspace_id = latest_change.workspace_id
    where workspaces.created_by_user_id is not null

),

too_early as (

    select count(*) as workspaces
    from {{ ref('stg_app__workspaces') }} as workspaces
    inner join {{ ref('int_user_cohorts') }} as cohorts
        on workspaces.created_by_user_id = cohorts.user_id
    where workspaces.created_at < cohorts.signed_up_at

)

select
    mart.*,
    daily.spend_usd as expected_spend_usd,
    daily.ad_signups as expected_ad_signups,
    users.signups as expected_signups,
    source_workspaces.workspaces as expected_workspaces,
    source_workspaces.mrr_usd as expected_mrr_usd,
    too_early.workspaces as workspaces_older_than_their_creator
from mart
cross join daily
cross join users
cross join source_workspaces
cross join too_early
where abs(mart.spend_usd - daily.spend_usd) > 0.01
    or mart.ad_signups <> daily.ad_signups
    or mart.signups <> users.signups
    or mart.workspaces <> source_workspaces.workspaces
    or abs(mart.mrr_usd - source_workspaces.mrr_usd) > 0.01
    or too_early.workspaces > 0
