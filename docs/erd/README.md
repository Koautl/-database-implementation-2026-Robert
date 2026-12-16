# Hair Fix Salon final ERD

[Open the PDF](../../output/pdf/Hair_Fix_Salon_Final_ERD.pdf). This is the current ERD for the final project; the older midterm diagram is retained as a historical artifact.

The diagram uses a white background and nine landscape pages so the final schema remains readable:

1. Accounts, locations and service qualifications
2. Appointments, workflow and payments
3. Appointment event history and corrections
4. Dynamic screens and booking integrity
5. Temporal versions: people and services
6. Temporal versions: booking and workflow
7. Columnar warehouse star schema
8. Intraday load control and lineage
9. Reporting database and BI-query lineage

## Reading the diagram

PK means primary key, UQ means unique, and FK means enforced foreign key. Solid arrows are SQL foreign-key relationships; dashed arrows are logical relationships without declared foreign keys. Dotted arrows describe data flow, not cardinality. Cardinalities read parent : child, with 1 meaning exactly one, 0..1 optional, and 0..N zero or many. Selected attributes are shown; SQL remains the full data dictionary.

For example, each appointment has one customer, while a customer can have zero or many appointments. Temporal tables retain versions even after a source record is deleted. Warehouse fact/dimension links are logical links, and reporting tables show their aggregation grain rather than claiming keys that the SQL does not declare.

## Source and verification

Based on SQL baseline `4178427`, including migrations 001 through 008. Sources are `schema/tables.sql`, `schema/keys.sql`, `schema/migrations/`, `scripts/setup-etl.js`, `warehouse/star.sql`, `warehouse/runtime.sql`, `reporting/refresh.js`, and `reporting/utilization.sql`. ETL behavior was also checked in `warehouse/etl.js`.

[Validation results](validation.json) cover 32 ODS tables, 13 warehouse tables, 7 reporting tables, and 25 distinct enforced parent/child FK pairs. Multiple foreign keys between the same pair are shown separately where relevant. The check verifies table coverage, FK-pair coverage and PDF text; rendered pages were also reviewed. This is a static source check, not a new live-database test run.

## Editable source and rebuilding

The maintained model is in [build_erd.py](build_erd.py). Generated [DOT and SVG files](diagrams/) are included for all nine pages, along with [model.json](model.json). SVGs open in a browser; DOT files can be edited in Graphviz. Regeneration overwrites these generated files, so make lasting changes in the Python model.

Requirements: Python 3 with `reportlab` and `pypdf`, Graphviz (`dot`), and Fontconfig (`fc-match`) with a usable sans-serif TrueType font. From the repository root:

```sh
python3 docs/erd/build_erd.py
python3 docs/erd/validate_erd.py
```

Review the rendered PDF after changes. These commands generate documentation only and do not connect to or modify the databases.
