/*
    Staging keeps the platform's latest revision of a restated day.

    The landing zone holds every revision; exactly one must survive into
    staging, and it must be the highest. Keeping an earlier one would report
    spend the platform has already corrected.
*/

with landing_max as (

    select
        campaign_id,
        stat_date,
        max(cast(revision as integer)) as max_revision
    from {{ source('landing', 'ads_campaign_daily_stats') }}
    group by campaign_id, stat_date

)

select
    landing_max.campaign_id,
    landing_max.stat_date,
    landing_max.max_revision,
    staged.revision as staged_revision
from landing_max
inner join {{ ref('stg_ads__campaign_daily_stats') }} as staged
    on landing_max.campaign_id = staged.campaign_id
        and landing_max.stat_date = staged.stat_date
where staged.revision <> landing_max.max_revision
