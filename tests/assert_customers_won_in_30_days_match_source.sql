/*
    Customers won in their first 30 days, counted again straight from history.

    Budget decisions are judged on this number. A wider window would flatter old
    campaigns, whose users have had longer to pay. `int_signup_attribution` is
    ephemeral, which a unit test cannot run, so this checks the result instead.
*/

with first_payment as (

    select
        user_id,
        min(started_at) as paid_at
    from {{ ref('hist_app__subscriptions') }}
    where is_current
        and not is_deleted
    group by user_id

),

recounted as (

    select
        users.acquisition_campaign_id as campaign_id,
        count(*) as customers
    from {{ ref('hist_app__users') }} as users
    inner join first_payment
        on users.user_id = first_payment.user_id
    where users.version_number = 1
        and datediff('second', users.created_at, first_payment.paid_at) < 30 * 24 * 60 * 60
        -- Signups can land before their day's spend does.
        and {{ utc_date('users.created_at') }} < (
            select max(stat_date) from {{ ref('fct_campaign_performance_daily') }}
        )
    group by users.acquisition_campaign_id

),

reported as (

    select
        campaign_id,
        sum(customers_won_in_30_days) as customers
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
