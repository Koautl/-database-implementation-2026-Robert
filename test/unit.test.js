import test from 'node:test';
import assert from 'node:assert/strict';
import { hashPassword, verifyPassword, cookieToken, sameToken } from '../server/security.js';
import { date, id, page, rejectIdentityFields, startDateTime } from '../server/validation.js';
import { getConfig } from '../server/config.js';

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
