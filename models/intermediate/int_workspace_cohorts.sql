/*
    One row per workspace: when it started, and which ad brought its creator.

    `channel` is the ad channel, or the free channel the creator came by.
    `acquisition_group` is what the budget review did to the campaign, so the
    ads we cut can be compared with the ads we raised.

    `as_of_date` is the last day with any activity, not the clock. The source is
    a fixed history, and measuring it against today would mark periods complete
    that nobody has data for.
*/

with as_of as (

    select max(activity_date) as as_of_date
    from {{ ref('stg_app__workspace_member_activity') }}

)

select
    workspaces.workspace_id,
    workspaces.segment,
    workspaces.created_by_user_id,
    workspaces.created_date,
    cast({{ dbt.date_trunc('month', 'workspaces.created_date') }} as date) as cohort_month,
    cast({{ dbt.last_day('workspaces.created_date', 'month') }} as date) as cohort_last_day,
    creators.acquisition_campaign_id as campaign_id,
    campaigns.campaign_name,
    campaigns.country_code,
    coalesce(campaigns.channel, creators.acquisition_source, 'unknown') as channel,
    case
        when campaigns.action in ('cut', 'stopped') then 'cut or stopped'
        when campaigns.action is not null then campaigns.action
        when creators.acquisition_source in ('organic', 'direct', 'referral') then 'no ad'
        else 'unknown'
    end as acquisition_group,
    as_of.as_of_date

from {{ ref('stg_app__workspaces') }} as workspaces
cross join as_of
left join {{ ref('int_user_cohorts') }} as creators
    on workspaces.created_by_user_id = creators.user_id
left join {{ ref('int_campaign_budget_actions') }} as campaigns
    on creators.acquisition_campaign_id = campaigns.campaign_id
