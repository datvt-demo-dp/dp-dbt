{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/* One row per member per day they opened the app, whether or not they wrote. */

with landing as (

    select * from {{ source('app', 'member_activity') }}

),

renamed as (

    select
        member_id,
        workspace_id,
        activity_date,
        sessions_count,
        messages_sent,
        integrations_connected,

        _dlt_lsn,
        _dlt_deleted_ts,
        _dlt_load_id

    from landing

),

latest as (

    select *
    from renamed
    {{ deduplicate_landing(
        'renamed',
        ['member_id', 'activity_date'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    member_id,
    workspace_id,
    activity_date,
    sessions_count,
    messages_sent,
    integrations_connected
from latest
where _dlt_deleted_ts is null
