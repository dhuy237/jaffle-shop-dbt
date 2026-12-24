"""Print the comparison with Finance and the customer changes. Reads only tables without PII."""
from pathlib import Path

import duckdb

WAREHOUSE = Path(__file__).resolve().parents[1] / "warehouse.duckdb"

QUERIES = {
    "Our revenue compared with Finance, by result": """
        select result, count(*) as row_count, sum(our_amount) as our_amount,
            sum(finance_amount) as finance_amount, sum(amount_diff) as amount_diff
        from analytics_reconciliation.finance_revenue_reconciliation
        group by result order by result""",
    "Rows that differ from Finance": """
        select order_date, payment_method, our_order_count, finance_order_count,
            order_count_diff, our_amount, finance_amount, amount_diff, known_reason
        from analytics_reconciliation.finance_revenue_reconciliation
        where result <> 'match' order by order_date, payment_method""",
    "Hours with new orders but no new payments": """
        with payment_hours as (
            select distinct date_trunc('hour', created_at) as created_hour
            from analytics_current_state.payments_current
        )
        select date_trunc('hour', created_at) as created_hour, count(*) as new_orders
        from analytics_current_state.orders_current
        where not is_deleted
            and date_trunc('hour', created_at) not in (select created_hour from payment_hours)
        group by 1 order by 1""",
    "Customers with more than one version (first 5)": """
        select customer_id, valid_from, valid_to, is_current, left(email_hash, 12) as email_hash_start
        from analytics_marts.dim_customers_history
        qualify count(*) over (partition by customer_id) > 1
        order by customer_id, valid_from limit 10""",
}

with duckdb.connect(str(WAREHOUSE), read_only=True) as con:
    for title, query in QUERIES.items():
        result = con.execute(query)
        names = [column[0] for column in result.description]
        rows = [[str(value) for value in row] for row in result.fetchall()]
        widths = [max(len(row[i]) for row in [names] + rows) for i in range(len(names))]
        print(f"\n{title}")
        for row in [names, ["-" * width for width in widths]] + rows:
            print("  " + "  ".join(value.ljust(width) for value, width in zip(row, widths)).rstrip())
