{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/* Product events, collapsed to one row per event. Insert-only in practice. */

with landing as (

    select * from {{ source('landing', 'events') }}

),

renamed as (

    select
        event_id,
        user_id,
        session_id,
        lower(trim(event_name)) as event_name,
        properties,
        occurred_at,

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
        ['event_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    event_id,
    user_id,
    session_id,
    event_name,
    properties,
    occurred_at
from latest
where _dlt_deleted_ts is null
