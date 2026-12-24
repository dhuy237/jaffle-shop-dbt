-- Latest customer export. Contains PII, so it is built in the restricted `pii` schema.
{{ config(schema = 'pii', tags = ['pii']) }}

select
    cast(id as bigint) as customer_id,
    first_name,
    last_name,
    email,
    phone,
    cast(is_test as boolean) as is_test,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at
from {{ source('app_db', 'customers') }}
