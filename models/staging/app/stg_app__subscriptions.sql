{{
    config(
        materialized='view',
        tags=['staging', 'app', 'cdc']
    )
}}

/* The subscription change log, cleaned but not collapsed. */

with landing as (

    select * from {{ source('landing', 'subscriptions') }}

),

renamed as (

    select
        subscription_id,
        user_id,
        lower(trim(plan)) as plan,
        cast(mrr_usd as decimal(10, 2)) as mrr_usd,
        lower(trim(status)) as status,
        started_at,
        cancelled_at,
        created_at,
        updated_at,

        _dlt_lsn,
        _dlt_deleted_ts,
        _dlt_load_id,
        _dlt_id

    from landing

)

select *
from renamed
{{ deduplicate_landing('renamed', ['_dlt_id'], [dlt_load_seq() ~ ' asc']) }}
