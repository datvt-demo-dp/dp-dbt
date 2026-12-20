{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/*
    Workspaces as they are now. A workspace, not a person, is the customer here.
*/

with landing as (

    select * from {{ source('app', 'workspaces') }}

),

renamed as (

    select
        workspace_id,
        name as workspace_name,
        lower(trim(segment)) as segment,
        upper(trim(country)) as country_code,
        lower(trim(signup_channel)) as signup_channel,
        created_by_user_id,
        created_at,
        {{ utc_date('created_at') }} as created_date,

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
        ['workspace_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    workspace_id,
    workspace_name,
    segment,
    country_code,
    signup_channel,
    created_by_user_id,
    created_at,
    created_date
from latest
where _dlt_deleted_ts is null
