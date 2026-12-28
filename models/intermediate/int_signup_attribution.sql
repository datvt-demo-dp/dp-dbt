/*
    Signups and their eventual value, per campaign per signup day.

    This is the join between the two source systems: the application database
    knows who signed up and what their workspace pays, the advertising API knows
    what it cost to reach them, and `acquisition_campaign_id` is the only thing
    connecting the two.

    People sign up free. The customer is the workspace a person creates, once it
    pays. A person creates one workspace at most (tested), so nothing is counted
    twice.
*/

{% set won_in_60_days -%}
    datediff('day', cohorts.signup_date, customers.first_paid_date) < 60
{%- endset %}

with cohorts as (

    select * from {{ ref('int_user_cohorts') }}

),

customers as (

    select
        workspaces.created_by_user_id as user_id,
        paying.first_paid_date,
        paying.first_mrr_usd,
        paying.current_mrr_usd
    from {{ ref('stg_app__workspaces') }} as workspaces
    inner join {{ ref('int_workspace_customers') }} as paying
        on workspaces.workspace_id = paying.workspace_id
    where workspaces.created_by_user_id is not null

)

select
    cohorts.acquisition_campaign_id as campaign_id,
    cohorts.signup_date,
    cohorts.country_code,
    count(*) as signups,
    count(customers.user_id) as converted_signups,
    count_if(customers.current_mrr_usd > 0) as still_paying,
    coalesce(sum(customers.current_mrr_usd), 0) as current_mrr_usd,

    -- Old signups have had longer to pay and longer to cancel than new ones.
    -- Counting only the first 60 days gives every signup the same chance.
    count_if({{ won_in_60_days }}) as customers_won_in_60_days,
    coalesce(sum(case when {{ won_in_60_days }} then customers.first_mrr_usd end), 0)
        as mrr_won_in_60_days_usd

from cohorts
left join customers
    on cohorts.user_id = customers.user_id
where cohorts.acquisition_campaign_id is not null
group by all
