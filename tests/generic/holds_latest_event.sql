{#
  The incremental table must hold the event with the highest LSN for every record,
  as if it was rebuilt from all events. Catches any event that the incremental filter missed.
#}
{% test holds_latest_event(model, events, key) %}
with expected as (

    select {{ key }}, max(lsn) as lsn
    from {{ events }}
    group by {{ key }}

)

select
    {{ key }},
    expected.lsn as expected_lsn,
    actual.lsn as actual_lsn
from expected
full outer join {{ model }} as actual using ({{ key }})
where actual.lsn is distinct from expected.lsn
{% endtest %}
