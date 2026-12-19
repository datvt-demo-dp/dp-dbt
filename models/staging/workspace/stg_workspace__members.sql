/* The people in each workspace, as they are now. */

with landing as (

    select * from {{ source('workspace_landing', 'workspace_members') }}

),

renamed as (

    select
        member_id,
        workspace_id,
        lower(trim(role)) as role,
        lower(trim(primary_device)) as primary_device,
        {{ utc_date('joined_at') }} as joined_on,
        {{ utc_date('left_at') }} as left_on,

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
    joined_on,
    left_on
from latest
where _dlt_deleted_ts is null
