-- Our daily revenue next to Finance's, one row per date and payment method.
-- result = match / known_difference / unexpected_difference
with finance as (

    select * from {{ ref('stg_finance__daily_revenue') }}

),

ours as (

    -- Compare only the days that Finance sent
    select *
    from {{ ref('fct_daily_revenue') }}
    where order_date between (select min(order_date) from finance)
        and (select max(order_date) from finance)

),

compared as (

    select
        coalesce(finance.order_date, ours.order_date) as order_date,
        coalesce(finance.payment_method, ours.payment_method) as payment_method,
        coalesce(ours.order_count, 0) as our_order_count,
        coalesce(finance.order_count, 0) as finance_order_count,
        coalesce(ours.order_count, 0) - coalesce(finance.order_count, 0) as order_count_diff,
        coalesce(ours.amount, 0) as our_amount,
        coalesce(finance.amount, 0) as finance_amount,
        coalesce(ours.amount, 0) - coalesce(finance.amount, 0) as amount_diff
    -- FULL JOIN, so a row that exists on only one side is also a difference
    from finance
    full outer join ours
        on ours.order_date = finance.order_date
        and ours.payment_method = finance.payment_method

)

select
    compared.*,
    case
        when compared.order_count_diff = 0 and compared.amount_diff = 0 then 'match'
        -- Known only if the size is exactly what we investigated
        when compared.order_count_diff = known.order_count_diff
            and compared.amount_diff = known.amount_diff then 'known_difference'
        else 'unexpected_difference'
    end as result,
    known.reason as known_reason
from compared
left join {{ ref('known_finance_differences') }} as known
    on known.order_date = compared.order_date
    and known.payment_method = compared.payment_method
