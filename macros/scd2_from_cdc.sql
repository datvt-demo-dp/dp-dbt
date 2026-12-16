{#-
    Builds a Type 2 history table from an append-only CDC log.

    Why this rather than a dbt snapshot
    -----------------------------------
    A snapshot compares the source to the snapshot table at the moment it runs,
    so it can only ever see the state at that moment: two changes to one key
    between runs become one version, and a row deleted and recreated in between
    is invisible. It also cannot be rebuilt -- the history only exists in the
    snapshot table, so a mistake in it is permanent.

    This model derives the history from the change log itself, which the landing
    zone has kept in full. Every change gets its own version, a hard delete
    closes the window, and the whole table can be dropped and rebuilt from the
    landing zone at any time. `snapshots/ads_campaigns_snapshot.sql` keeps the
    snapshot approach alongside it, for the source that has no real CDC.

    How it stays incremental
    ------------------------
    `_dlt_load_seq` on each row records the highest load the key was seen in.
    An incremental run finds the keys that appear in a newer load, then rebuilds
    *every* version of those keys from the complete landing history and replaces
    them with `delete+insert`. So an incremental run and a full refresh produce
    the same table -- which is what makes "replayable" true rather than a claim.

    Arguments
    ---------
    source_relation   the landing table, as a `ref()` or `source()`
    primary_key       the business key column
    tracked_columns   columns whose change starts a new version
    changed_at_column the source's own "when did this change" column
    carried_columns   columns kept on the output but which do not start a
                      version on their own (defaults to none)
-#}
{% macro scd2_from_cdc(
    source_relation,
    primary_key,
    tracked_columns,
    changed_at_column,
    carried_columns=[]
) %}

    {%- set output_columns = tracked_columns + carried_columns -%}
    {%- set far_future = "cast('9999-12-31 23:59:59' as timestamp_ntz)" -%}

with
{% if is_incremental() %}
changed_keys as (

    -- Keys touched by a load this table has not processed yet.
    select distinct {{ primary_key }}
    from {{ source_relation }}
    where {{ dlt_load_seq() }} > (
        select coalesce(max(_dlt_load_seq), 0) from {{ this }}
    )

),
{% endif %}

landing as (

    -- The full history of the keys being rebuilt. Deliberately *not* filtered
    -- by load sequence: a version in the middle of a key's history can only be
    -- placed correctly if every version of that key is in scope.
    select *
    from {{ source_relation }}
    {% if is_incremental() %}
    where {{ primary_key }} in (select {{ primary_key }} from changed_keys)
    {% endif %}

),

typed as (

    select
        {{ primary_key }},
    {%- for column in output_columns %}
        {{ column }},
    {%- endfor %}

        -- Replication metadata, normalised. The initial snapshot has no LSN,
        -- so it sorts first, which is correct: it is the oldest state known.
        coalesce(_dlt_lsn, 0) as change_lsn,
        {{ dlt_load_seq() }} as load_seq,
        _dlt_id as change_id,
        _dlt_deleted_ts is not null as is_deleted,

        -- When the change happened. A delete carries the commit timestamp;
        -- everything else carries the source's own column, and the load time is
        -- the last resort for a row that has neither.
        coalesce(
            _dlt_deleted_ts,
            {{ changed_at_column }},
            {{ dlt_loaded_at() }}
        ) as changed_at

    from landing

),

ordered as (

    select
        *,
        row_number() over (
            partition by {{ primary_key }}
            order by change_lsn, load_seq, change_id
        ) as change_seq,

        -- The key's high-water mark, kept on every version so the next
        -- incremental run knows what it has already processed. Taken before
        -- no-op changes are dropped, or a run whose only change was a no-op
        -- would reprocess the same key for ever.
        max(load_seq) over (partition by {{ primary_key }}) as high_water_load_seq

    from typed

),

hashed as (

    select
        *,
        {{ dbt_utils.generate_surrogate_key(
            tracked_columns + ['is_deleted']
        ) }} as row_hash
    from ordered

),

real_changes as (

    -- An UPDATE that touched a column this model does not track, or a row that
    -- the landing zone received twice, produces an identical hash. Those are
    -- not new versions and must not appear as ones.
    select *
    from (
        select
            *,
            lag(row_hash) over (
                partition by {{ primary_key }} order by change_seq
            ) as previous_row_hash
        from hashed
    )
    where previous_row_hash is null
       or row_hash <> previous_row_hash

),

versioned as (

    select
        *,
        row_number() over (
            partition by {{ primary_key }} order by change_seq
        ) as version_number,

        -- Forced non-decreasing. A source `updated_at` can go backwards (clock
        -- skew, a backfill, a restated row), and a validity window that ends
        -- before it starts would corrupt every point-in-time join downstream.
        max(changed_at) over (
            partition by {{ primary_key }}
            order by change_seq
            rows between unbounded preceding and current row
        ) as valid_from_raw

    from real_changes

)

select
    {{ dbt_utils.generate_surrogate_key([primary_key, 'version_number']) }} as version_id,
    {{ primary_key }},
{%- for column in output_columns %}
    {{ column }},
{%- endfor %}

    version_number,
    valid_from_raw as valid_from,
    coalesce(
        lead(valid_from_raw) over (
            partition by {{ primary_key }} order by version_number
        ),
        {{ far_future }}
    ) as valid_to,
    lead(valid_from_raw) over (
        partition by {{ primary_key }} order by version_number
    ) is null as is_current,
    is_deleted,

    row_hash,
    change_lsn,
    high_water_load_seq as _dlt_load_seq,
    {{ dbt.current_timestamp() }} as _dbt_updated_at

from versioned

{% endmacro %}
