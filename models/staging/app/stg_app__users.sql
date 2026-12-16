{{
    config(
        materialized='view',
        tags=['staging', 'app', 'cdc']
    )
}}

/*
    The user change log, cleaned but *not* collapsed.

    Every version of every user stays here: `raw_history/hist_app__users`
    needs the whole log to rebuild the Type 2 history, and the only thing
    removed is an exact replay of a row the landing zone received twice.
*/

with landing as (

    select * from {{ source('landing', 'users') }}

),

renamed as (

    select
        user_id,
        lower(trim(email)) as email,
        trim(full_name) as full_name,
        upper(trim(country)) as country_code,
        lower(trim(signup_channel)) as signup_channel,
        nullif(trim(acquisition_campaign_id), '') as acquisition_campaign_id,
        lower(trim(plan)) as plan,
        lower(trim(status)) as status,
        created_at,
        updated_at,

        -- Replication metadata, passed through for the history model.
        _dlt_lsn,
        _dlt_deleted_ts,
        _dlt_load_id,
        _dlt_id

    from landing

)

select *
from renamed
-- `_dlt_id` is dlt's per-row identity, so this drops only true duplicates: the
-- same change landed twice. Different changes to the same key are untouched.
{{ deduplicate_landing('renamed', ['_dlt_id'], [dlt_load_seq() ~ ' asc']) }}
