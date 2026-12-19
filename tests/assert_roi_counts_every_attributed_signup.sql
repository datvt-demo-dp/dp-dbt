/*
    Every signup attributed to a campaign is counted against that campaign's
    spend.

    The daily fact keeps only days a campaign has spend for, so a signup on any
    other day disappears from it, and return on ad spend is understated with
    nothing to show for it.

    The newest ad day is left out: signups and spend land on separate schedules,
    so its signups can arrive before its spend does.
*/

with last_day as (

    select max(stat_date) as stat_date
    from {{ ref('fct_campaign_performance_daily') }}

),

attributed as (

    select
        acquisition_campaign_id as campaign_id,
        count(distinct user_id) as signups
    from {{ ref('stg_app__users') }}
    where acquisition_campaign_id is not null
        and {{ utc_date('created_at') }} < (select stat_date from last_day)
    group by acquisition_campaign_id

),

counted as (

    select
        campaign_id,
        sum(signups) as signups
    from {{ ref('fct_campaign_performance_daily') }}
    where stat_date < (select stat_date from last_day)
    group by campaign_id

)

select
    attributed.campaign_id,
    attributed.signups as attributed_signups,
    coalesce(counted.signups, 0) as counted_signups
from attributed
left join counted
    on attributed.campaign_id = counted.campaign_id
where attributed.signups <> coalesce(counted.signups, 0)
