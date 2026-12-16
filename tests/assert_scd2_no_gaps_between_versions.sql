/*
    Each version must start exactly where the previous one ended.

    A gap means there is a stretch of time the history cannot describe: a
    point-in-time join lands inside it and returns nothing, so the entity looks
    as though it did not exist. Overlaps are caught separately; this catches the
    opposite mistake.
*/

{% for history in scd2_models() %}
    select
        '{{ history.model }}' as model_name,
        {{ history.key }} as business_key,
        version_number,
        valid_to,
        next_valid_from
    from (
        select
            {{ history.key }},
            version_number,
            valid_to,
            lead(valid_from) over (
                partition by {{ history.key }} order by version_number
            ) as next_valid_from
        from {{ ref(history.model) }}
    )
    where next_valid_from is not null
        and valid_to <> next_valid_from
    {% if not loop.last %}
        union all
    {% endif %}
{% endfor %}
