{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    Retention curves pooled across cohorts, for one slice at a time.

    `dimension = 'all'` is the blended curve. Only cohorts that have completed a
    period are pooled into it, so the cohorts behind a curve change as it moves
    right: late periods describe old cohorts only. That is the weakness of any
    blended number, and why the heatmap is read first.

    The `era` slices compare the first six cohorts with the latest six that have
    completed period 3. `segment_era` does the same inside each segment, which
    separates "the product got better" from "the customers changed".
*/

{% set slices = {
    'all': "'all'",
    'segment': 'segment',
    'integration': "case when has_early_integration then 'connected' else 'not_connected' end",
    'era': 'era',
    'segment_era': "segment || ' / ' || era",
} %}

with cohorts as (

    select * from {{ ref('int_workspace_cohorts') }}

),

cohort_order as (

    select
        cohort_month,
        row_number() over (order by cohort_month) as from_first,
        row_number() over (
            order by
                case
                    when {{ period_is_complete('cohort_last_day', '3', 'as_of_date') }} then 0
                    else 1
                end,
                cohort_month desc
        ) as from_latest
    from (
        select distinct
            cohort_month,
            cohort_last_day,
            as_of_date
        from cohorts
    ) as months

),

labelled as (

    select
        cohorts.*,
        case
            when cohort_order.from_first <= 6 then 'first_6_cohorts'
            when cohort_order.from_latest <= 6 then 'latest_6_cohorts'
        end as era
    from cohorts
    inner join cohort_order
        on cohorts.cohort_month = cohort_order.cohort_month

),

periods as (

    {{ integer_series(23, 'period_number') }}

),

cells as (

    select
        labelled.*,
        periods.period_number,
        coalesce(activity.is_messaged, false) as is_active
    from labelled
    cross join periods
    left join {{ ref('int_workspace_activity_monthly') }} as activity
        on labelled.workspace_id = activity.workspace_id
            and periods.period_number = activity.period_number
    where {{ period_is_complete('labelled.cohort_last_day', 'periods.period_number', 'labelled.as_of_date') }}

),

sliced as (

    {% for dimension, expression in slices.items() %}
        select
            '{{ dimension }}' as dimension,
            {{ expression }} as dimension_value,
            period_number,
            is_active
        from cells
        {% if not loop.last %}union all{% endif %}
    {% endfor %}

)

select
    dimension,
    dimension_value,
    period_number,
    count(*) as workspaces,
    sum(case when is_active then 1 else 0 end) as active_workspaces,
    avg(case when is_active then 1.0 else 0.0 end) as retention_rate

from sliced
where dimension_value is not null
group by 1, 2, 3
