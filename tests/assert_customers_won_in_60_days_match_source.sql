/*
    Customers won within 60 days of the signup, counted again from the sources.

    Budget decisions are judged on this number. A wider window would flatter old
    campaigns, whose users have had longer to pay. This checks the result of
    `int_signup_attribution` against a separate count.
*/

with first_payment as (

    select
        workspaces.created_by_user_id as user_id,
        min(changes.effective_date) as paid_on
    from {{ ref('stg_app__workspace_subscription_changes') }} as changes
    inner join {{ ref('stg_app__workspaces') }} as workspaces
        on changes.workspace_id = workspaces.workspace_id
    group by workspaces.created_by_user_id

),

recounted as (

    select
        users.acquisition_campaign_id as campaign_id,
        count(*) as customers
    from {{ ref('hist_app__users') }} as users
    inner join first_payment
        on users.user_id = first_payment.user_id
    where users.version_number = 1
        and first_payment.paid_on < dateadd('day', 60, {{ utc_date('users.created_at') }})
        -- Signups can land before their day's spend does.
        and {{ utc_date('users.created_at') }} < (
            select max(stat_date) from {{ ref('fct_campaign_performance_daily') }}
        )
    group by users.acquisition_campaign_id

),

reported as (

    select
        campaign_id,
        sum(customers_won_in_60_days) as customers
    from {{ ref('fct_campaign_performance_daily') }}
    where stat_date < (select max(stat_date) from {{ ref('fct_campaign_performance_daily') }})
    group by campaign_id

)

select
    reported.campaign_id,
    reported.customers as reported_customers,
    coalesce(recounted.customers, 0) as recounted_customers
from reported
left join recounted
    on reported.campaign_id = recounted.campaign_id
where reported.customers <> coalesce(recounted.customers, 0)
