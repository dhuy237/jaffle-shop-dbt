-- The snapshot only sees a change when updated_at moves.
-- This fails when the source changed a customer without a new updated_at.
select export.customer_id
from {{ ref('stg_app__customers') }} as export
left join {{ ref('customers_snapshot') }} as saved
    on saved.customer_id = export.customer_id
    and saved.dbt_valid_to is null
where export.first_name is distinct from saved.first_name
    or export.last_name is distinct from saved.last_name
    or export.email is distinct from saved.email
    or export.phone is distinct from saved.phone
    or export.is_test is distinct from saved.is_test
