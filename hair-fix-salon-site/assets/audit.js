document.addEventListener('DOMContentLoaded', async () => {
  const main = document.querySelector('[data-audit]');
  if (!main) return;
  const find = name => document.querySelector('[data-' + name + ']');
  const message = find('page-message'), form = find('audit-filter'), body = find('audit-rows');
  const head = find('audit-head'), previous = find('previous'), next = find('next'), retry = find('audit-retry');
  const submit = form.querySelector('button');
  let offset = 0, sequence = 0, busy = false;
  const limit = 25;
  function filters() {
    const data = new FormData(form);
    return { entityType: data.get('entityType'), entityId: data.get('entityId'), from: data.get('from'),
      to: data.get('to'), action: data.get('action'), attribute: data.get('attribute'), changedBy: data.get('changedBy'),
      limit, offset };
  }
  async function search() {
    const current = ++sequence;
    busy = true; submit.disabled = true; previous.disabled = true; next.disabled = true; retry.hidden = true;
    main.setAttribute('aria-busy', 'true'); message.hidden = true;
    body.innerHTML = '<tr><td>Loading audit history…</td></tr>';
    try {
      const result = await api.getAudit(filters());
      if (current !== sequence) return;
      head.innerHTML = '<tr>' + result.columns.map(col => '<th scope="col">' + escapeHtml(col.label) + '</th>').join('') + '</tr>';
      body.innerHTML = result.items.length ? result.items.map(row => '<tr>' + result.columns.map(col =>
        '<td>' + escapeHtml(row[col.key] ?? '') + '</td>').join('') + '</tr>').join('') :
        '<tr><td colspan="' + result.columns.length + '">No audit rows match these filters.</td></tr>';
      previous.disabled = offset === 0; next.disabled = !result.hasMore;
      const range = result.items.length ? (offset + 1) + '–' + (offset + result.items.length) : '0';
      find('audit-summary').textContent = result.totalCount + ' changed attributes · ' + result.scope + ' scope · UTC';
      find('page-number').textContent = 'Page ' + (offset / limit + 1) + ' · Rows ' + range + ' of ' + result.totalCount;
    } catch (error) {
      if (current !== sequence) return;
      body.innerHTML = '<tr><td>Audit history could not be loaded.</td></tr>'; retry.hidden = false;
      if (error.status === 401) window.location.assign('/login.html'); else showMessage(message, error.message);
    } finally {
      if (current === sequence) { busy = false; submit.disabled = false; main.setAttribute('aria-busy', 'false'); }
    }
  }
  form.addEventListener('submit', event => { event.preventDefault(); if (busy) return; offset = 0; search(); });
  form.addEventListener('change', () => { if (!busy) { offset = 0; search(); } });
  previous.addEventListener('click', () => { if (busy) return; offset = Math.max(0, offset - limit); search(); });
  next.addEventListener('click', () => { if (busy) return; offset += limit; search(); });
  retry.addEventListener('click', () => { if (!busy) search(); });
  try {
    const { user } = await api.getSession();
    find('user-label').textContent = user.firstName + ' ' + user.lastName + ' · ' + user.role;
    find('home').href = user.dashboardUrl;
    await search();
  } catch (error) { if (error.status === 401) window.location.assign('/login.html'); else showMessage(message, error.message); }
});
