import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';

const origin = process.env.APP_ORIGIN || 'http://localhost:3000';
const password = process.env.DEMO_PASSWORD;
if (!password) throw new Error('Set DEMO_PASSWORD for the initialized demo users');
const browser = await chromium.launch({ headless: true,
  ...(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {}) });
const errors = [];
const context = await browser.newContext({ viewport: { width: 1365, height: 1000 } });
const page = await context.newPage();
page.on('pageerror', error => errors.push(error.message));
await mkdir('test-artifacts', { recursive: true });
async function login(email, destination) {
  await page.goto(origin + '/login.html');
  assert.equal(await page.locator('[name=role]').count(), 0);
  await page.locator('[name=email]').fill(email);
  await page.locator('[name=password]').fill(password);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  await page.waitForURL('**/' + destination);
  await page.locator('[data-dashboard][aria-busy=false]').waitFor();
  assert.equal(await page.locator('[data-page-message]').isVisible(), false);
}
try {
  await page.goto(origin + '/services.html');
  await page.getByRole('heading', { name: 'Haircut', exact: true }).waitFor();
  console.log('PASS: service catalog loads from MySQL');
  await login('admin@hairfix.example.test', 'admin-dashboard.html');
  await page.locator('[name=date]').fill('2026-10-20');
  await page.getByRole('button', { name: 'Refresh', exact: true }).click();
  await page.waitForFunction(() => document.querySelector('[data-metric=appointments]')?.textContent === '1');
  // The seed has a $45 charge and a $25 deposit on this payment date.
  assert.equal(await page.locator('[data-metric=netRevenue]').textContent(), '$70.00');
  await page.screenshot({ path: 'test-artifacts/admin-desktop.png', fullPage: true });
  await page.setViewportSize({ width: 390, height: 844 });
  await page.screenshot({ path: 'test-artifacts/admin-mobile.png', fullPage: true });
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 2));
  await page.setViewportSize({ width: 1365, height: 1000 });
  console.log('PASS: administrator date filter and live revenue; desktop/mobile layout');
  await page.getByRole('button', { name: 'Sign out', exact: true }).click();
  await page.waitForURL('**/login.html');
  assert.equal((await context.request.get(origin + '/api/v1/auth/session')).status(), 401);
  console.log('PASS: browser logout revokes the session');
  await login('riley.chen@hairfix.example.test', 'staff-dashboard.html');
  await page.screenshot({ path: 'test-artifacts/staff-desktop.png', fullPage: true });
  console.log('PASS: staff login and scoped dashboard');
  await page.getByRole('button', { name: 'Sign out', exact: true }).click();
  await page.waitForURL('**/login.html');
  await login('alex.morgan@example.test', 'customer-dashboard.html');
  assert.equal((await context.request.get(origin + '/api/v1/admin/overview?role=Administrator')).status(), 403);
  console.log('PASS: customer login and server rejection of administrator request');
  const bookingDay = process.env.BROWSER_BOOKING_DATE;
  if (bookingDay) {
    if (process.env.ALLOW_INTEGRATION_WRITES !== '1') throw new Error('Booking test requires explicit isolated-database opt-in');
    await page.goto(origin + '/book.html');
    await page.locator('[name=serviceId] option[value="1"]').waitFor({ state: 'attached' });
    await page.locator('[name=serviceId]').selectOption('1');
    await page.locator('[name=staffId] option[value="1"]').waitFor({ state: 'attached' });
    await page.locator('[name=staffId]').selectOption('1');
    await page.locator('[data-metadata-fields][aria-busy=false]').waitFor();
    await page.locator('[name=appointmentDate]').fill(bookingDay);
    await page.locator('[data-metadata-fields][aria-busy=false]').waitFor();
    const slotValue = await page.locator('[name=startTime] option').nth(1).getAttribute('value');
    await page.locator('[name=startTime]').selectOption(slotValue);
    await page.locator('[name=notes]').fill('Created through the browser smoke test');
    await page.getByRole('button', { name: 'Book appointment', exact: true }).click();
    await page.waitForFunction(() => document.querySelector('[data-booking-message]')?.textContent.includes('was saved'));
    const confirmation = await page.locator('[data-booking-message]').textContent();
    await page.screenshot({ path: 'test-artifacts/booking-confirmation.png', fullPage: true });
    const appointmentId = confirmation.match(/Appointment (\d+)/)[1];
    await page.goto(origin + '/customer-dashboard.html');
    await page.locator('[data-dashboard][aria-busy=false]').waitFor();
    await page.locator('[name=date]').fill(bookingDay);
    await page.getByRole('button', { name: 'Refresh', exact: true }).click();
    const action = page.locator('[data-change-status="' + appointmentId + '"]');
    await action.waitFor(); await action.click();
    await page.locator('[data-status-dialog][open]').waitFor();
    await page.locator('[name=status]').selectOption('Cancelled');
    await page.locator('[name=reason]').fill('Browser smoke-test cancellation');
    await page.getByRole('button', { name: 'Save change', exact: true }).click();
    await page.locator('[data-status-dialog][open]').waitFor({ state: 'hidden' });
    await page.waitForFunction(id => document.querySelector('[data-change-status="' + id + '"]')?.closest('tr').textContent.includes('Cancelled'), appointmentId);
    console.log('PASS: browser booking persisted after navigation; cancellation saved and dashboard refreshed');
  }
  await page.screenshot({ path: 'test-artifacts/customer-desktop.png', fullPage: true });
  assert.deepEqual(errors, []);
  console.log('PASS: no uncaught browser JavaScript errors');
} finally { await browser.close(); }
