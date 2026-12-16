/*
    No key may have two versions in force at the same moment.

    This is the invariant every point-in-time join depends on: if two versions
    overlap, a join on `valid_from <= t < valid_to` silently duplicates rows and
    every downstream count is wrong by an unpredictable amount.
*/

{% for history in scd2_models() %}
    select
        '{{ history.model }}' as model_name,
        {{ history.key }} as business_key,
        version_number,
        valid_from,
        valid_to,
        next_valid_from
    from (
        select
            {{ history.key }},
            version_number,
            valid_from,
            valid_to,
            lead(valid_from) over (
                partition by {{ history.key }} order by version_number
            ) as next_valid_from
        from {{ ref(history.model) }}
    )
    where next_valid_from is not null
        and valid_to > next_valid_from
    {% if not loop.last %}
        union all
    {% endif %}
{% endfor %}
