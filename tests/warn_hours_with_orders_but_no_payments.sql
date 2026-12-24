-- An hour with new orders but no new payments means that payment events are missing
{{ config(severity = 'warn') }}

with orders_per_hour as (

    select date_trunc('hour', created_at) as created_hour, count(*) as order_count
    from {{ ref('orders_current') }}
    where not is_deleted
    group by 1

),

payments_per_hour as (

    select date_trunc('hour', created_at) as created_hour, count(*) as payment_count
    from {{ ref('payments_current') }}
    group by 1

)

select orders_per_hour.*
from orders_per_hour
left join payments_per_hour using (created_hour)
where payments_per_hour.payment_count is null
