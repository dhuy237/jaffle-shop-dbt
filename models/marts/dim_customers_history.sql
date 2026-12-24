-- One row per version of a customer. No name, email or phone in clear text.
-- The hashes still show that an email or phone changed, and when.
select
    dbt_scd_id as customer_version_id,
    customer_id,
    {{ hash_pii('email') }} as email_hash,
    {{ hash_pii('phone') }} as phone_hash,
    is_test,
    created_at,
    dbt_valid_from as valid_from,
    dbt_valid_to as valid_to,
    dbt_valid_to is null as is_current,
    dbt_is_deleted = 'True' as is_deleted
from {{ ref('customers_snapshot') }}
