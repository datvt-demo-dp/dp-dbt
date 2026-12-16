/*
    Every key's versions run 1, 2, 3 ... with nothing missing.

    A key whose first version is not 1, or whose highest version does not equal
    its version count, means an incremental run rebuilt part of a key's history
    without the rest -- the exact failure mode `delete+insert` on the business
    key exists to prevent.
*/

{% for history in scd2_models() %}
    select
        '{{ history.model }}' as model_name,
        {{ history.key }} as business_key,
        min(version_number) as first_version,
        max(version_number) as last_version,
        count(*) as version_count
    from {{ ref(history.model) }}
    group by {{ history.key }}
    having min(version_number) <> 1
        or max(version_number) <> count(*)
    {% if not loop.last %}
        union all
    {% endif %}
{% endfor %}
