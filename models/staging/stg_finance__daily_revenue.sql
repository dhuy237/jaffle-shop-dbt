select
    cast(order_date as date) as order_date,
    payment_method,
    cast(order_count as bigint) as order_count,
    cast(amount as decimal(18, 2)) as amount
from {{ source('finance', 'finance_daily_revenue') }}
