-- One row per CDC event that landed, duplicates included. Only renames and types here.
select
    event_id,
    cast(kafka_offset as bigint) as kafka_offset,
    op,
    op = 'd' as is_deleted,
    cast(lsn as bigint) as lsn,
    cast(source_ts as timestamp) as source_ts,
    cast(ingested_at as timestamp) as ingested_at,
    cast(id as bigint) as order_id,
    cast(user_id as bigint) as customer_id,
    status as order_status,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at
from {{ source('app_db', 'cdc_orders') }}
