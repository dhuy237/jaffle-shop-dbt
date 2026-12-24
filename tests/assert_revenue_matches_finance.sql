-- Fails when our revenue differs from Finance's, except for differences we already explained
-- in seeds/known_finance_differences.csv.
-- Run it only when all data for Finance's period has landed. After batch 1 the tag is excluded.
{{ config(tags = ['finance_check']) }}

select *
from {{ ref('finance_revenue_reconciliation') }}
where result = 'unexpected_difference'
