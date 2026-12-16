# Hair Fix Salon schema history

This file records how the schema moved from the midterm operational database to the current one. It does not replace the midterm documents.

| Version | Document | What it describes |
| --- | --- | --- |
| Midterm | `MidtermDocs/Hair_Fix_Salon_FRD_Revised.pdf` | September functional requirements for the operational salon database |
| Midterm | `MidtermDocs/Hair_Fix_Salon_Technical_Design_Document.pdf` | October technical design for that operational database |
| Midterm | `MidtermDocs/ERDiagramHairSalon.pdf` | Operational ERD from that submission |
| Final draft | `docs/Hair_Fix_Salon_FRD.md` | Current functional requirements |
| Final draft | `docs/Hair_Fix_Salon_TDD.md` | Current technical design |

The current final FRD/TDD are maintained in Markdown and supersede the midterm scope for the final project. The PDFs above remain historical. The [final ERD](../output/pdf/Hair_Fix_Salon_Final_ERD.pdf) covers the ODS, history, warehouse and reporting schemas; [editable sources](erd/README.md) are included.

## Changes after the midterm ODS

The base operational tables still come from `schema/tables.sql`. Later changes are the numbered scripts in `schema/migrations/`. `SchemaVersion` stores the script name, checksum, applied time, and Git commit for an upgrade that preserves existing business rows.

| Order | Script | Schema change |
| --- | --- | --- |
| 1 | `001_web_sessions.sql` | Adds `WebSession` and makes `sp_ResolveActor` load the role for the trusted application account from that session. |
| 2 | `002_screen_metadata.sql` | Adds `ScreenDefinition`, `INDICATOR`, and `VALUE` for generated screens. |
| 3 | `003_temporal_history.sql` | Adds one version table for each mutable operational table, capture triggers, and `vw_TemporalAudit`. |
| 4 | `004_region_and_cost.sql` | Adds `Location.Region`, effective-dated `ServiceCost`, and `Appointment.BookedCost`. |
| 5 | `005_integrity.sql` | Adds payment foreign keys, payment checks, the nullable-safe external-reference uniqueness rule, booking locks, and `sp_AddAppointmentCorrection`. |
| 6 | `006_salon_time.sql` | Adds `SchemaVersion`. `fn_SalonNow` returns an error when the location or its named time zone is missing. |
| 7 | `007_booking_guards.sql` | Adds AppointmentInterval and direct insert/update overlap and inactive-service guards; runtime cannot edit the projection. |
| 8 | `008_payment_lock.sql` | Serializes payments on the appointment, uses the unique reference constraint for duplicate races, and preserves genuine deadlock errors. |

The warehouse and reporting databases are separate DuckDB files, created by `warehouse/star.sql` and the reporting refresh. They are not tables inside the MySQL operational schema.
