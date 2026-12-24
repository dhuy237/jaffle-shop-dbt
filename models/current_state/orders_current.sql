-- One row per order with its latest state in the app database.
-- Deleted orders stay here with is_deleted = true, so a late event cannot bring them back.
{{ config(
    materialized = 'incremental',
    incremental_strategy = 'merge',
    unique_key = 'order_id',
    on_schema_change = 'append_new_columns'
) }}

with new_events as (

    select *
    from {{ ref('stg_app__order_events') }}
    {% if is_incremental() %}
    -- Which events are new? Ask when they LANDED (ingested_at), not when they happened.
    -- A late event has an old source_ts and an old lsn, but a new ingested_at.
    where ingested_at >= (
        select coalesce(max(ingested_at), timestamp '1970-01-01')
            - interval '{{ var("cdc_lookback_hours") }} hours'
        from {{ this }}
    )
    {% endif %}

),

latest_event as (

    -- Which event is the latest? Ask the database log (lsn).
    -- Copies of one event share the same lsn. Keep the first copy that landed,
    -- so an incremental run and a full refresh keep the same one.
    select *
    from new_events
    qualify row_number() over (
        partition by order_id
        order by lsn desc, ingested_at asc
    ) = 1

)

select latest_event.*
from latest_event
{% if is_incremental() %}
-- Update a row only when the new event is later than the one already saved
left join {{ this }} as saved
    on saved.order_id = latest_event.order_id
where saved.order_id is null
    or latest_event.lsn > saved.lsn
{% endif %}
