{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    MRR at each calendar month end, split into new and existing customers.

    `existing_customer_share` is often quoted as if it were retention. It is not:
    it rises when customers stay, and it rises just as well when sales stop.
*/

with changes as (

    select * from {{ ref('stg_app__workspace_subscription_changes') }}

),

month_ends as (

    select distinct
        cohort_month as revenue_month,
        cohort_last_day as month_end
    from {{ ref('int_workspace_cohorts') }}
    where cohort_last_day <= as_of_date

),

first_paid as (

    select
        workspace_id,
        min(effective_date) as first_paid_date
    from changes
    group by 1

),

in_force as (

    select
        month_ends.revenue_month,
        changes.workspace_id,
        changes.mrr_usd,
        first_paid.first_paid_date < month_ends.revenue_month as is_existing
    from month_ends
    inner join changes
        on month_ends.month_end >= changes.effective_date
    inner join first_paid
        on changes.workspace_id = first_paid.workspace_id
    qualify row_number() over (
            partition by month_ends.revenue_month, changes.workspace_id
            order by changes.effective_date desc
        ) = 1

),

totals as (

    select
        revenue_month,
        sum(case when mrr_usd > 0 then 1 else 0 end) as paying_customers,
        sum(mrr_usd) as mrr_usd,
        sum(case when is_existing then mrr_usd else 0 end) as existing_customer_mrr_usd
    from in_force
    group by 1

)

select
    *,
    {{ dbt_utils.safe_divide('existing_customer_mrr_usd', 'mrr_usd') }} as existing_customer_share
from totals
