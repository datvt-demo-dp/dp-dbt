{{
    config(
        materialized='table',
        tags=['marts', 'marketing']
    )
}}

/*
    Which ads bring customers who stay and grow?

    The bridge between two sets of models: what a campaign cost and who signed
    up, and what became of the teams those people created. A team is credited to
    the campaign that brought its creator, on the day the creator signed up.

    Personal plans and team plans are separate products, so their revenue is
    kept in separate columns. Whether to add them up is the reader's decision.

    Teams created before the first recorded user have no creator and are not
    here: nobody can say what brought them.
*/

{% set free_channels = "('organic', 'direct', 'referral')" %}
{% set review_date = "cast('" ~ var('budget_review_date') ~ "' as date)" %}

with users as (

    select
        user_id,
        signup_date,
        acquisition_campaign_id as campaign_id,
        case
            when acquisition_campaign_id is not null then 'campaign'
            when signup_channel in {{ free_channels }} then signup_channel
            else 'lost campaign'
        end as source
    from {{ ref('int_user_cohorts') }}

),

personal_plans as (

    select
        user_id,
        sum(case when status = 'active' then mrr_usd else 0 end) as mrr_usd
    from {{ ref('hist_app__subscriptions') }}
    where is_current
        and not is_deleted
    group by user_id

),

team_mrr as (

    -- What each team pays now. Zero after it cancels.
    select
        workspace_id,
        max_by(mrr_usd, effective_date) as mrr_usd
    from {{ ref('stg_app__workspace_subscription_changes') }}
    group by workspace_id

),

teams as (

    select
        cohorts.created_by_user_id as user_id,
        coalesce(team_mrr.mrr_usd, 0) as mrr_usd,
        {{ period_is_complete('cohorts.created_date', '3', 'cohorts.as_of_date') }} as is_old_enough,
        coalesce(activity.is_messaged, false) as is_active_in_month_3
    from {{ ref('int_workspace_cohorts') }} as cohorts
    left join team_mrr
        on cohorts.workspace_id = team_mrr.workspace_id
    left join {{ ref('int_workspace_activity_monthly') }} as activity
        on cohorts.workspace_id = activity.workspace_id
            and activity.period_number = 3
    where cohorts.created_by_user_id is not null

),

outcomes as (

    select
        users.signup_date,
        users.campaign_id,
        users.source,
        count(distinct users.user_id) as signups,
        count(distinct personal_plans.user_id) as personal_customers,
        -- A user creates one team at most (tested), so nothing is counted twice.
        coalesce(sum(personal_plans.mrr_usd), 0) as personal_mrr_usd,
        count(teams.user_id) as teams_created,
        count_if(teams.mrr_usd > 0) as paying_teams,
        coalesce(sum(teams.mrr_usd), 0) as team_mrr_usd,
        count_if(teams.is_old_enough) as teams_old_enough,
        count_if(teams.is_old_enough and teams.is_active_in_month_3) as teams_active_in_month_3
    from users
    left join personal_plans
        on users.user_id = personal_plans.user_id
    left join teams
        on users.user_id = teams.user_id
    group by users.signup_date, users.campaign_id, users.source

),

joined as (

    -- A day with spend and no signups still cost money.
    select
        coalesce(outcomes.signup_date, spend.stat_date) as signup_date,
        coalesce(outcomes.campaign_id, spend.campaign_id) as campaign_id,
        spend.campaign_name,
        coalesce(spend.channel, outcomes.source) as channel,
        spend.country_code,
        coalesce(spend.spend_usd, 0) as spend_usd,
        outcomes.* exclude (signup_date, campaign_id, source)
    from outcomes
    full outer join {{ ref('fct_campaign_performance_daily') }} as spend
        on outcomes.campaign_id = spend.campaign_id
            and outcomes.signup_date = spend.stat_date

),

periods as (

    select
        *,
        case
            when dateadd('day', 30, last_day(signup_date, 'month')) > {{ utc_today() }} then null
            when signup_date < {{ review_date }} then 'before'
            else 'after'
        end as review_period
    from joined

),

months as (

    select
        review_period,
        count(distinct date_trunc('month', signup_date)) as months_in_period
    from periods
    where review_period is not null
    group by review_period

)

select
    periods.signup_date,
    periods.campaign_id,
    periods.campaign_name,
    periods.channel,
    periods.country_code,
    periods.review_period,
    months.months_in_period,
    periods.spend_usd,
    coalesce(periods.signups, 0) as signups,
    coalesce(periods.personal_customers, 0) as personal_customers,
    coalesce(periods.personal_mrr_usd, 0) as personal_mrr_usd,
    coalesce(periods.teams_created, 0) as teams_created,
    coalesce(periods.paying_teams, 0) as paying_teams,
    coalesce(periods.team_mrr_usd, 0) as team_mrr_usd,
    coalesce(periods.teams_old_enough, 0) as teams_old_enough,
    coalesce(periods.teams_active_in_month_3, 0) as teams_active_in_month_3

from periods
left join months
    on periods.review_period = months.review_period
