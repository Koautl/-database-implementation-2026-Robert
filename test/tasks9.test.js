import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import mysql from 'mysql2/promise';
import { getConfig } from '../server/config.js';

if (process.env.ALLOW_INTEGRATION_WRITES !== '1') {
  throw new Error('Use an isolated test database and set ALLOW_INTEGRATION_WRITES=1');
}

const config = getConfig();
const probeNote = 'Task 9 cost snapshot probe';
let root;

const knownNotes = [
  'Completed sample appointment',
  'Future color appointment',
  'Confirmed blowout',
  'Cancelled with refund',
  'No-show sample',
  'Confirmed highlights appointment',
  'Task 9 southeast completed haircut',
  'Task 9 southeast partial payment',
  'Task 9 midwest cancelled refund',
  'Task 9 midwest failed no-show',
  'Task 9 midwest no-show fee'
];

before(async () => {
  root = await mysql.createConnection({
    ...config.db,
    user: process.env.SETUP_DB_USER || 'root',
    password: process.env.SETUP_DB_PASSWORD || '',
    dateStrings: true,
    multipleStatements: false
  });
  const [[region]] = await root.query(`SELECT COUNT(*) AS n FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'Location' AND COLUMN_NAME = 'Region'`);
  if (!Number(region.n)) throw new Error('Region is missing. Run npm run setup:web before the Task 9 tests.');
  await root.query('DELETE FROM Appointment WHERE Notes = ?', [probeNote]);
});

after(async () => {
  if (root) {
    await root.query('DELETE FROM Appointment WHERE Notes = ?', [probeNote]);
    await root.query(`UPDATE ServiceCost sc
      JOIN Service s ON s.ServiceID = sc.ServiceID
      SET sc.CostAmount = 22.00
      WHERE s.ServiceName = 'Haircut' AND sc.EffectiveTo IS NULL`);
    await root.end();
  }
});

test('locations keep an explicit region in more than one region', async () => {
  const [rows] = await root.query(`SELECT SalonName AS salonName, Region AS region
    FROM Location WHERE SalonName IN ('Hair Fix Salon', 'Hair Fix Atlanta', 'Hair Fix Chicago')
    ORDER BY SalonName`);
  const byName = Object.fromEntries(rows.map(row => [row.salonName, row.region]));
  assert.equal(byName['Hair Fix Salon'], 'Northeast');
  assert.equal(byName['Hair Fix Atlanta'], 'Southeast');
  assert.equal(byName['Hair Fix Chicago'], 'Midwest');
  const [[distinct]] = await root.query('SELECT COUNT(DISTINCT Region) AS n FROM Location');
  assert.ok(Number(distinct.n) > 1);
});

test('booked cost uses the service cost effective at the appointment start', async () => {
  const [[past]] = await root.query(`SELECT fn_ServiceCostAsOf(ServiceID, '2026-10-20 10:00:00') AS cost
    FROM Service WHERE ServiceName = 'Haircut'`);
  const [[later]] = await root.query(`SELECT fn_ServiceCostAsOf(ServiceID, '2026-11-01 00:00:00') AS cost
    FROM Service WHERE ServiceName = 'Haircut'`);
  assert.equal(Number(past.cost), 18);
  assert.equal(Number(later.cost), 22);
  const [completed] = await root.query(`SELECT BookedCost AS bookedCost FROM Appointment
    WHERE Notes = 'Completed sample appointment'`);
  assert.equal(completed.length, 1);
  assert.equal(Number(completed[0].bookedCost), 18);
});

