-- PII columns may exist only in `raw` and in the `pii` schema.
-- depends_on: {{ ref('dim_customers') }}
-- depends_on: {{ ref('fct_payments') }}
select table_schema, table_name, column_name
from information_schema.columns
where column_name in ('first_name', 'last_name', 'email', 'phone')
    and table_catalog = '{{ target.database }}'
    and table_schema not in ('raw', '{{ ref("stg_app__customers").schema }}')
