# Jaffle Shop: daily revenue from CDC events

A dbt project (DuckDB) that turns raw CDC events into current-state tables, a customer history and the daily revenue table for Finance.

**Result**

- 27 of 31 revenue rows match Finance exactly.
- The other 4 rows are all on 13 Apr. We are $1,759 lower, because 4 hours of payment events are missing from the source data.
- Loading batch 1, then batch 2 gives the same tables as a full refresh: every row and every column.

## How to run

Tested with Python 3.13. Run all commands from the project folder.

```bash
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt

python scripts/run_pipeline.py     # runs everything, saves the output in outputs/
```

Or step by step:

```bash
export PII_HASH_SALT=local-dev-only          # PowerShell: $env:PII_HASH_SALT="local-dev-only"

python scripts/load_raw.py --batch 1         # always starts from an empty warehouse
dbt build --exclude-resource-type unit_test --exclude tag:finance_check

python scripts/load_raw.py --batch 2         # appends to batch 1
dbt build --exclude-resource-type unit_test
dbt test --select test_type:unit
```

After batch 1 the Finance tests are excluded, because Finance's file goes up to 16 Apr and batch 1 ends on 13 Apr. Unit tests are a separate step because dbt needs the table to exist before it can unit test an incremental model.

| Output | What it shows |
| --- | --- |
| `outputs/1_build_after_batch_1.txt` | Load and build of batch 1 |
| `outputs/2_build_after_batch_2.txt` | Load and incremental build of batch 2, and the unit tests |
| `outputs/3_results.txt` | Comparison with Finance, the missing hours, customer changes |
| `outputs/4_full_refresh_comparison.txt` | Full refresh, and the comparison with the incremental tables |

The builds finish with 5 warnings after batch 2. All 5 are real problems in the source data, explained below.

## Structure, and why

```
raw            loaded by scripts/load_raw.py, everything as text
  staging          views         clean names and types, one row per event
    current_state  incremental   one row per order / payment, latest state
    pii            snapshot      customer history with clear-text PII (restricted)
      marts        tables        customers without PII, payments, daily revenue
        reconciliation  tables   our revenue next to Finance's
```

- **Staging only renames and sets types.** Duplicates and late events stay visible there.
- **`orders_current` and `payments_current`** hold all the CDC logic, so later models never deal with events.
- **`fct_payments`** has one row per payment and an `is_revenue` column. All Finance rules are in this one place, and anyone can look up why a payment is not counted.
- **`fct_daily_revenue`** only groups `fct_payments`. It is a full table, not incremental, because an old day changes when one of its orders is returned later. It has an enforced contract, so its columns and types cannot change by accident.
- **`dim_customers_history`** has one row per version of a customer. 15 customers changed their email.
- I used no dbt packages. The three generic tests I needed are a few lines each, in `tests/generic/`.

## Incremental approach

The two current-state models use `merge` and answer two different questions with two different columns:

1. **Which events are new?** Use `ingested_at`, the landing time. A late event has an old `source_ts` and an old `lsn`, but a new `ingested_at`. The run also reads the last 24 hours again (`cdc_lookback_hours`), which is safe because of step 2.
2. **Which event is the latest?** Use `lsn`, the position in the database log. A saved row changes only when the new event has a higher `lsn`.

Other choices:

- **Duplicates:** copies of an event have the same `lsn`. I keep the copy that landed first, so an incremental run and a full refresh keep the same one.
- **Deletes:** a deleted order stays in the table with `is_deleted = true`. Old updates for 7 deleted orders land in batch 2. Without the saved row they would bring those orders back.
- **New columns:** `on_schema_change: append_new_columns` adds `gateway` when batch 2 arrives. Older payments keep an empty value.

I tested the other options on this data to see how much they matter:

| Other option | Effect on orders |
| --- | --- |
| Read only events with `lsn` above the last maximum | 1,086 orders in the wrong state, because `lsn` is not in time order across orders |
| Pick the latest event by `ingested_at` | 38 orders in the wrong state |
| Pick the latest event by `source_ts` | 13 deleted orders come back |
| Merge without comparing `lsn` | 7 orders in the wrong state: 6 deleted orders come back, 1 goes from completed back to shipped |

**Proof:** `scripts/compare_full_refresh.py` saves the incremental tables, runs a real `--full-refresh`, and compares every row and column in both directions. See `outputs/4_full_refresh_comparison.txt`. In every normal build, the test `holds_latest_event` also checks that each record has the highest `lsn` of all its events.

### What could break it

- **Events that never reach the warehouse.** Not even a full refresh can fix this. It happened on 13 Apr (see below).
- **`lsn` starts again from a lower number**, for example after moving to a new database server. New changes would look old and be ignored. `holds_latest_event` uses the same rule, so it would not notice. This needs a full refresh and an extra "database version" column before `lsn`.
- **An event that lands with an `ingested_at` more than 24 hours old.** The run would miss it. `holds_latest_event` would fail, and a full refresh fixes it.
- **Deleting old raw events.** A full refresh would then lose old orders.
- **A renamed column or a new type.** `append_new_columns` handles only new columns.
- **The customer snapshot** cannot be rebuilt from raw files, because each export replaces the last one. It must run after every export and needs a backup. It misses a change if `updated_at` does not move (`assert_snapshot_matches_latest_export` checks this). If a customer disappears and returns with an old `updated_at`, the history tests fail and the rows need a manual fix.

