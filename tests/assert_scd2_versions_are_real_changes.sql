/*
    Two consecutive versions of one key must differ.

    A version whose tracked columns are identical to the previous one is not a
    change -- it is a replayed row or an update to an untracked column. Letting
    those through inflates the history and makes "how often does a user change
    status" unanswerable.
*/

{% for history in scd2_models() %}
    select
        '{{ history.model }}' as model_name,
        {{ history.key }} as business_key,
        version_number,
        row_hash
    from (
        select
            {{ history.key }},
            version_number,
            row_hash,
            lag(row_hash) over (
                partition by {{ history.key }} order by version_number
            ) as previous_row_hash
        from {{ ref(history.model) }}
    )
    where previous_row_hash = row_hash
    {% if not loop.last %}
        union all
    {% endif %}
{% endfor %}
