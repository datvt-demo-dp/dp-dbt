{{
    config(
        materialized='table',
        tags=['marts', 'retention']
    )
}}

/*
    D7, D30 and D90 retention of people, rather than of workspaces.

    A member counts as retained at day N if they sent a message in the seven days
    starting on day N. Asking about day N alone would mostly measure whether it
    fell on a weekend. Members whose window has not finished are left out.
*/

{% set slices = {
    'all': "'all'",
    'device': 'primary_device',
    'segment': 'segment',
    'country': 'country_code',
} %}

with milestones as (

    select 7 as milestone_day
    union all
    select 30
    union all
    select 90

),

members as (

    select
        members.member_id,
        members.primary_device,
        members.joined_date,
        cohorts.segment,
        cohorts.country_code,
        milestones.milestone_day
    from {{ ref('stg_app__workspace_members') }} as members
    inner join {{ ref('int_workspace_cohorts') }} as cohorts
        on members.workspace_id = cohorts.workspace_id
    cross join milestones
    where cast({{ dbt.dateadd('day', 'milestones.milestone_day + 6', 'members.joined_date') }} as date)
        <= cohorts.as_of_date

),

flagged as (

    select
        members.member_id,
        members.primary_device,
        members.segment,
        members.country_code,
        members.milestone_day,
        max(case when activity.messages_sent > 0 then 1 else 0 end) as is_retained
    from members
    left join {{ ref('stg_app__workspace_member_activity') }} as activity
        on members.member_id = activity.member_id
            and {{ dbt.datediff('members.joined_date', 'activity.activity_date', 'day') }}
            between members.milestone_day and members.milestone_day + 6
    group by 1, 2, 3, 4, 5

),

sliced as (

    {% for dimension, expression in slices.items() %}
        select
            '{{ dimension }}' as dimension,
            {{ expression }} as dimension_value,
            milestone_day,
            is_retained
        from flagged
        {% if not loop.last %}union all{% endif %}
    {% endfor %}

)

select
    dimension,
    dimension_value,
    milestone_day,
    count(*) as members,
    sum(is_retained) as retained_members,
    avg(cast(is_retained as decimal(10, 4))) as retention_rate

from sliced
group by 1, 2, 3
