"""Load one batch of raw files into the `raw` schema of DuckDB.

    python scripts/load_raw.py --batch 1    # starts from an empty warehouse
    python scripts/load_raw.py --batch 2    # appends to batch 1

CDC files are appended. The customer export replaces the previous one.
Everything is loaded as text. Types are set in the dbt staging models.
"""
import argparse
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
WAREHOUSE = ROOT / "warehouse.duckdb"


def column_names(con, table):
    return [row[0] for row in con.execute(f"describe {table}").fetchall()]


def append_cdc(con, name, batch):
    file = DATA / f"batch_{batch}" / f"{name}.csv"
    con.execute(
        f"""create or replace temp table new_rows as
            select *, {batch} as _batch
            from read_csv('{file.as_posix()}', header = true, all_varchar = true)"""
    )
    con.execute(f"create table if not exists raw.{name} as select * from new_rows limit 0")

    # The source team can add columns (payments.gateway). Add them to the raw table too.
    existing = column_names(con, f"raw.{name}")
    for column in column_names(con, "new_rows"):
        if column not in existing:
            con.execute(f"alter table raw.{name} add column {column} varchar")
            print(f"  raw.{name}: new column '{column}' added")

    # Remove this batch first, so running the same load twice does not add rows twice
    con.execute(f"delete from raw.{name} where _batch = {batch}")
    con.execute(f"insert into raw.{name} by name select * from new_rows")

    added, total = con.execute(
        f"select count(*) filter (where _batch = {batch}), count(*) from raw.{name}"
    ).fetchone()
    print(f"  raw.{name}: {added} rows loaded, {total} rows in total")


def replace_table(con, name, file):
    con.execute(
        f"""create or replace table raw.{name} as
            select * from read_csv('{file.as_posix()}', header = true, all_varchar = true)"""
    )
    total = con.execute(f"select count(*) from raw.{name}").fetchone()[0]
    print(f"  raw.{name}: replaced, {total} rows")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--batch", type=int, choices=[1, 2], required=True)
    batch = parser.parse_args().batch

    if batch == 1:
        WAREHOUSE.unlink(missing_ok=True)
    elif not WAREHOUSE.exists():
        raise SystemExit("Load and build batch 1 before batch 2.")

    print(f"Loading batch {batch}")
    with duckdb.connect(str(WAREHOUSE)) as con:
        con.execute("create schema if not exists raw")
        append_cdc(con, "cdc_orders", batch)
        append_cdc(con, "cdc_payments", batch)
        replace_table(con, "customers", DATA / f"batch_{batch}" / "customers.csv")
        replace_table(con, "finance_daily_revenue", DATA / "finance_daily_revenue.csv")


if __name__ == "__main__":
    main()
