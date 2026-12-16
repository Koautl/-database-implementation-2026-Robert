// Static handoff checks only; these do not certify database or browser behavior.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
const read = p => readFileSync(p, 'utf8');
test('every final FR has a distinct evidence row', () => {
  const frd = read('docs/Hair_Fix_Salon_FRD.md').split('## 6. Transaction flows')[0];
  const matrix = read('docs/FINAL_TRACEABILITY.md');
  const ids = [...frd.matchAll(/^\| (FR-\d+) \|/gm)].map(m => m[1]);
  assert.equal(new Set(ids).size, 30);
  const actual = [...matrix.matchAll(/^\| (FR-\d+) \|/gm)].map(m => m[1]);
  assert.deepEqual(actual, ids);
  assert.match(matrix, /MID-FR-02/);
  assert.match(matrix, /MAN-01/);
});
test('current document relative links resolve', () => {
  for (const file of ['README.md', 'docs/Hair_Fix_Salon_FRD.md', 'docs/Hair_Fix_Salon_TDD.md', 'docs/FINAL_TRACEABILITY.md', 'docs/SCHEMA_HISTORY.md']) {
    for (const [, link] of read(file).matchAll(/\]\(([^)]+)\)/g)) {
      if (/^(https?:|#)/.test(link)) continue;
      assert.ok(existsSync(resolve(dirname(file), link.split('#')[0])), `${file}: ${link}`);
    }
  }
});
test('report guide has real destinations and no fictional metrics or inert controls', () => {
  const html = read('hair-fix-salon-site/reports.html');
  assert.match(html, /instructions, not live report results/);
  for (const command of ['npm run intraday', 'npm run reporting:pull']) assert.ok(html.includes(command));
  assert.doesNotMatch(html, /\$[\d,]+|Export preview|<select|class="stat-value"|later milestone/);
  for (const [, url] of html.matchAll(/href="([^"#]+)(?:#[^"]*)?"/g)) {
    assert.ok(existsSync(resolve('hair-fix-salon-site', url)), url);
  }
  assert.match(read('hair-fix-salon-site/admin-dashboard.html'), /href="reports.html">Reporting guide/);
});
