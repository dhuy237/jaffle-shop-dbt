-- Reminder: the known differences are explained, but not fixed yet
{{ config(severity = 'warn', tags = ['finance_check']) }}

select *
from {{ ref('finance_revenue_reconciliation') }}
where result = 'known_difference'
