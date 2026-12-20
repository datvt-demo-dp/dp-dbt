{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/* Every change to a subscription. An insert-only log, so it is the MRR history. */

with landing as (

    select * from {{ source('app', 'subscription_changes') }}

),

renamed as (

    select
        change_id,
        workspace_id,
        lower(trim(change_type)) as change_type,
        effective_date,
        lower(trim(pricing_model)) as pricing_model,
        lower(trim(billing_period)) as billing_period,
        seats,
        cast(mrr_usd as decimal(12, 2)) as mrr_usd,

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
        ['change_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    change_id,
    workspace_id,
    change_type,
    effective_date,
    pricing_model,
    billing_period,
    seats,
    mrr_usd
from latest
where _dlt_deleted_ts is null
