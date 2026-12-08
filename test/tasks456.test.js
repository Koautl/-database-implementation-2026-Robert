import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import request from 'supertest';
import { createApp } from '../server/app.js';
import { getConfig } from '../server/config.js';
import { createPool } from '../server/database.js';
import { metricLabels } from '../server/drilldown.js';
import { createFixture } from './tasks456-fixture.js';

const config = getConfig();
let pool, app, fixture, root, admin, customer, staff;
async function login(email) {
  const agent = request.agent(app);
  const response = await agent.post('/api/v1/auth/login').send({ email, password: process.env.DEMO_PASSWORD }).expect(200);
  return { agent, csrf: response.body.csrfToken };
}
const url = (metric = 'appointments', extra = '') => `/api/v1/dashboard/drilldown?date=${fixture.day}&locationId=1&metric=${metric}${extra}`;
const booking = () => ({ locationId: '1', serviceId: '1', staffId: '1', appointmentDate: fixture.day, startTime: '16:00', notes: 'Test' });
before(async () => {
  fixture = await createFixture(config); root = fixture.root;
  pool = createPool(config); app = await createApp({ pool, config, log: () => {} });
  admin = await login('admin@hairfix.example.test'); customer = await login('alex.morgan@example.test'); staff = await login('riley.chen@hairfix.example.test');
  console.log(`Tasks 4–6: MySQL ${fixture.version}; fixture date ${fixture.day}; 66 same-day appointments; Node ${process.version}`);
});
after(async () => { await pool?.end(); await root?.end(); });

