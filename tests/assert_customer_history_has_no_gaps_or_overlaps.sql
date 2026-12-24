-- Each version must start before it ends, and end exactly when the next one starts
with versions as (

    select
        customer_id,
        valid_from,
        valid_to,
        lead(valid_from) over (partition by customer_id order by valid_from) as next_valid_from
    from {{ ref('dim_customers_history') }}

)

select *
from versions
where valid_to <= valid_from
    or valid_to is distinct from next_valid_from
