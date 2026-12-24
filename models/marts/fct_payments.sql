-- One row per payment, with the order and customer facts Finance's rules need.
-- The rules are in one place (is_revenue), and every excluded payment can still be looked up.
with joined as (

    select
        payments.payment_id,
        payments.order_id,
        orders.customer_id,
        cast(orders.created_at as date) as order_date,   -- timestamps are UTC
        payments.payment_method,
        payments.payment_status,
        payments.amount_cents,
        orders.order_status,
        coalesce(orders.is_deleted, false) as is_order_deleted,
        coalesce(customers.is_test, false) as is_test_customer,
        orders.customer_id is not null and customers.customer_id is null as is_unknown_customer
    from {{ ref('payments_current') }} as payments
    left join {{ ref('orders_current') }} as orders
        on orders.order_id = payments.order_id
    -- LEFT JOIN: some orders have a customer that is not in the export.
    -- Finance counts these orders, so they must not disappear here.
    left join {{ ref('dim_customers') }} as customers
        on customers.customer_id = orders.customer_id
    where not payments.is_deleted

)

select
    *,
    -- NULL (for example an order that has not landed yet) means "not revenue"
    coalesce(
        payment_status = 'success'
        and order_status <> 'returned'
        and not is_order_deleted
        and not is_test_customer,
        false
    ) as is_revenue
from joined
