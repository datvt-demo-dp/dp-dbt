{{
    config(
        materialized='view',
        tags=['staging', 'app']
    )
}}

/* Charges, with one-time fees kept apart from recurring ones. */

with landing as (

    select * from {{ source('app', 'invoices') }}

),

renamed as (

    select
        invoice_id,
        workspace_id,
        lower(trim(kind)) as invoice_kind,
        invoice_date,
        cast(amount_usd as decimal(12, 2)) as amount_usd,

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
        ['invoice_id'],
        ['coalesce(_dlt_lsn, 0) desc', dlt_load_seq() ~ ' desc']
    ) }}

)

select
    invoice_id,
    workspace_id,
    invoice_kind,
    invoice_date,
    amount_usd
from latest
where _dlt_deleted_ts is null
