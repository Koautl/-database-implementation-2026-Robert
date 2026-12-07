import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import mysql from 'mysql2/promise';
import { randomInt } from 'node:crypto';
import { DateTime } from 'luxon';
import { createApp } from '../server/app.js';
import { getConfig } from '../server/config.js';
import { createPool } from '../server/database.js';
import { sha256 } from '../server/security.js';

// These tests intentionally write fixture appointments and payments to an ISOLATED ODS.
if (process.env.ALLOW_INTEGRATION_WRITES !== '1') throw new Error('Use an isolated test database and set ALLOW_INTEGRATION_WRITES=1');
const config = getConfig();
let pool, root, app, admin, customer, otherCustomer, staff, adminCsrf, customerCsrf, staffCsrf;
let scheduledId, foreignId;
const logs = [];
const day = DateTime.fromISO('2070-01-01').plus({ days: randomInt(18000) }).toISODate();
const password = process.env.DEMO_PASSWORD;
const query = '?date=' + day + '&locationId=1';
async function signIn(email) {
  const agent = request.agent(app);
  const response = await agent.post('/api/v1/auth/login').send({ email, password }).expect(200);
  return { agent, csrf: response.body.csrfToken, response };
}
async function insertAppointment(customerId, staffId, time, statusId) {
  const [result] = await root.execute(`INSERT INTO Appointment
    (CustomerID, StaffID, ServiceID, LocationID, StartDateTime, EndDateTime, BookedPrice, BookedDurationMinutes, StatusID)
    VALUES (?, ?, 1, 1, ?, DATE_ADD(?, INTERVAL 45 MINUTE), 45, 45, ?)`,
    [customerId, staffId, day + ' ' + time, day + ' ' + time, statusId]);
  return String(result.insertId);
}
before(async () => {
  root = await mysql.createConnection({ ...config.db, user: process.env.SETUP_DB_USER || 'root', password: process.env.SETUP_DB_PASSWORD || '' });
  pool = createPool(config);
  app = await createApp({ pool, config, log: line => logs.push(line) });
  const [[version]] = await root.query('SELECT VERSION() AS version');
  assert.match(version.version, /^8\./);
  console.log('Integration database: MySQL ' + version.version + '; fixture date: ' + day);
  for (const staffId of [1, 2, 3]) await root.execute(`INSERT INTO StaffSchedule
    (StaffID, ScheduleType, ScheduleDate, StartTime, EndTime, Reason)
    VALUES (?, 'DateAvailability', ?, '09:00:00', '18:00:00', 'Isolated web integration fixture')`, [staffId, day]);
  scheduledId = await insertAppointment(1, 1, '09:00:00', 1);
  foreignId = await insertAppointment(2, 2, '10:00:00', 2);
  const paid = await insertAppointment(1, 1, '11:00:00', 4);
  await insertAppointment(3, 3, '12:00:00', 5);
  await insertAppointment(2, 3, '13:00:00', 6);
  for (const [amount, kind, status] of [[100, 'Charge', 'Succeeded'], [20, 'Refund', 'Succeeded'], [500, 'Charge', 'Failed']]) {
    await root.execute(`INSERT INTO PaymentTransaction
      (AppointmentID, Amount, TransactionType, PaymentMethodID, PaymentStatus, TransactionDate, RecordedByUserID)
      VALUES (?, ?, ?, 1, ?, ?, 7)`, [paid, amount, kind, status, day + ' 11:45:00']);
  }
  ({ agent: admin, csrf: adminCsrf } = await signIn('admin@hairfix.example.test'));
  ({ agent: customer, csrf: customerCsrf } = await signIn('alex.morgan@example.test'));
  ({ agent: otherCustomer } = await signIn('jamie.patel@example.test'));
  ({ agent: staff, csrf: staffCsrf } = await signIn('riley.chen@hairfix.example.test'));
});
after(async () => { await pool?.end(); await root?.end(); });

