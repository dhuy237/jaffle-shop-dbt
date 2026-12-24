"""Prove that the incremental tables equal a full refresh.

    python scripts/compare_full_refresh.py save       # after the incremental build
    dbt build --full-refresh ...                      # rebuild from all events
    python scripts/compare_full_refresh.py compare    # every row and every column

The customer snapshot is not in the list: --full-refresh never rebuilds a snapshot.
"""
import sys
from pathlib import Path

import duckdb

WAREHOUSE = Path(__file__).resolve().parents[1] / "warehouse.duckdb"
TABLES = [
    "analytics_current_state.orders_current",
    "analytics_current_state.payments_current",
    "analytics_marts.fct_payments",
    "analytics_marts.fct_daily_revenue",
]


def saved_name(table):
    return "incremental_copy." + table.split(".")[1]


def columns(con, table):
    # Sorted by name, because a column added later sits at the end of the incremental table
    return sorted(row[0] for row in con.execute(f"describe {table}").fetchall())


def save(con):
    con.execute("create schema if not exists incremental_copy")
    for table in TABLES:
        con.execute(f"create or replace table {saved_name(table)} as select * from {table}")
        print(f"saved {table}")


def compare(con):
    all_equal = True
    for table in TABLES:
        saved = saved_name(table)
        names = columns(con, table)
        if names != columns(con, saved):
            print(f"DIFFERENT  {table}: the columns are not the same")
            all_equal = False
            continue

        cols = ", ".join(names)
        rows = con.execute(f"select count(*) from {table}").fetchone()[0]
        # Both directions: rows only in the incremental table, and rows only in the full refresh
        only_incremental, only_full = [
            con.execute(
                f"select count(*) from (select {cols} from {a} except all select {cols} from {b})"
            ).fetchone()[0]
            for a, b in [(saved, table), (table, saved)]
        ]
        equal = only_incremental == 0 and only_full == 0
        all_equal = all_equal and equal
        print(
            f"{'EQUAL    ' if equal else 'DIFFERENT'}  {table}: {rows} rows, {len(names)} columns, "
            f"only in incremental = {only_incremental}, only in full refresh = {only_full}"
        )
    return all_equal


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("save", "compare"):
        raise SystemExit("Usage: python scripts/compare_full_refresh.py save|compare")
    with duckdb.connect(str(WAREHOUSE)) as con:
        if sys.argv[1] == "save":
            save(con)
        elif not compare(con):
            raise SystemExit(1)
