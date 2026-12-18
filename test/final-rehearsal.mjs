import { sweep, rows } from '../warehouse/etl.js';
import { refreshReporting, reportingPath } from '../reporting/refresh.js';
import { DuckDBInstance } from '@duckdb/node-api';
import { writeFile } from 'node:fs/promises';
import { chromium } from 'playwright';
import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { createApp } from '../server/app.js';
import { getConfig } from '../server/config.js';
import { createPool } from '../server/database.js';
import { createFixture } from '../test/tasks456-fixture.js';

if (process.env.CONFIRM_TEST_DATABASE !== 'hair_fix_salon') throw new Error('Confirm an isolated test ODS before rehearsing');
const config = getConfig(), fixture = await createFixture(config), root = fixture.root;
const pool = createPool(config), app = await createApp({ pool, config, log: () => {} });
const server = await new Promise(resolve => { const instance = app.listen(0, '127.0.0.1', () => resolve(instance)); });
const origin = 'http://127.0.0.1:' + server.address().port; config.origin = origin;
const browser = await chromium.launch({ headless: true,
  ...(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {}) });
const context = await browser.newContext({ viewport: { width: 1365, height: 1000 } });
const page = await context.newPage(), errors = [], requests = [];
page.on('pageerror', error => errors.push(error.message));
page.on('request', req => { if (req.url().includes('/dashboard/drilldown?')) requests.push(new URL(req.url()).searchParams); });
await mkdir('test-artifacts/final-release', { recursive: true });
const ready = () => page.locator('[data-dashboard][aria-busy=false]').waitFor();
const formReady = () => page.locator('[data-metadata-fields][aria-busy=false]').waitFor();
async function signIn(email, destination) {
  await page.goto(origin + '/login.html');
  await page.locator('[name=email]').fill(email); await page.locator('[name=password]').fill(process.env.DEMO_PASSWORD);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  await page.waitForURL('**/' + destination); await ready();
}
async function selectDate(day) {
  await page.locator('[name=date]').fill(day);
  await page.waitForFunction(date => document.querySelector('[data-grid-summary]')?.textContent.includes(date) && document.querySelector('[data-dashboard]')?.getAttribute('aria-busy') === 'false', day);
}
try {
  console.log(`Browser tasks 4–6: MySQL ${fixture.version}; fixture date ${fixture.day}; Node ${process.version}`);
  await signIn('admin@hairfix.example.test', 'admin-dashboard.html');
  await selectDate(fixture.day);
  assert.equal(await page.locator('[data-appointment-rows] tr').count(), 25);
  // Two immediate clicks must produce only one page request.
  await page.evaluate(() => { const button = document.querySelector('[data-next]'); button.click(); button.click(); });
  await ready();
  assert.equal(requests.filter(p => p.get('offset') === '25' && p.get('date') === fixture.day).length, 1);
  assert.match(await page.locator('[data-page-number]').textContent(), /Page 2/);
  await page.locator('[data-next]').click(); await ready();
  assert.match(await page.locator('[data-page-number]').textContent(), /Page 3/);
  assert.equal(await page.locator('[data-appointment-rows] tr').count(), 16);
  assert.equal(await page.locator('[data-next]').isDisabled(), true);
  for (const offset of ['0','25','50']) assert.ok(requests.some(p => p.get('offset') === offset && p.get('date') === fixture.day));
  console.log('PASS B01: separate requests offset=0,25,50; 25/25/16 rows; last-page navigation disabled');
  await page.locator('[data-open-metric=noShows]').click(); await ready();
  assert.match(await page.locator('[data-grid-title]').textContent(), /No-shows/);
  assert.equal(await page.locator('[data-appointment-rows] tr').count(), 1);
  assert.match(await page.locator('[data-appointment-rows]').textContent(), /No-Show/);
  assert.equal(await page.locator('[name=date]').inputValue(), fixture.day);
  await page.screenshot({ path: 'test-artifacts/tasks456-no-shows.png', fullPage: true });
  await page.locator('[data-open-metric=netRevenue]').click(); await ready();
  assert.match(await page.locator('[data-grid-summary]').textContent(), /\$115\.00/);
  assert.equal(await page.locator('[data-appointment-rows] tr').count(), 4);
  await page.locator('[data-all-appointments]').click(); await ready();
  await page.locator('[data-grid-sort]').selectOption('desc'); await ready();
  assert.match(await page.locator('[data-page-number]').textContent(), /Page 1/);
  console.log('PASS B02: no-show and payment drill-downs, exact contributions, filters preserved, sort resets page');

  // One delayed old response must not replace the newer location selection.
  let release, intercepted;
  const held = new Promise(resolve => { release = resolve; });
  const seen = new Promise(resolve => { intercepted = resolve; });
  const delayed = async route => {
    const url = new URL(route.request().url());
    if (url.searchParams.get('locationId') === '1') {
      const response = await route.fetch(); intercepted(); await held; await route.fulfill({ response });
    } else await route.continue();
  };
  await page.route('**/api/v1/dashboard/drilldown?*', delayed);
  await page.getByRole('button', { name: 'Refresh', exact: true }).click(); await seen;
  await page.locator('[name=locationId]').selectOption(fixture.emptyLocationId); await ready();
  release(); await page.waitForTimeout(150);
  assert.match(await page.locator('[data-grid-summary]').textContent(), /Empty test salon/);
  assert.match(await page.locator('[data-appointment-rows]').textContent(), /No records/);
  await page.unroute('**/api/v1/dashboard/drilldown?*', delayed);
  console.log('PASS B03: stale response ignored when filters change; empty-state grid');
  const failure = route => route.fulfill({ status: 503, contentType: 'application/json', body: JSON.stringify({ message: 'Temporary test outage' }) });
  await page.route('**/api/v1/dashboard/drilldown?*', failure);
  await page.getByRole('button', { name: 'Refresh', exact: true }).click(); await ready();
  assert.equal(await page.locator('[data-grid-retry]').isVisible(), true);
  await page.unroute('**/api/v1/dashboard/drilldown?*', failure);
  await page.locator('[data-grid-retry]').click(); await ready();
  assert.equal(await page.locator('[data-grid-retry]').isVisible(), false);
  console.log('PASS B04: failed request shows retry; retry reloads from server');
  await page.locator('[name=locationId]').selectOption('1'); await ready();
  await page.setViewportSize({ width: 390, height: 844 });
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 2));
  await page.screenshot({ path: 'test-artifacts/tasks456-mobile.png', fullPage: true });
  await page.setViewportSize({ width: 1365, height: 1000 });
  console.log('PASS B05: narrow-screen layout has no whole-page overflow');

  await page.goto(origin + '/book.html'); await formReady();
  assert.equal(await page.locator('[name=customerId]').count(), 1);
  const [[original]] = await root.query("SELECT Label, MaxLength, RequiredFlag FROM INDICATOR WHERE ScreenKey='booking' AND FieldKey='notes'");
  try {
    await root.query("UPDATE INDICATOR SET Label='Visit code', MaxLength=4, RequiredFlag=1 WHERE ScreenKey='booking' AND FieldKey='notes'");
    await page.locator('[data-reload-metadata]').click(); await formReady();
    assert.match(await page.locator('label[for=field-notes]').textContent(), /Visit code/);
    assert.equal(await page.locator('[name=notes]').getAttribute('maxlength'), '4');
    assert.equal(await page.locator('[name=notes]').evaluate(n => n.required), true);
    await page.screenshot({ path: 'test-artifacts/tasks456-metadata.png', fullPage: true });
  } finally { await root.execute("UPDATE INDICATOR SET Label=?, MaxLength=?, RequiredFlag=? WHERE ScreenKey='booking' AND FieldKey='notes'", [original.Label, original.MaxLength, original.RequiredFlag]); }
  try {
    await root.query("UPDATE `VALUE` SET ActiveFlag=0 WHERE ScreenKey='booking' AND FieldKey='serviceId' AND ValueKey='1'");
    await page.locator('[data-reload-metadata]').click(); await formReady();
    assert.equal(await page.locator('[name=serviceId] option[value="1"]').count(), 0);
  } finally { await root.query("UPDATE `VALUE` SET ActiveFlag=1 WHERE ScreenKey='booking' AND FieldKey='serviceId' AND ValueKey='1'"); }
  console.log('PASS B06: changing INDICATOR label/required/length and VALUE active flag regenerates form without HTML edits');
  process.env.REPORT_FROM = fixture.day; process.env.REPORT_TO = fixture.day;
  await sweep(); await refreshReporting();
  console.log('REHEARSAL baseline loaded for appointment date '+fixture.day);
  await signIn('alex.morgan@example.test', 'customer-dashboard.html');
  await page.goto(origin + '/book.html'); await formReady();
  assert.equal(await page.locator('[name=customerId]').count(), 0);
  await page.locator('[name=serviceId]').selectOption('1'); await formReady();
  await page.locator('[name=staffId]').selectOption('1'); await formReady();
  await page.locator('[name=appointmentDate]').fill(fixture.day); await formReady();
  await page.locator('[name=startTime]').selectOption('15:00');
  await page.locator('[name=notes]').fill('Metadata form browser test');
  await page.getByRole('button', { name: 'Book appointment', exact: true }).click();
  await page.waitForFunction(() => document.querySelector('[data-booking-message]')?.textContent.includes('was saved'));
  const appointmentId = (await page.locator('[data-booking-message]').textContent()).match(/Appointment (\d+)/)[1];
  await page.goto(origin + '/customer-dashboard.html'); await ready(); await selectDate(fixture.day);
  await page.locator('[data-open-metric=scheduled]').click(); await ready();
  await page.locator('[data-change-status="' + appointmentId + '"]').click();
  await page.locator('[data-status-dialog][open]').waitFor();
  await page.locator('[name=status]').selectOption('Cancelled');
  assert.equal(await page.locator('[name=reason]').evaluate(n => n.required), true);
  await page.locator('[name=reason]').fill('Browser verification');
  await page.getByRole('button', { name: 'Save change', exact: true }).click();
  await page.locator('[data-status-dialog][open]').waitFor({ state: 'hidden' }); await ready();
  const [[saved]] = await root.execute('SELECT s.StatusName FROM Appointment a JOIN AppointmentStatus s ON s.StatusID=a.StatusID WHERE a.AppointmentID=?', [appointmentId]);
  assert.equal(saved.StatusName, 'Cancelled');
  console.log('PASS B07: generated customer booking saved to MySQL; generated workflow requires reason and persists cancellation');
  
  const denied = await page.evaluate(async () => (await fetch('/api/v1/audit?entityType=Appointment')).status);
  assert.equal(denied,403);
  async function auditAs(email,destination,label) {
    await signIn(email,destination);
    await page.goto(origin+'/audit.html');
    await page.locator('[data-audit][aria-busy=false]').waitFor();
    await page.locator('[name=entityId]').fill(appointmentId);
    await page.locator('[name=attribute]').fill('Status');
    await page.locator('[name=attribute]').press('Tab');
    await page.locator('[data-audit][aria-busy=false]').waitFor();
    await page.getByRole('button',{name:'Search',exact:true}).click();
    await page.locator('[data-audit][aria-busy=false]').waitFor();
    const result=await page.evaluate(async id => (await fetch('/api/v1/audit?entityType=Appointment&entityId='+id+'&attribute=Status')).json(),appointmentId);
    const [[expected]]=await root.execute("SELECT CAST(s.StatusID AS CHAR) status,u.UserID FROM AppointmentStatus s,UserAccount u WHERE s.StatusName='Cancelled' AND u.Email='alex.morgan@example.test'");
    const change=result.items.find(r=>r.action==='UPDATE'&&r.newValue==='Cancelled');
    assert.ok(change,JSON.stringify(result));assert.ok(change.oldValue);assert.ok(change.changeTime);assert.ok(change.changedBy);assert.ok(change.validFrom);
    const [[actor]]=await root.execute('SELECT ChangedByUserID FROM AppointmentVersion WHERE AppointmentID=? ORDER BY VersionID DESC LIMIT 1',[appointmentId]);
    assert.equal(String(actor.ChangedByUserID),String(expected.UserID));
    assert.ok((await page.locator('[data-audit-rows]').textContent()).includes(String(appointmentId)));
    await page.screenshot({path:'test-artifacts/final-release/audit-'+label+'.png',fullPage:true});
    return change;
  }
  const audit=await auditAs('admin@hairfix.example.test','admin-dashboard.html','admin');
  await auditAs('riley.chen@hairfix.example.test','staff-dashboard.html','staff');
  // Payment entry is a controlled SQL operation, not a browser feature.
  await root.execute("CALL sp_RecordPayment(7,?,7,'Charge',1,'Succeeded',NOW(),?,@rehearsal_payment)",[appointmentId,'rehearsal-'+appointmentId]);
  const delta=await sweep(); assert.ok(delta.extracted>0); await refreshReporting();
  const instance=await DuckDBInstance.create(reportingPath(),{access_mode:'READ_ONLY'}),conn=await instance.connect();
  let report;
  try {
    report=await rows(conn,'SELECT * FROM AppointmentSummary WHERE AppointmentID=?',[Number(appointmentId)]);
    assert.equal(report.length,1); assert.equal(report[0].StatusName,'Cancelled'); assert.equal(Number(report[0].NetRevenue),7); assert.equal(Number(report[0].RecognizedCost),0);
  } finally {conn.closeSync();instance.closeSync();}
  const repeat=await sweep();assert.equal(repeat.extracted,0);assert.equal(repeat.inserted,0);await refreshReporting();
  await writeFile('test-artifacts/final-release/rehearsal.json',JSON.stringify({appointmentId,date:fixture.day,audit,customerAuditDenied:denied,delta,repeat,report,scope:'Technical automated browser/SQL rehearsal; not teammate presentation sign-off'},(_,v)=>typeof v==='bigint'?String(v):v,2));
  console.log('PASS REHEARSAL: same browser booking/cancellation found in admin and staff audit and reporting; customer audit denied; repeated load extracted zero');
  assert.deepEqual(errors, []); console.log('PASS B08: no uncaught browser errors');
} finally {
  await browser.close(); await new Promise(resolve => server.close(resolve)); await pool.end(); await root.end();
}
