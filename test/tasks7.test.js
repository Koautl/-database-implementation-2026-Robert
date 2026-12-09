import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import mysql from 'mysql2/promise';
import { randomInt } from 'node:crypto';
import { DateTime } from 'luxon';
import { createApp } from '../server/app.js';
import { getConfig } from '../server/config.js';
import { createPool } from '../server/database.js';

if (process.env.ALLOW_INTEGRATION_WRITES !== '1') throw new Error('Use an isolated test database and set ALLOW_INTEGRATION_WRITES=1');
const config = getConfig();
const day = DateTime.fromISO('2091-01-01').plus({ days: randomInt(2000) }).toISODate();
const secretHash = 'scrypt$temporal-task7-secret-not-a-password';
let pool, root, app, admin, customer, staff, scheduledStatusId;
let appointmentId, otherAppointmentId, adminUserId;

async function signIn(email) {
  const agent = request.agent(app);
  const response = await agent.post('/api/v1/auth/login').send({ email, password: process.env.DEMO_PASSWORD }).expect(200);
  return { agent, csrf: response.body.csrfToken, user: response.body.user };
}
async function rejects(work) {
  await assert.rejects(work, (error) => error && (error.code === 'ER_SIGNAL_EXCEPTION' || error.sqlState === '45000'));
}

before(async () => {
  root = await mysql.createConnection({ ...config.db, user: process.env.SETUP_DB_USER || 'root', password: process.env.SETUP_DB_PASSWORD || '', dateStrings: true, multipleStatements: false });
  const [[version]] = await root.query("SELECT COUNT(*) AS n FROM information_schema.tables WHERE TABLE_SCHEMA = 'hair_fix_salon' AND TABLE_NAME = 'AppointmentVersion'");
  if (!Number(version.n)) throw new Error('AppointmentVersion is missing. Run npm run setup:web before the Task 7 tests.');
  pool = createPool(config);
  app = await createApp({ pool, config, log: () => {} });
  const [[status]] = await root.execute("SELECT StatusID FROM AppointmentStatus WHERE StatusName = 'Scheduled'");
  scheduledStatusId = status.StatusID;
  const [appointment] = await root.execute(`INSERT INTO Appointment (CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, Notes)
    VALUES (1, 1, 1, 1, ?, DATE_ADD(?, INTERVAL 45 MINUTE), 45.00, 45, ?, 'Task 7 original')`, [day + ' 09:00:00', day + ' 09:00:00', scheduledStatusId]);
  appointmentId = String(appointment.insertId);
  const [location] = await root.execute(`INSERT INTO Location (SalonName, AddressLine1, City, StateCode, Region, PostalCode, Phone, TimeZone)
    VALUES ('Task 7 other salon', '9 Audit Street', 'Newark', 'NJ', 'Northeast', '07102', '555-0199', 'America/New_York')`);
  const [other] = await root.execute(`INSERT INTO Appointment (CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID, Notes)
    VALUES (1, 1, 1, ?, ?, DATE_ADD(?, INTERVAL 45 MINUTE), 45.00, 45, ?, 'Other location')`, [location.insertId, day + ' 15:00:00', day + ' 15:00:00', scheduledStatusId]);
  otherAppointmentId = String(other.insertId);
  await root.execute(`INSERT INTO UserAccount (Email, PasswordHash, FirstName, LastName, RoleID, AccountStatus)
    SELECT 'temporal-audit-hidden@example.test', ?, 'Hidden', 'Hash', RoleID, 'Inactive' FROM Role WHERE RoleName = 'Customer'
    AND NOT EXISTS (SELECT 1 FROM UserAccount WHERE Email = 'temporal-audit-hidden@example.test')`, [secretHash]);
  await root.execute("UPDATE UserAccount SET PasswordHash = ? WHERE Email = 'temporal-audit-hidden@example.test'", [secretHash]);
  admin = await signIn('admin@hairfix.example.test');
  customer = await signIn('alex.morgan@example.test');
  staff = await signIn('riley.chen@hairfix.example.test');
  adminUserId = admin.user.userId;
});
after(async () => { await pool?.end(); await root?.end(); });

test('direct insert, multi-field update, and direct delete capture closed validity periods', async () => {
  const [inserted] = await root.execute('SELECT VersionID, ValidFrom, ValidTo, ChangeType, ChangedByUserID, ChangedByLogin FROM AppointmentVersion WHERE AppointmentID = ? ORDER BY VersionID', [appointmentId]);
  assert.equal(inserted.length, 1);
  assert.equal(inserted[0].ChangeType, 'INSERT');
  assert.equal(inserted[0].ValidTo, null);
  assert.equal(inserted[0].ChangedByLogin, 'root');
  await root.execute('UPDATE Appointment SET Notes = ?, BookedPrice = 55.00 WHERE AppointmentID = ?', ['Task 7 revised', appointmentId]);
  const [updated] = await root.execute('SELECT VersionID, ValidFrom, ValidTo, ChangeType, Notes, BookedPrice FROM AppointmentVersion WHERE AppointmentID = ? ORDER BY VersionID', [appointmentId]);
  assert.equal(updated.length, 2);
  assert.equal(updated[0].ValidTo, updated[1].ValidFrom);
  assert.equal(updated[1].ChangeType, 'UPDATE');
  assert.equal(updated[1].ValidTo, null);
  assert.equal(updated[1].Notes, 'Task 7 revised');
  assert.equal(Number(updated[1].BookedPrice), 55);
  const attributes = (await admin.agent.get('/api/v1/audit?entityType=Appointment&entityId=' + appointmentId + '&action=UPDATE').expect(200)).body;
  const names = attributes.items.map(row => row.attributeName).sort();
  assert.ok(names.includes('Notes'));
  assert.ok(names.includes('BookedPrice'));
  assert.equal(new Set(attributes.items.map(row => row.versionId)).size, 1);
  const note = attributes.items.find(row => row.attributeName === 'Notes');
  assert.equal(note.oldValue, 'Task 7 original');
  assert.equal(note.newValue, 'Task 7 revised');
  const disposable = await root.execute(`INSERT INTO Appointment (CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID)
    VALUES (1, 1, 1, 1, ?, DATE_ADD(?, INTERVAL 30 MINUTE), 25.00, 30, ?)`, [day + ' 18:00:00', day + ' 18:00:00', scheduledStatusId]);
  const deletedId = disposable[0].insertId;
  await root.execute('DELETE FROM Appointment WHERE AppointmentID = ?', [deletedId]);
  const [removed] = await root.execute("SELECT ChangeType, ValidFrom, ValidTo FROM AppointmentVersion WHERE AppointmentID = ? AND ChangeType = 'DELETE'", [deletedId]);
  assert.equal(removed.length, 1);
  assert.equal(removed[0].ValidFrom, removed[0].ValidTo);
  const [[open]] = await root.execute('SELECT COUNT(*) AS n FROM AppointmentVersion WHERE AppointmentID = ? AND ValidTo IS NULL', [deletedId]);
  assert.equal(Number(open.n), 0);
});

