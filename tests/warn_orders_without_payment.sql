-- Every order normally gets at least one payment, even a failed one
{{ config(severity = 'warn') }}

select orders.order_id, orders.created_at
from {{ ref('orders_current') }} as orders
left join {{ ref('payments_current') }} as payments
    on payments.order_id = orders.order_id
where not orders.is_deleted
    and payments.payment_id is null
