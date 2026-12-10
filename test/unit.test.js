import test from 'node:test';
import assert from 'node:assert/strict';
import { hashPassword, verifyPassword, cookieToken, sameToken } from '../server/security.js';
import { date, id, page, rejectIdentityFields, startDateTime } from '../server/validation.js';
import { getConfig } from '../server/config.js';
import { validateScreen } from '../server/metadata.js';
import { auditQuery } from '../server/audit.js';

test('password hashes use unique salts and verify only the correct password', async () => {
  const password = 'Unit-Test-Password-2026';
  const a = await hashPassword(password), b = await hashPassword(password);
  assert.notEqual(a, b); assert.ok(await verifyPassword(password, a));
  assert.equal(await verifyPassword('not-the-password', a), false);
  assert.equal(await verifyPassword(password, 'TEST_HASH_NOT_FOR_AUTHENTICATION_001'), false);
  assert.equal(await verifyPassword(password, 'scrypt$999999999$8$1$x$x'), false);
});
test('session cookie parser and CSRF comparison reject malformed tokens', () => {
  const token = 'a'.repeat(64);
  assert.equal(cookieToken({ headers: { cookie: 'other=1; hfs_session=' + token } }), token);
  assert.equal(cookieToken({ headers: { cookie: 'hfs_session=admin' } }), null);
  assert.equal(sameToken(token, token), true); assert.equal(sameToken(token, 'b'.repeat(64)), false);
});
test('dates and IDs reject malformed and impossible input', () => {
  assert.equal(date('2028-02-29'), '2028-02-29');
  for (const value of ['2026-02-29', '2026-13-01', 'today', ['2026-01-01']]) assert.throws(() => date(value));
  for (const value of [0, -1, '1 OR 1=1', '1.5', undefined]) assert.throws(() => id(value));
});
test('pagination is bounded and cannot inject SQL', () => {
  assert.deepEqual(page({}), { limit: 25, offset: 0 });
  for (const query of [{ limit: 101 }, { offset: -1 }, { offset: '0; DROP TABLE' }]) assert.throws(() => page(query));
});
test('browser identity fields are rejected', () => {
  for (const key of ['role', 'roleId', 'userId', 'actorId', 'actorUserId', 'changedByUserId']) {
    assert.throws(() => rejectIdentityFields({ [key]: 'admin' }));
  }
  assert.doesNotThrow(() => rejectIdentityFields({ status: 'Confirmed' }));
});
test('booking preserves salon wall time and rejects ambiguous DST times', () => {
  assert.equal(startDateTime('2026-12-15', '10:00', 'America/New_York'), '2026-12-15 10:00:00');
  assert.throws(() => startDateTime('2026-03-08', '02:30', 'America/New_York'));
  assert.throws(() => startDateTime('2026-11-01', '01:30', 'America/New_York'));
});
test('configuration refuses a root runtime login and production HTTP', () => {
  const env = { DB_PASSWORD: 'test-local-password', APP_ORIGIN: 'http://localhost:3000' };
  assert.equal(getConfig(env).db.user, 'hfs_web');
  assert.throws(() => getConfig({ ...env, DB_USER: 'root' }));
  assert.throws(() => getConfig({ ...env, NODE_ENV: 'production' }));
  assert.throws(() => getConfig({ ...env, DB_HOST: 'remote.example.test' }));
});
test('metadata validates integer bounds, allowed values, dates and read-only fields', () => {
  const field = { fieldKey: 'quantity', label: 'Quantity', dataType: 'integer', required: true,
    editable: true, minimum: 1, maximum: 3, maxLength: null };
  const screen = { fields: [field] };
  assert.doesNotThrow(() => validateScreen(screen, { quantity: 2 }));
  for (const value of ['', '0', '4', '1.5', {}, ['2']]) assert.throws(() => validateScreen(screen, { quantity: value }));
  assert.throws(() => validateScreen({ fields: [{ ...field, editable: false }] }, { quantity: 2 }));
  assert.throws(() => validateScreen(screen, { quantity: 2, extra: 'forged' }));
  assert.throws(() => validateScreen({ fields: [{ ...field, dataType: 'date', minDate: '2030-01-01' }] }, { quantity: '2029-12-31' }));
  assert.throws(() => validateScreen({ fields: [{ ...field, dataType: 'select', options: [{ value: '2' }] }] }, { quantity: '3' }));
});
test('metadata conditional requirements and malformed patterns fail closed', () => {
  const field = { fieldKey: 'reason', label: 'Reason', dataType: 'text', editable: true, maxLength: 10,
    requiredWhen: { field: 'status', optionFlag: 'requiresReason' } };
  const screen = { fields: [field, { fieldKey: 'status', label: 'Status', editable: true,
    dataType: 'select', maxLength: null, options: [{ value: 'Cancelled', requiresReason: true }] }] };
  assert.throws(() => validateScreen(screen, { status: 'Cancelled', reason: '' }));
  assert.doesNotThrow(() => validateScreen(screen, { status: 'Cancelled', reason: 'Requested' }));
  assert.throws(() => validateScreen({ fields: [{ ...field, pattern: '[' }] }, { reason: 'abc' }), { status: 503 });
});
test('audit filters stay parameterized and reject identity overrides', () => {
  const admin = { role: 'Administrator' };
  const parsed = auditQuery(admin, { entityType: 'Appointment', entityId: '15', from: '2026-12-01', to: '2026-12-08', action: 'UPDATE', attribute: 'Notes', changedBy: '4', limit: '10', offset: '25' });
  assert.equal(parsed.limit, 10); assert.equal(parsed.offset, 25);
  assert.deepEqual(parsed.params, ['Appointment', '15', '2026-12-01 00:00:00', '2026-12-08 00:00:00', 'UPDATE', 'Notes', '4']);
  assert.ok(!parsed.sql.includes('15'));
  const staff = auditQuery({ role: 'Staff', staffLocationId: 3 }, { entityType: 'Service' });
  assert.equal(staff.params.filter(value => value === 3).length, 6);
  assert.throws(() => auditQuery({ role: 'Customer' }, {}), (error) => error.status === 403);
  for (const query of [{ entityType: 'Role' }, { entityId: '1 OR 1=1' }, { locationId: '2' }, { role: 'Administrator' }, { userId: '1' }, { attribute: 'Password Hash' }]) {
    assert.throws(() => auditQuery(admin, query));
  }
});