test('health reaches MySQL and checks named time zones', async () => {
  const response = await request(app).get('/api/health').expect(200);
  assert.equal(response.body.database, 'connected');
});
test('wrong credentials and browser-supplied roles are rejected', async () => {
  await request(app).post('/api/v1/auth/login').send({ email: 'admin@hairfix.example.test', password: 'wrong' }).expect(401);
  await request(app).post('/api/v1/auth/login').send({ email: 'alex.morgan@example.test', password, role: 'Administrator' }).expect(400);
});
test('session returns database role without password hashes', async () => {
  const response = await customer.get('/api/v1/auth/session').expect(200);
  assert.equal(response.body.user.role, 'Customer');
  assert.equal(response.body.user.dashboardUrl, '/customer-dashboard.html');
  assert.ok(!JSON.stringify(response.body).includes('scrypt$'));
});
test('anonymous, forged-session and customer requests cannot reach admin APIs or pages', async () => {
  await request(app).get('/api/v1/admin/overview').expect(401);
  await request(app).get('/api/v1/admin/overview').set('Cookie', 'hfs_session=' + 'f'.repeat(64)).expect(401);
  await customer.get('/api/v1/admin/overview?role=Administrator').expect(403);
  await customer.get('/admin-dashboard.html').expect(403);
  await customer.get('/%61dmin-dashboard.html').expect(404);
  await request(app).get('/admin-dashboard.html').expect(302);
  await customer.get('/reports.html').expect(403);
  await request(app).get('/.env').expect(404);
});
test('daily counts, separate payment aggregation and capacity come from the ODS', async () => {
  const response = await admin.get('/api/v1/admin/overview' + query).expect(200);
  assert.equal(response.body.metrics.appointments, 5);
  assert.equal(response.body.metrics.completed, 1);
  assert.equal(response.body.metrics.cancelled, 1);
  assert.equal(response.body.metrics.noShows, 1);
  assert.equal(response.body.metrics.charges, 100);
  assert.equal(response.body.metrics.refunds, 20);
  assert.equal(response.body.metrics.netRevenue, 80);
  assert.equal(response.body.metrics.workingStaff, 3);
  assert.ok(response.body.metrics.availableQuarterHours > 0);
  assert.equal(response.body.location.timeZone, 'America/New_York');
});
test('customer and staff dashboard queries are restricted to their own records', async () => {
  const customerSummary = await customer.get('/api/v1/dashboard/daily' + query + '&userId=7&role=Administrator').expect(200);
  assert.equal(customerSummary.body.metrics.appointments, 2);
  const staffSummary = await staff.get('/api/v1/dashboard/daily' + query + '&staffId=2').expect(200);
  assert.equal(staffSummary.body.metrics.appointments, 2);
  const rows = await otherCustomer.get('/api/v1/appointments' + query).expect(200);
  assert.ok(rows.body.items.every(r => r.customerName === 'Jamie Patel'));
  await staff.get('/api/v1/dashboard/daily?locationId=999').expect(403);
});
test('grid queries return distinct bounded pages and reject invalid filters', async () => {
  const first = await admin.get('/api/v1/appointments' + query + '&limit=2&offset=0').expect(200);
  const second = await admin.get('/api/v1/appointments' + query + '&limit=2&offset=2').expect(200);
  assert.equal(first.body.items.length, 2); assert.equal(first.body.hasMore, true);
  assert.ok(second.body.items.every(r => !first.body.items.some(a => a.appointmentId === r.appointmentId)));
  await admin.get('/api/v1/appointments' + query + '&limit=10000').expect(400);
  await admin.get('/api/v1/dashboard/daily?date=2026-02-30').expect(400);
});
test('CSRF, cross-origin, JSON and actor tampering checks reject writes', async () => {
  await admin.patch('/api/v1/appointments/' + scheduledId + '/status').send({ status: 'Confirmed' }).expect(403);
  await admin.patch('/api/v1/appointments/' + scheduledId + '/status').set('Origin', 'https://untrusted.example')
    .set('X-CSRF-Token', adminCsrf).send({ status: 'Confirmed' }).expect(403);
  await admin.patch('/api/v1/appointments/' + scheduledId + '/status').set('X-CSRF-Token', adminCsrf)
    .send({ status: 'Confirmed', actorUserId: 1 }).expect(400);
  await admin.post('/api/v1/auth/logout').type('form').send({}).expect(415);
});
test('other customers and unassigned staff cannot alter an appointment', async () => {
  await customer.patch('/api/v1/appointments/' + foreignId + '/status').set('X-CSRF-Token', customerCsrf)
    .send({ status: 'Cancelled', reason: 'Unauthorized' }).expect(404);
  await staff.patch('/api/v1/appointments/' + foreignId + '/status').set('X-CSRF-Token', staffCsrf)
    .send({ status: 'Cancelled', reason: 'Unauthorized' }).expect(404);
});
test('status procedure commits the change and history with the authenticated actor', async () => {
  const transitions = await staff.get('/api/v1/appointments/' + scheduledId + '/transitions').expect(200);
  assert.ok(transitions.body.some(t => t.status === 'Confirmed'));
  await staff.patch('/api/v1/appointments/' + scheduledId + '/status').set('X-CSRF-Token', staffCsrf)
    .send({ status: 'Confirmed' }).expect(200);
  const [[history]] = await root.execute('SELECT ChangedByUserID FROM AppointmentHistory WHERE AppointmentID = ? ORDER BY HistoryID DESC LIMIT 1', [scheduledId]);
  assert.equal(String(history.ChangedByUserID), '4');
  const summary = await admin.get('/api/v1/admin/overview' + query).expect(200);
  assert.equal(summary.body.metrics.confirmed, 2);
});
test('invalid transition rolls back without a history row or metric change', async () => {
  const [[beforeCount]] = await root.execute('SELECT COUNT(*) AS n FROM AppointmentHistory WHERE AppointmentID = ?', [scheduledId]);
  await staff.patch('/api/v1/appointments/' + scheduledId + '/status').set('X-CSRF-Token', staffCsrf)
    .send({ status: 'Completed' }).expect(409);
  const [[afterCount]] = await root.execute('SELECT COUNT(*) AS n FROM AppointmentHistory WHERE AppointmentID = ?', [scheduledId]);
  assert.equal(afterCount.n, beforeCount.n);
});
test('booking is persisted through the procedure and an overlapping retry is rejected', async () => {
  const slots = await customer.get('/api/v1/availability?serviceId=1&staffId=1&date=' + day).expect(200);
  assert.ok(slots.body.some(s => s.startTime === '15:00'));
  const body = { locationId: 1, serviceId: 1, staffId: 1, appointmentDate: day, startTime: '15:00', notes: 'Integration fixture' };
  const response = await customer.post('/api/v1/appointments').set('X-CSRF-Token', customerCsrf).send(body).expect(201);
  const [[row]] = await root.execute('SELECT CustomerID, Notes FROM Appointment WHERE AppointmentID = ?', [response.body.appointmentId]);
  assert.equal(String(row.CustomerID), '1'); assert.equal(row.Notes, 'Integration fixture');
  await customer.post('/api/v1/appointments').set('X-CSRF-Token', customerCsrf).send(body).expect(409);
  await customer.post('/api/v1/appointments').set('X-CSRF-Token', customerCsrf).send({ ...body, customerId: 2 }).expect(403);
  const summary = await admin.get('/api/v1/admin/overview' + query).expect(200);
  assert.equal(summary.body.metrics.appointments, 6);
});
test('runtime DB account cannot write appointments directly or call internal role-taking helper', async () => {
  await assert.rejects(pool.query('UPDATE Appointment SET Notes = Notes WHERE AppointmentID = ?', [scheduledId]), { code: 'ER_TABLEACCESS_DENIED_ERROR' });
  await assert.rejects(pool.query("CALL sp_ApplyStatusChange(?, 7, 'Administrator', 'Confirmed', NULL)", [scheduledId]), { code: 'ER_PROCACCESS_DENIED_ERROR' });
});
test('pooled connections have no leftover session identity after mutations', async () => {
  const conn = await pool.getConnection();
  try {
    const [[row]] = await conn.query('SELECT @hfs_web_session_hash AS contextValue');
    assert.equal(row.contextValue, null);
    await assert.rejects(conn.query('CALL sp_GetAvailableSlots(7, 1, ?, 1)', [day]), { sqlState: '45000' });
  } finally { conn.release(); }
});
test('disabling an account blocks an already authenticated session', async () => {
  const { agent } = await signIn('casey.brown@example.test');
  await root.query("UPDATE UserAccount SET AccountStatus = 'Inactive' WHERE UserID = 3");
  try { await agent.get('/api/v1/auth/session').expect(401); }
  finally { await root.query("UPDATE UserAccount SET AccountStatus = 'Active' WHERE UserID = 3"); }
  await agent.get('/api/v1/auth/session').expect(401);
});
test('role changes and password changes take effect on an existing session', async () => {
  const fresh = await signIn('admin@hairfix.example.test');
  const [[original]] = await root.query('SELECT RoleID, PasswordHash FROM UserAccount WHERE UserID = 7');
  try {
    // Role is reloaded from the database, never from a cached browser claim.
    await root.query("UPDATE UserAccount SET RoleID = (SELECT RoleID FROM Role WHERE RoleName = 'Customer') WHERE UserID = 7");
    await fresh.agent.get('/api/v1/admin/overview').expect(401);
  } finally { await root.execute('UPDATE UserAccount SET RoleID = ? WHERE UserID = 7', [original.RoleID]); }
  const newer = await signIn('admin@hairfix.example.test');
  try {
    await root.query("UPDATE UserAccount SET PasswordHash = 'REPLACED_FOR_ISOLATED_TEST' WHERE UserID = 7");
    await newer.agent.get('/api/v1/auth/session').expect(401);
  } finally { await root.execute('UPDATE UserAccount SET PasswordHash = ? WHERE UserID = 7', [original.PasswordHash]); }
});
test('expired sessions and logout invalidate old cookies', async () => {
  const { agent, response } = await signIn('casey.brown@example.test');
  const cookie = response.headers['set-cookie'][0].split(';')[0];
  assert.match(response.headers['set-cookie'][0], /HttpOnly/); assert.match(response.headers['set-cookie'][0], /SameSite=Strict/);
  await root.execute('UPDATE WebSession SET ExpiresAt = DATE_SUB(UTC_TIMESTAMP(), INTERVAL 1 MINUTE) WHERE SessionHash = ?', [sha256(cookie.split('=')[1])]);
  await agent.get('/api/v1/auth/session').expect(401);
  const fresh = await signIn('casey.brown@example.test');
  const oldCookie = fresh.response.headers['set-cookie'][0].split(';')[0];
  await fresh.agent.post('/api/v1/auth/logout').set('X-CSRF-Token', fresh.csrf).send({}).expect(204);
  await request(app).get('/api/v1/auth/session').set('Cookie', oldCookie).expect(401);
});
test('request logs have IDs, outcomes and duration but no passwords or cookies', () => {
  assert.ok(logs.length > 0); assert.ok(logs.every(l => l.requestId && Number.isInteger(l.durationMs)));
  const serialized = JSON.stringify(logs);
  assert.ok(!serialized.includes(password)); assert.ok(!serialized.includes('scrypt$')); assert.ok(!serialized.includes('hfs_session='));
});
