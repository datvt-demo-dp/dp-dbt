/*
    One row per paying customer per 30-day period since they first paid,
    including the periods after they cancelled, where MRR is zero.

    `mrr_usd` is what was in force on the period's first day.
*/

with changes as (

    select * from {{ ref('stg_app__workspace_subscription_changes') }}

),

customers as (

    select
        paying.workspace_id,
        cohorts.campaign_id,
        cohorts.campaign_name,
        cohorts.country_code,
        cohorts.channel,
        cohorts.acquisition_group,
        paying.first_paid_date,
        paying.first_mrr_usd as starting_mrr_usd,
        cohorts.as_of_date
    from {{ ref('int_workspace_customers') }} as paying
    inner join {{ ref('int_workspace_cohorts') }} as cohorts
        on paying.workspace_id = cohorts.workspace_id

),

periods as (

    {{ integer_series(24, 'period_number') }}

),

spine as (

    select
        customers.*,
        periods.period_number,
        {{ period_start('customers.first_paid_date', 'periods.period_number') }} as period_start_date
    from customers
    cross join periods
    where {{ period_start('customers.first_paid_date', 'periods.period_number') }}
        <= customers.as_of_date

)

select
    spine.*,
    changes.mrr_usd
from spine
inner join changes
    on spine.workspace_id = changes.workspace_id
        and spine.period_start_date >= changes.effective_date
qualify row_number() over (
        partition by spine.workspace_id, spine.period_number
        order by changes.effective_date desc
    ) = 1