test('version rows reject business edits, deletes, and unflagged validity closes', async () => {
  const [[row]] = await root.execute('SELECT VersionID FROM AppointmentVersion WHERE AppointmentID = ? AND ValidTo IS NULL', [appointmentId]);
  await rejects(root.execute('UPDATE AppointmentVersion SET Notes = ? WHERE VersionID = ?', ['forged', row.VersionID]));
  await rejects(root.execute('DELETE FROM AppointmentVersion WHERE VersionID = ?', [row.VersionID]));
  await rejects(root.execute('UPDATE AppointmentVersion SET ValidTo = UTC_TIMESTAMP(6) WHERE VersionID = ?', [row.VersionID]));
  await root.query('SET @hfs_temporal_write = 1');
  try {
    await rejects(root.execute('UPDATE AppointmentVersion SET BookedPrice = 1 WHERE VersionID = ?', [row.VersionID]));
  } finally { await root.query('SET @hfs_temporal_write = NULL'); }
  const [[still]] = await root.execute('SELECT Notes FROM AppointmentVersion WHERE VersionID = ?', [row.VersionID]);
  assert.equal(still.Notes, 'Task 7 revised');
});

test('a procedure change records the signed-in actor and the audit screen pages that history', async () => {
  await admin.agent.patch('/api/v1/appointments/' + appointmentId + '/status').set('X-CSRF-Token', admin.csrf)
    .send({ status: 'Confirmed' }).expect(200);
  const [[actor]] = await root.execute('SELECT ChangedByUserID, ChangedByLogin FROM AppointmentVersion WHERE AppointmentID = ? AND ValidTo IS NULL', [appointmentId]);
  assert.equal(String(actor.ChangedByUserID), String(adminUserId));
  assert.equal(actor.ChangedByLogin, 'hfs_web');
  const first = (await admin.agent.get('/api/v1/audit?entityType=Appointment&limit=1&offset=0').expect(200)).body;
  const second = (await admin.agent.get('/api/v1/audit?entityType=Appointment&limit=1&offset=1').expect(200)).body;
  assert.equal(first.limit, 1); assert.equal(first.offset, 0); assert.equal(first.items.length, 1);
  assert.equal(second.offset, 1); assert.equal(second.items.length, 1);
  assert.notDeepEqual(first.items[0], second.items[0]);
  assert.equal(first.hasMore, true);
  await admin.agent.get('/api/v1/audit?limit=101').expect(400);
});

test('customers are rejected, staff stay in their salon, and password hashes stay hidden', async () => {
  await request(app).get('/api/v1/audit').expect(401);
  await customer.agent.get('/api/v1/audit?role=Administrator').expect(403);
  await customer.agent.get('/api/v1/audit').expect(403);
  await admin.agent.get('/api/v1/audit?role=Administrator').expect(400);
  await customer.agent.get('/audit.html').expect(403);
  await request(app).get('/audit.html').expect(302);
  const own = (await staff.agent.get('/api/v1/audit?entityType=Appointment&entityId=' + appointmentId).expect(200)).body;
  assert.ok(own.totalCount > 0);
  const foreign = (await staff.agent.get('/api/v1/audit?entityType=Appointment&entityId=' + otherAppointmentId).expect(200)).body;
  assert.equal(foreign.totalCount, 0);
  const visible = (await admin.agent.get('/api/v1/audit?entityType=Appointment&entityId=' + otherAppointmentId).expect(200)).body;
  assert.ok(visible.totalCount > 0);
  await staff.agent.get('/api/v1/audit?locationId=99').expect(400);
  const [[hiddenUser]] = await root.execute("SELECT UserID FROM UserAccount WHERE Email = 'temporal-audit-hidden@example.test'");
  const hidden = (await admin.agent.get('/api/v1/audit?entityType=UserAccount&entityId=' + hiddenUser.UserID + '&attribute=PasswordHash').expect(200)).body;
  assert.ok(hidden.items.length > 0);
  assert.ok(hidden.items.every(row => row.oldValue === '(hidden)' && row.newValue === '(hidden)'));
  assert.equal(JSON.stringify(hidden).includes(secretHash), false);
  const [[stored]] = await root.execute('SELECT PasswordHash FROM UserAccountVersion WHERE UserID = ? ORDER BY VersionID DESC LIMIT 1', [hiddenUser.UserID]);
  assert.equal(stored.PasswordHash, secretHash);
});
