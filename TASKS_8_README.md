# Task 8: columnar warehouse schema

Robert Martinez-Olivera and Yaswanth Gosukonda

This branch is `Adding-Task-8`. It starts from `Adding-Task-7` and does not change that branch. The two remaining Task 7 MySQL checks, `npm run setup:web` and `npm run test:tasks7`, are still separate.

## Engine

The warehouse is a DuckDB file, `warehouse/hair_fix_warehouse.duckdb`. DuckDB stores these tables in a columnar engine. The file is created locally and is not committed. More views inside the MySQL database `hair_fix_salon` would not meet the requirement. The salon website still reads and writes MySQL for booking and dashboards.

## Create the empty schema

```bash
npm ci
npm run setup:warehouse
```

The command can be run again. It creates any missing tables and does not insert salon rows. It prints the DuckDB version and the table list from `duckdb_tables()`. That catalog exists in DuckDB, not in MySQL. Every listed table has zero rows at this step.

## Star schema

`warehouse/star.sql` defines:

- `DimDate`, `DimLocation`, `DimCustomer`, `DimStaff`, `DimService`, `DimAppointmentStatus`
- `FactAppointment`, `FactPayment`
- `EtlControl`, with the source object, last timestamp, tie-breaker id, last run, status, and row count

Each dimension and fact has a warehouse surrogate key and the operational business key. `DateKey` is `YYYYMMDD`, and `FullDate` is the calendar business key because MySQL has no date table. Every table has `SourceSystem`, `LoadedAt`, and `SourceUpdatedAt`.

`DimLocation.Region`, `FactAppointment.CostAmount`, and `FactPayment.CostAmount` are present and empty. A later task fills region and cost. Booked price and payment amount are the revenue inputs. This task does not calculate profit and does not load appointments.

## Dimension history

`DimCustomer`, `DimStaff`, and `DimService` keep Type 2 history. `ValidFrom`, `ValidTo`, and `IsCurrent` let a later load add a new row when a reported attribute changes, so an old appointment can still show the old name or price. The operational business key stays on every version. The merge that writes those versions is not part of this task.

`DimAppointmentStatus` is Type 1: one row per operational status id. `DimLocation` is also Type 1 in this task. The MySQL version tables from Task 7 remain the operational audit. They are not the warehouse history.

`EtlControl` is only a place to store a watermark. Nothing advances it, and there is no intraday load or reporting query yet. `reports.html` is still the static preview.
