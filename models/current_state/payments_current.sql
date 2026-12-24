-- One row per payment with its latest state in the app database.
-- Same logic as orders_current. See the comments there for the reasons.
{{ config(
    materialized = 'incremental',
    incremental_strategy = 'merge',
    unique_key = 'payment_id',
    on_schema_change = 'append_new_columns'
) }}

with new_events as (

    select *
    from {{ ref('stg_app__payment_events') }}
    {% if is_incremental() %}
    where ingested_at >= (
        select coalesce(max(ingested_at), timestamp '1970-01-01')
            - interval '{{ var("cdc_lookback_hours") }} hours'
        from {{ this }}
    )
    {% endif %}

),

latest_event as (

    select *
    from new_events
    qualify row_number() over (
        partition by payment_id
        order by lsn desc, ingested_at asc
    ) = 1

)

select latest_event.*
from latest_event
{% if is_incremental() %}
left join {{ this }} as saved
    on saved.payment_id = latest_event.payment_id
where saved.payment_id is null
    or latest_event.lsn > saved.lsn
{% endif %}