## Differences from Finance

| Order date | Method | Our orders | Finance orders | Our amount | Finance amount | Difference |
| --- | --- | --- | --- | --- | --- | --- |
| 2018-04-13 | bank_transfer | 42 | 52 | $1,461 | $1,592 | -$131 |
| 2018-04-13 | coupon | 48 | 57 | $805 | $944 | -$139 |
| 2018-04-13 | credit_card | 240 | 279 | $7,862 | $9,086 | -$1,224 |
| 2018-04-13 | gift_card | 30 | 40 | $1,059 | $1,324 | -$265 |
| **Total** | | | | **$11,187** | **$12,946** | **-$1,759** |

**All four have the same cause: payment events from 10:00 to 14:00 UTC on 13 Apr are missing.**

- There are no payment events in these 4 hours, but order events continue as normal.
- 83 payment IDs are missing from the sequence, and 66 orders have no payment at all. All 66 were created between 10:06 and 13:53 on that day.
- The Kafka offsets have no gap. If the warehouse had lost the events, offsets would be missing. So the events most likely never reached Kafka.

**Most likely cause:** the Debezium connector for `payments` stopped, and the changes from that time were lost.

**Fix:** take a new snapshot of `payments` from the app database for that period. The models will then correct 13 Apr without a code change. I did not change our numbers to match.

The 4 differences are listed in `seeds/known_finance_differences.csv` with their exact size. `assert_revenue_matches_finance` fails on any other difference, or if one of these changes size. A second test keeps warning until they are fixed.

### Source problems that do not cause a difference

- **3 orders have a customer that is not in the export** (orders 400, 1300 and 2200, customers 900 to 902, $91). Finance counts them, so I use a `LEFT JOIN` and treat an unknown customer as "not a test customer". An inner join would lose the $91.
- **Payment 2186 is -$39 with status `success`.** It is the only payment on order 1800, which is completed. It could be a refund or a wrong sign. Finance includes it, so I keep it and the build warns. The source team should check it.
- **`apple_pay` is a new payment method from 14 Apr.** It flows through without a code change, because no model lists the methods.

## PII

- **Where it is:** clear-text name, email and phone exist only in `raw` and in the `pii` schema (the staging view and the snapshot).
- **What analysts see:** the marts have no name at all, and a salted SHA-256 hash of email and phone. The hash still shows that a value changed, and when.
- **The salt** comes from the environment variable `PII_HASH_SALT`. dbt stops if it is not set. The compiled SQL contains the salt, so `target/` and `logs/` are in `.gitignore`.
- **Check:** `assert_no_pii_outside_restricted_schemas` fails if a PII column appears in another schema.
- **Limits:** DuckDB has no users or roles, so here the schemas only show where the border is. In production I would give access to `raw` and `pii` to a small group, and use the warehouse's own column masking. A hash is still personal data, so a request to delete a customer must also cover the snapshot and the history.
- The customer files are in this repo only because the data is fake (see `NOTICE.md`).

## Tests

There are 57 data tests and 2 unit tests. A test stops the build when the numbers could be wrong. It only warns when the data is unusual but the numbers are still the best we have.

| Stops the build | Only warns |
| --- | --- |
| Unique and not-null keys | Hours with new orders but no payments |
| Incremental table does not hold the latest event | Orders without a payment |
| Unknown order or payment status | Unknown payment method |
| Unexplained difference from Finance | Known difference from Finance |
| PII outside the restricted schemas | Customer or order that has not landed |
| Gaps or overlaps in the customer history | Negative payment amount |

The unit tests cover the incremental logic (late event, delete, duplicate, new order) and each Finance rule.

Source freshness is also set up (`dbt source freshness`). It always reports "stale" on this 2018 data, but in production it would have caught the payments outage.

## Assumptions

- When `lsn` and `source_ts` disagree, `lsn` is right. This happens for the 13 deleted orders, where the delete has the highest `lsn` but an earlier time. Finance's numbers agree with this.
- An order is a test order when its customer is a test customer **now**, not when the order was created.
- A payment whose order has not landed yet is not revenue until the order arrives.

## What I would add next

1. An alert on source freshness and on hours without payments, so an outage is found in hours, not days.
2. A new snapshot of `payments` for 13 Apr, then remove the known differences.
3. CI on every pull request: build on a small dataset, run the unit tests, and compare with a full refresh.
4. A real warehouse such as BigQuery: partition the raw events by `ingested_at`, so each run reads only new data, and add access roles and column masking.
5. An agreement with the source team about new columns, new statuses and hard deletes.
