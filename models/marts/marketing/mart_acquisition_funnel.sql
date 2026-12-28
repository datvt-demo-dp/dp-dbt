/*
    Which ads bring customers who stay and grow?

    The whole path from an ad to a lasting customer: spend, signups, workspaces
    created, workspaces that reached the magic moment, customers, customers who
    stayed, and what they pay now. Everything is credited to the source that
    brought the workspace's creator, on the day the creator signed up.

    The two milestones are judged at the same age for every workspace, so each
    has its own count of workspaces old enough. Sum first, then divide.
*/

with users as (

    select
        user_id,
        signup_date,
        acquisition_campaign_id as campaign_id,
        acquisition_source
    from {{ ref('int_user_cohorts') }}

),

activity as (

    select
        workspace_id,
        {{ messages_first_30_days('monthly') }} as messages_first_30_days,
        {{ active_in_month_3('monthly') }} = 1 as is_active_in_month_3
    from {{ ref('int_workspace_activity_monthly') }} as monthly
    group by workspace_id

),

workspaces as (

    select
        cohorts.created_by_user_id as user_id,
        customers.workspace_id is not null as is_customer,
        coalesce(customers.current_mrr_usd, 0) as mrr_usd,
        {{ period_is_complete('cohorts.created_date', '0', 'cohorts.as_of_date') }}
            as is_30_days_old,
        {{ period_is_complete('cohorts.created_date', '3', 'cohorts.as_of_date') }}
            as is_120_days_old,
        coalesce(activity.messages_first_30_days, 0) >= {{ var('magic_moment_messages') }}
            as has_magic_moment,
        coalesce(activity.is_active_in_month_3, false) as is_active_in_month_3
    from {{ ref('int_workspace_cohorts') }} as cohorts
    left join {{ ref('int_workspace_customers') }} as customers
        on cohorts.workspace_id = customers.workspace_id
    left join activity
        on cohorts.workspace_id = activity.workspace_id
    where cohorts.created_by_user_id is not null

),

outcomes as (

    select
        users.signup_date,
        users.campaign_id,
        users.acquisition_source,
        count(*) as signups,
        count(workspaces.user_id) as workspaces_created,
        count_if(workspaces.is_30_days_old) as workspaces_30_days_old,
        count_if(workspaces.is_30_days_old and workspaces.has_magic_moment)
            as workspaces_with_magic_moment,
        count_if(workspaces.is_120_days_old) as workspaces_120_days_old,
        count_if(workspaces.is_120_days_old and workspaces.is_active_in_month_3)
            as workspaces_active_in_month_3,
        count_if(workspaces.is_customer) as customers,
        count_if(workspaces.mrr_usd > 0) as still_paying,
        coalesce(sum(workspaces.mrr_usd), 0) as current_mrr_usd
    from users
    left join workspaces
        on users.user_id = workspaces.user_id
    group by users.signup_date, users.campaign_id, users.acquisition_source

),

joined as (

    -- A day with spend and no signups still cost money.
    select
        coalesce(outcomes.signup_date, spend.stat_date) as signup_date,
        coalesce(outcomes.campaign_id, spend.campaign_id) as campaign_id,
        spend.campaign_name,
        coalesce(spend.channel, outcomes.acquisition_source) as channel,
        spend.country_code,
        coalesce(spend.spend_usd, 0) as spend_usd,
        outcomes.* exclude (signup_date, campaign_id, acquisition_source)
    from outcomes
    full outer join {{ ref('fct_campaign_performance_daily') }} as spend
        on outcomes.campaign_id = spend.campaign_id
            and outcomes.signup_date = spend.stat_date

)

select
    signup_date,
    campaign_id,
    campaign_name,
    channel,
    country_code,
    -- Every signup since the first, judged or not: the milestones carry their own age rule.
    {{ review_period('signup_date') }} as review_period,
    spend_usd,
    {%- for column in [
        'signups', 'workspaces_created', 'workspaces_30_days_old', 'workspaces_with_magic_moment',
        'workspaces_120_days_old', 'workspaces_active_in_month_3', 'customers', 'still_paying',
        'current_mrr_usd',
    ] %}
        coalesce({{ column }}, 0) as {{ column }}{% if not loop.last %},{% endif %}
    {%- endfor %}

from joined