test('D01 every visible metric reconciles with its complete paged drill-down', async () => {
  const summary = (await admin.agent.get(`/api/v1/dashboard/daily?date=${fixture.day}`).expect(200)).body;
  for (const metric of Object.keys(metricLabels)) {
    let offset = 0, count = 0, sum = 0, result;
    do {
      result = (await admin.agent.get(url(metric, '&limit=25&offset=' + offset)).expect(200)).body;
      assert.ok(result.items.length <= 25); count += result.items.length;
      sum += result.items.reduce((n, row) => n + Number(row.contribution || 0), 0);
      assert.equal(result.value, summary.metrics[metric], metric);
      offset += 25;
    } while (result.hasMore);
    assert.equal(count, result.totalCount, metric);
    assert.equal(result.unit === 'money' ? sum : count, summary.metrics[metric], metric);
  }
  assert.equal(summary.metrics.appointments, 66); assert.equal(summary.metrics.cancelled, 61);
  assert.equal(summary.metrics.charges, 145); assert.equal(summary.metrics.refunds, 30); assert.equal(summary.metrics.netRevenue, 115);
});
test('D02 no-show rows and payment dates are exact, failed payments excluded', async () => {
  const noShow = (await admin.agent.get(url('noShows')).expect(200)).body;
  assert.deepEqual(noShow.items.map(r => String(r.appointmentId)), [fixture.noShowId]);
  const refunds = (await admin.agent.get(url('refunds')).expect(200)).body;
  assert.equal(refunds.totalCount, 2); assert.equal(refunds.value, 30);
  assert.ok(refunds.items.every(r => r.paymentStatus === 'Succeeded' && r.transactionType === 'Refund'));
  assert.equal((await admin.agent.get(url('charges')).expect(200)).body.totalCount, 2);
});
test('D03 customer and staff scopes cannot be overridden; capacity is restricted', async () => {
  await request(app).get(url()).expect(401);
  const own = (await customer.agent.get(url('appointments', '&limit=100&role=Administrator&customerId=2')).expect(200)).body;
  assert.ok(own.items.every(r => r.customerName === 'Alex Morgan'));
  const assigned = (await staff.agent.get(url('appointments', '&limit=100&staffId=2')).expect(200)).body;
  assert.ok(assigned.items.every(r => r.staffName === 'Riley Chen'));
  for (const metric of ['activeStaff','workingStaff','availableQuarterHours']) await customer.agent.get(url(metric)).expect(403);
  await staff.agent.get(`/api/v1/dashboard/drilldown?date=${fixture.day}&locationId=${fixture.emptyLocationId}`).expect(403);
  const empty = (await admin.agent.get(`/api/v1/dashboard/drilldown?date=${fixture.day}&locationId=${fixture.emptyLocationId}`).expect(200)).body;
  assert.equal(empty.totalCount, 0);
});
test('P01 offsets 0, 25, 50 return stable, nonduplicated database pages', async () => {
  const ids = [];
  for (const offset of [0,25,50]) {
    const result = (await admin.agent.get(url('appointments', '&offset=' + offset)).expect(200)).body;
    assert.equal(result.offset, offset); assert.equal(result.limit, 25); assert.equal(result.totalCount, 66);
    ids.push(...result.items.map(r => r.appointmentId));
    console.log(`Page offset ${offset}: ${result.items.length} rows; hasMore=${result.hasMore}`);
  }
  assert.equal(ids.length, 66); assert.equal(new Set(ids).size, 66);
  const again = (await admin.agent.get(url()).expect(200)).body.items;
  assert.deepEqual(again.map(r => r.appointmentId), ids.slice(0,25));
  const descending = (await admin.agent.get(url('appointments', '&sort=desc&limit=100')).expect(200)).body.items;
  assert.deepEqual(descending.map(r => r.appointmentId), ids.toReversed());
});
test('P02 empty final pages, limits, offsets, sorting and metric allowlist', async () => {
  const empty = (await admin.agent.get(url('appointments', '&offset=1000')).expect(200)).body;
  assert.deepEqual(empty.items, []); assert.equal(empty.hasMore, false); assert.equal(empty.totalCount, 66);
  assert.equal((await admin.agent.get(url('appointments', '&limit=100')).expect(200)).body.items.length, 66);
  for (const extra of ['&limit=0','&limit=101','&offset=-1','&offset=1.5','&offset=1000001','&sort=DROP','&limit=1&limit=2']) {
    await admin.agent.get(url('appointments', extra)).expect(400);
  }
  await admin.agent.get(url('not-a-metric')).expect(400);
  await admin.agent.get('/api/v1/dashboard/drilldown?date=2026-02-30').expect(400);
});
test('M01 generated metadata and VALUE choices are role-filtered', async () => {
  await request(app).get('/api/v1/metadata/screens/booking').expect(401);
  await staff.agent.get('/api/v1/metadata/screens/booking').expect(403);
  const c = (await customer.agent.get('/api/v1/metadata/screens/booking?locationId=1&serviceId=1')).body;
  assert.ok(!c.fields.some(f => f.fieldKey === 'customerId'));
  assert.ok(c.fields.find(f => f.fieldKey === 'serviceId').options.some(o => o.value === '1'));
  const a = (await admin.agent.get('/api/v1/metadata/screens/booking').expect(200)).body;
  assert.ok(a.fields.some(f => f.fieldKey === 'customerId' && f.required));
  await customer.agent.get('/api/v1/metadata/screens/appointment-status?appointmentId=' + fixture.foreignId).expect(404);
});
test('M02 database label, required, length and pattern changes take effect immediately', async () => {
  const [[original]] = await root.query("SELECT Label, RequiredFlag, MaxLength, PatternRule FROM INDICATOR WHERE ScreenKey='booking' AND FieldKey='notes'");
  try {
    await root.query("UPDATE INDICATOR SET Label='Visit code', RequiredFlag=1, MaxLength=4, PatternRule='[A-Z]+' WHERE ScreenKey='booking' AND FieldKey='notes'");
    const screen = (await customer.agent.get('/api/v1/metadata/screens/booking').expect(200)).body;
    const field = screen.fields.find(f => f.fieldKey === 'notes');
    assert.equal(field.label, 'Visit code'); assert.equal(field.required, true); assert.equal(field.maxLength, 4);
    for (const notes of ['', 'ABCDE', 'ab']) await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send({ ...booking(), notes }).expect(400);
    const good = await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send({ ...booking(), notes: 'ABCD' }).expect(201);
    const [[saved]] = await root.execute('SELECT Notes FROM Appointment WHERE AppointmentID = ?', [good.body.appointmentId]);
    assert.equal(saved.Notes, 'ABCD');
  } finally { await root.execute("UPDATE INDICATOR SET Label=?, RequiredFlag=?, MaxLength=?, PatternRule=? WHERE ScreenKey='booking' AND FieldKey='notes'", [original.Label, original.RequiredFlag, original.MaxLength, original.PatternRule]); }
});
test('M03 inactive VALUE, hidden/read-only fields, unknown fields and effective dates reject forged data', async () => {
  try {
    await root.query("UPDATE `VALUE` SET ActiveFlag=0 WHERE ScreenKey='booking' AND FieldKey='serviceId' AND ValueKey='1'");
    const screen = (await customer.agent.get('/api/v1/metadata/screens/booking').expect(200)).body;
    assert.ok(!screen.fields.find(f => f.fieldKey === 'serviceId').options.some(o => o.value === '1'));
    await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send(booking()).expect(400);
  } finally { await root.query("UPDATE `VALUE` SET ActiveFlag=1 WHERE ScreenKey='booking' AND FieldKey='serviceId' AND ValueKey='1'"); }
  const [[original]] = await root.query("SELECT VisibleRoles, EditableRoles FROM INDICATOR WHERE ScreenKey='booking' AND FieldKey='notes'");
  try {
    await root.query("UPDATE INDICATOR SET VisibleRoles=JSON_ARRAY('Administrator') WHERE ScreenKey='booking' AND FieldKey='notes'");
    assert.ok(!(await customer.agent.get('/api/v1/metadata/screens/booking')).body.fields.some(f => f.fieldKey === 'notes'));
    await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send(booking()).expect(400);
    await root.execute("UPDATE INDICATOR SET VisibleRoles=?, EditableRoles=JSON_ARRAY() WHERE ScreenKey='booking' AND FieldKey='notes'", [JSON.stringify(original.VisibleRoles)]);
    await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send(booking()).expect(400);
    await root.query("UPDATE INDICATOR SET EffectiveTo='2001-01-01' WHERE ScreenKey='booking' AND FieldKey='notes'");
    assert.ok(!(await customer.agent.get('/api/v1/metadata/screens/booking')).body.fields.some(f => f.fieldKey === 'notes'));
  } finally { await root.execute("UPDATE INDICATOR SET VisibleRoles=?, EditableRoles=?, EffectiveTo=NULL WHERE ScreenKey='booking' AND FieldKey='notes'", [JSON.stringify(original.VisibleRoles), JSON.stringify(original.EditableRoles)]); }
  await customer.agent.post('/api/v1/appointments').set('X-CSRF-Token', customer.csrf).send({ ...booking(), forgedField: 'yes' }).expect(400);
});
test('M04 workflow and VALUE jointly govern actions; required reason enforced on server', async () => {
  const endpoint = '/api/v1/metadata/screens/appointment-status?appointmentId=' + fixture.scheduledId;
  const screen = (await staff.agent.get(endpoint).expect(200)).body;
  assert.ok(screen.fields.find(f => f.fieldKey === 'status').options.some(o => o.value === 'Confirmed'));
  await staff.agent.patch('/api/v1/appointments/' + fixture.scheduledId + '/status').set('X-CSRF-Token', staff.csrf).send({ status: 'Cancelled' }).expect(400);
  try {
    await root.query("UPDATE `VALUE` SET ActiveFlag=0 WHERE ScreenKey='appointment-status' AND FieldKey='status' AND ValueKey='Confirmed'");
    const changed = (await staff.agent.get(endpoint).expect(200)).body;
    assert.ok(!changed.fields.find(f => f.fieldKey === 'status').options.some(o => o.value === 'Confirmed'));
    await staff.agent.patch('/api/v1/appointments/' + fixture.scheduledId + '/status').set('X-CSRF-Token', staff.csrf).send({ status: 'Confirmed' }).expect(409);
  } finally { await root.query("UPDATE `VALUE` SET ActiveFlag=1 WHERE ScreenKey='appointment-status' AND FieldKey='status' AND ValueKey='Confirmed'"); }
  await staff.agent.patch('/api/v1/appointments/' + fixture.scheduledId + '/status').set('X-CSRF-Token', staff.csrf).send({ status: 'Confirmed' }).expect(200);
});
test('M05 runtime database user cannot change metadata; paging indexes exist', async () => {
  await assert.rejects(pool.query("UPDATE INDICATOR SET Label='forged' WHERE ScreenKey='booking'"), { code: 'ER_TABLEACCESS_DENIED_ERROR' });
  const [rows] = await root.query("SELECT DISTINCT INDEX_NAME FROM information_schema.statistics WHERE TABLE_SCHEMA='hair_fix_salon' AND INDEX_NAME LIKE 'idx_Web_%'");
  for (const name of ['idx_Web_LocationStartID','idx_Web_LocationStatusStartID','idx_Web_PaymentStatusDateID','idx_Web_StaffLocationActive']) {
    assert.ok(rows.some(row => row.INDEX_NAME === name), name);
  }
});
