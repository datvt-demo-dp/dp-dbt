/*
    One row per customer: a workspace that ever paid, with what it paid first
    and what it pays now.

    A workspace that cancelled stays here with `current_mrr_usd` at zero. It
    still counts as a customer that was once won.
*/

select
    workspace_id,
    min(effective_date) as first_paid_date,
    min_by(mrr_usd, effective_date) as first_mrr_usd,
    max_by(mrr_usd, effective_date) as current_mrr_usd
from {{ ref('stg_app__workspace_subscription_changes') }}
group by workspace_id
