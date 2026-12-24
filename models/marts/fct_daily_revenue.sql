-- Daily revenue by order date and payment method, using Finance's rules.
-- A full table on purpose: an old day changes when one of its orders is returned later.
{{ config(contract = {'enforced': true}) }}

select
    order_date,
    payment_method,
    count(distinct order_id) as order_count,
    cast(sum(amount_cents) / 100.0 as decimal(18, 2)) as amount
from {{ ref('fct_payments') }}
where is_revenue
group by order_date, payment_method