test('a later service cost does not rewrite historical booked cost', async () => {
  const [completed] = await root.query(`SELECT BookedCost AS bookedCost FROM Appointment
    WHERE Notes = 'Completed sample appointment'`);
  assert.equal(Number(completed[0].bookedCost), 18);
  try {
    const [updated] = await root.query(`UPDATE ServiceCost sc
      JOIN Service s ON s.ServiceID = sc.ServiceID
      SET sc.CostAmount = 30.00
      WHERE s.ServiceName = 'Haircut' AND sc.EffectiveTo IS NULL`);
    assert.equal(updated.affectedRows, 1);
    const [during] = await root.query(`SELECT BookedCost AS bookedCost FROM Appointment
      WHERE Notes = 'Completed sample appointment'`);
    assert.equal(Number(during[0].bookedCost), 18);
    const [[current]] = await root.query(`SELECT fn_ServiceCostAsOf(ServiceID, '2098-01-01') AS cost
      FROM Service WHERE ServiceName = 'Haircut'`);
    assert.equal(Number(current.cost), 30);
  } finally {
    await root.query(`UPDATE ServiceCost sc
      JOIN Service s ON s.ServiceID = sc.ServiceID
      SET sc.CostAmount = 22.00
      WHERE s.ServiceName = 'Haircut' AND sc.EffectiveTo IS NULL`);
  }
});

test('an insert without booked cost snapshots the effective cost', async () => {
  const [[status]] = await root.query("SELECT StatusID AS statusId FROM AppointmentStatus WHERE StatusName = 'Scheduled'");
  const [[service]] = await root.query("SELECT ServiceID AS serviceId FROM Service WHERE ServiceName = 'Haircut'");
  await root.query(`INSERT INTO Appointment (
      CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime,
      BookedPrice, BookedDurationMinutes, StatusID, Notes)
    VALUES (1, 1, ?, 1, '2098-06-15 10:00:00', '2098-06-15 10:45:00', 45.00, 45, ?, ?)`,
    [service.serviceId, status.statusId, probeNote]);
  const [rows] = await root.query('SELECT BookedCost AS bookedCost FROM Appointment WHERE Notes = ?', [probeNote]);
  assert.equal(rows.length, 1);
  assert.equal(Number(rows[0].bookedCost), 22);
});

test('seeded appointments match the region profit rules', async () => {
  const [rows] = await root.query(`SELECT l.Region AS region, YEAR(a.StartDateTime) AS yearNumber,
      QUARTER(a.StartDateTime) AS quarterNumber,
      SUM(COALESCE(pay.netRevenue, 0)) AS netRevenue,
      SUM(CASE WHEN st.StatusName = 'Completed' THEN a.BookedCost ELSE 0 END) AS recognizedCost
    FROM Appointment a
    JOIN Location l ON l.LocationID = a.LocationID
    JOIN AppointmentStatus st ON st.StatusID = a.StatusID
    LEFT JOIN (
      SELECT AppointmentID,
        SUM(CASE WHEN PaymentStatus = 'Succeeded' AND TransactionType = 'Charge' THEN Amount
                 WHEN PaymentStatus = 'Succeeded' AND TransactionType = 'Refund' THEN -Amount
                 ELSE 0 END) AS netRevenue
      FROM PaymentTransaction
      GROUP BY AppointmentID
    ) pay ON pay.AppointmentID = a.AppointmentID
    WHERE a.Notes IN (${knownNotes.map(() => '?').join(', ')})
    GROUP BY l.Region, YEAR(a.StartDateTime), QUARTER(a.StartDateTime)
    ORDER BY l.Region, yearNumber, quarterNumber`, knownNotes);
  const key = row => `${row.region} ${row.yearNumber} Q${row.quarterNumber}`;
  const actual = Object.fromEntries(rows.map(row => [key(row), {
    netRevenue: Number(row.netRevenue),
    recognizedCost: Number(row.recognizedCost),
    profit: Number(row.netRevenue) - Number(row.recognizedCost)
  }]));
  assert.deepEqual(actual, {
    'Midwest 2026 Q4': { netRevenue: 25, recognizedCost: 0, profit: 25 },
    'Northeast 2026 Q4': { netRevenue: 45, recognizedCost: 18, profit: 27 },
    'Southeast 2026 Q3': { netRevenue: 95, recognizedCost: 63, profit: 32 }
  });
});

test('booking procedure stores the effective service cost', async () => {
  const [[routine]] = await root.query(`SELECT ROUTINE_DEFINITION AS body
    FROM information_schema.ROUTINES
    WHERE ROUTINE_SCHEMA = 'hair_fix_salon' AND ROUTINE_NAME = 'sp_BookAppointment'`);
  assert.match(routine.body, /fn_ServiceCostAsOf/);
  assert.match(routine.body, /BookedCost/);
});
