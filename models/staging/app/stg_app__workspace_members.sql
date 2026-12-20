{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/* The people in each workspace, as they are now. */

with landing as (

    select * from {{ source('app', 'workspace_members') }}

),

renamed as (

    select
        member_id,
        workspace_id,
        lower(trim(role)) as role,
        lower(trim(primary_device)) as primary_device,
        {{ utc_date('joined_at') }} as joined_date,
        {{ utc_date('left_at') }} as left_date,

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
        ['member_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    member_id,
    workspace_id,
    role,
    primary_device,
    joined_date,
    left_date
from latest
where _dlt_deleted_ts is null
