{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/*
    Sessions, collapsed to one row per session.

    Unlike users and subscriptions, a session is never meaningfully updated
    after it ends, so there is no history worth keeping -- only the latest
    version of each session, with deleted sessions removed. Deletions here come
    from erasure requests cascading from `app.users`.
*/

with landing as (

    select * from {{ source('landing', 'sessions') }}

),

renamed as (

    select
        session_id,
        user_id,
        lower(trim(device)) as device,
        started_at,
        ended_at,
        duration_seconds,
        created_at,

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
        ['session_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    session_id,
    user_id,
    device,
    started_at,
    ended_at,
    duration_seconds,
    created_at
from latest
where _dlt_deleted_ts is null
