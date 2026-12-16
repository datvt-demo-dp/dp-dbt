/*
    Every key has exactly one current version -- no more, and no fewer.

    Two current versions duplicate the key in every dimension built from the
    history. Zero current versions make the key disappear from them entirely,
    which is worse, because nothing downstream raises an error about a row that
    is simply absent.
*/

{% for history in scd2_models() %}
    select
        '{{ history.model }}' as model_name,
        {{ history.key }} as business_key,
        count_if(is_current) as current_versions
    from {{ ref(history.model) }}
    group by {{ history.key }}
    having count_if(is_current) <> 1
    {% if not loop.last %}
        union all
    {% endif %}
{% endfor %}
