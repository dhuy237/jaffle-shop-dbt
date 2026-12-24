-- One row per CDC event that landed, duplicates included. Only renames and types here.
{% set has_gateway = source_has_column(source('app_db', 'cdc_payments'), 'gateway') %}

select
    event_id,
    cast(kafka_offset as bigint) as kafka_offset,
    op,
    op = 'd' as is_deleted,
    cast(lsn as bigint) as lsn,
    cast(source_ts as timestamp) as source_ts,
    cast(ingested_at as timestamp) as ingested_at,
    cast(id as bigint) as payment_id,
    cast(order_id as bigint) as order_id,
    payment_method,
    cast(amount as bigint) as amount_cents,
    status as payment_status,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at
    {% if has_gateway %}
    -- Added by the source team during the week, so it does not exist in batch 1
    , gateway
    {% endif %}
from {{ source('app_db', 'cdc_payments') }}
