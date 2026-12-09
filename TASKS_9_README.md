# Task 9: region and profit data

Robert Martinez-Olivera and Yaswanth Gosukonda

This step adds the salon data that quarterly profit by region needs. It starts from the Task 8 warehouse schema and does not load that warehouse. The intraday copy and the reporting queries remain later tasks.

Run the existing web setup again. It applies `schema/migrations/004_region_and_cost.sql` without resetting appointments, passwords, or metadata.

```bash
npm ci
npm run setup:web
```

Do not rerun the destructive full build on a database you want to keep.

## Region

`Location.Region` is an explicit value. It is not derived from the state code. New Brunswick is Northeast, Atlanta is Southeast, and Chicago is Midwest. A region change is copied into `LocationVersion`, the same way Task 7 versions the other location columns.

`DimLocation.Region` is the warehouse copy of that column. The DuckDB file still has no salon rows.

## Service cost

`ServiceCost` keeps the cost of each service for a period. `EffectiveTo` is exclusive, and a null `EffectiveTo` means the row is still current. Each service has one current row. A period must end after it starts, and setup rejects seeded periods that overlap. This table is the cost history, so it does not get a second version table.

The haircut cost is 18.00 through 2026-10-31 and 22.00 from 2026-11-01. The other services have one cost from 2020-01-01.

## Booked cost

`Appointment.BookedCost` stores the service cost that was effective at the appointment start. `sp_BookAppointment` writes it, and a before-insert trigger fills it when an insert omits it. A later `ServiceCost` row does not change a cost that was already booked. The completed October haircut stays at 18.00 after the November increase.

`FactAppointment.CostAmount` is the warehouse copy of `BookedCost`. The load must copy it once and must not recompute it from the latest service cost. `FactPayment.CostAmount` stays unused so the same cost is not counted twice. Both columns are still empty until the warehouse load.

## Definitions for the final FRD

There is no final FRD in this repository yet. These are the definitions section 19 should copy.

- **Region** is `Location.Region` for the appointment's salon.
- **Revenue** is succeeded `Charge` amounts on the appointment. `BookedPrice` is not revenue.
- **Refunds** are succeeded `Refund` amounts and reduce revenue. A charge and a matching refund net to zero.
- **Failed, Pending, and Voided** payments add nothing.
- **Partial payments** count only the succeeded net amount, not the unpaid part of `BookedPrice`.
- **Cost** is `Appointment.BookedCost`.
- **Recognized cost** counts only when the status is `Completed`. Cancelled, no-show, and not-yet-completed appointments contribute zero cost.
- A **no-show fee** that succeeded is revenue with zero cost. A failed no-show charge is neither revenue nor cost.
- A **cancellation** keeps whatever succeeded payments remain after refunds, and its cost is zero.
- **Profit** is net revenue minus recognized cost. Both use the appointment region and the calendar quarter of the appointment start.
- The daily dashboard still uses the payment date. That screen is unchanged.

The seeded comparison is Southeast 2026 Q3 profit 32, Northeast 2026 Q4 profit 27, and Midwest 2026 Q4 profit 25. Midwest profit is the succeeded no-show fee. The cancelled visit and the failed charge contribute nothing.

## Tests

```bash
npm test
ALLOW_INTEGRATION_WRITES=1 npm run test:tasks9
```

Use a disposable MySQL ODS. The Task 9 tests update the current haircut cost and restore it, and they insert one far-future appointment that they delete.
