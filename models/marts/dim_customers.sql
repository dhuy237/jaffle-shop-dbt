-- One row per customer: the current version from the history
select
    customer_id,
    email_hash,
    phone_hash,
    is_test,
    is_deleted,
    created_at,
    valid_from as last_changed_at
from {{ ref('dim_customers_history') }}
where is_current
