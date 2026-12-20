/*
    One row per paying customer per 30-day period since they first paid,
    including the periods after they cancelled, where MRR is zero.

    `mrr_usd` is what was in force on the period's first day. `is_using` asks a
    different question of the same period: did anybody send a message?
*/

with changes as (

    select * from {{ ref('stg_app__workspace_subscription_changes') }}

),

customers as (

    select
        changes.workspace_id,
        changes.pricing_model,
        changes.billing_period,
        changes.effective_date as first_paid_date,
        changes.mrr_usd as starting_mrr_usd,
        cohorts.as_of_date
    from changes
    inner join {{ ref('int_workspace_cohorts') }} as cohorts
        on changes.workspace_id = cohorts.workspace_id
    where changes.change_type = 'new'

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

),

in_force as (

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

),

invoiced as (

    select
        customers.workspace_id,
        {{ period_number('customers.first_paid_date', 'invoices.invoice_date') }} as period_number,
        sum(case when invoices.invoice_kind = 'recurring' then invoices.amount_usd else 0 end)
            as recurring_invoiced_usd,
        sum(case when invoices.invoice_kind = 'one_time' then invoices.amount_usd else 0 end)
            as one_time_usd
    from customers
    inner join {{ ref('stg_app__workspace_invoices') }} as invoices
        on customers.workspace_id = invoices.workspace_id
    group by 1, 2

),

usage as (

    select distinct
        customers.workspace_id,
        {{ period_number('customers.first_paid_date', 'activity.activity_date') }} as period_number
    from customers
    inner join {{ ref('stg_app__workspace_member_activity') }} as activity
        on customers.workspace_id = activity.workspace_id
            and customers.first_paid_date <= activity.activity_date
    where activity.messages_sent > 0

)

select
    in_force.workspace_id,
    in_force.pricing_model,
    in_force.billing_period,
    in_force.first_paid_date,
    in_force.as_of_date,
    in_force.period_number,
    in_force.period_start_date,
    in_force.starting_mrr_usd,
    in_force.mrr_usd,
    coalesce(invoiced.recurring_invoiced_usd, 0) as recurring_invoiced_usd,
    coalesce(invoiced.one_time_usd, 0) as one_time_usd,
    usage.workspace_id is not null as is_using

from in_force
left join invoiced
    on in_force.workspace_id = invoiced.workspace_id
        and in_force.period_number = invoiced.period_number
left join usage
    on in_force.workspace_id = usage.workspace_id
        and in_force.period_number = usage.period_number
