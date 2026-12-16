/*
    Every user that reached the landing zone is in the history.

    The whole promise of the append-only landing zone is that the warehouse can
    be rebuilt from it. A key present there but missing from the history breaks
    that promise, and nothing else would notice.
*/

with landed as (

    select
        user_id,
        count(*) as change_rows
    from {{ ref('stg_app__users') }}
    group by user_id

),

history as (

    select distinct user_id
    from {{ ref('hist_app__users') }}

)

select
    landed.user_id,
    landed.change_rows
from landed
left join history
    on landed.user_id = history.user_id
where history.user_id is null
