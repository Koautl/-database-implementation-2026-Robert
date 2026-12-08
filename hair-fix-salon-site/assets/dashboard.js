document.addEventListener('DOMContentLoaded', async () => {
  const main = document.querySelector('[data-dashboard]');
  if (!main) return;
  const find = name => document.querySelector('[data-' + name + ']');
  const message = find('page-message'), filter = find('dashboard-filter'), body = find('appointment-rows');
  const dateInput = filter.querySelector('[name=date]'), locationSelect = filter.querySelector('[name=locationId]');
  const refreshButton = filter.querySelector('button'), stats = find('metrics'), head = find('grid-head');
  const previous = find('previous'), next = find('next'), retry = find('grid-retry'), sort = find('grid-sort');
  let offset = 0, sequence = 0, metric = 'appointments', busy = false;
  const limit = 25;
  const labels = { appointments: 'Appointments', scheduled: 'Scheduled', confirmed: 'Confirmed', inProgress: 'In progress',
    completed: 'Completed', cancelled: 'Cancelled', noShows: 'No-shows', charges: 'Collected charges', refunds: 'Refunds',
    netRevenue: 'Net revenue', activeStaff: 'Active staff', workingStaff: 'Staff available that day', availableQuarterHours: 'Open 15-minute intervals' };
  const money = new Set(['charges', 'refunds', 'netRevenue']);
  const appointmentMetrics = new Set(['appointments','scheduled','confirmed','inProgress','completed','cancelled','noShows']);
  async function refresh() {
    const current = ++sequence;
    busy = true; refreshButton.disabled = true; previous.disabled = true; next.disabled = true; retry.hidden = true;
    main.setAttribute('aria-busy', 'true'); message.hidden = true;
    stats.textContent = 'Loading daily metrics…'; head.replaceChildren();
    body.innerHTML = '<tr><td>Loading records…</td></tr>'; find('grid-summary').textContent = '';
    find('grid-title').textContent = labels[metric]; find('refreshed').textContent = '';
    const params = { date: dateInput.value, locationId: locationSelect.value, limit, offset, metric, sort: sort.value };
    try {
      const [summary, result] = await Promise.all([api.getDailyDashboard(params), api.getDrilldown(params)]);
      if (current !== sequence) return;
      stats.innerHTML = Object.entries(labels).filter(([key]) => Object.hasOwn(summary.metrics, key)).map(([key, label]) =>
        '<button type="button" class="stat-card metric-button" data-open-metric="' + key + '" aria-pressed="' + (key === metric) +
        '"><span class="meta">' + label + '</span><span class="stat-value" data-metric="' + key + '">' +
        escapeHtml(money.has(key) ? formatCurrency(summary.metrics[key]) : summary.metrics[key]) + '</span><span class="meta">View records</span></button>').join('');
      const actions = appointmentMetrics.has(metric);
      head.innerHTML = '<tr>' + result.columns.map(col => '<th scope="col">' + escapeHtml(col.label) + '</th>').join('') + (actions ? '<th scope="col">Actions</th>' : '') + '</tr>';
      body.innerHTML = result.items.length ? result.items.map(row => '<tr>' + result.columns.map(col => '<td>' +
        escapeHtml(col.format === 'money' ? formatCurrency(row[col.key]) : row[col.key]) + '</td>').join('') + (actions ?
        '<td><button class="button secondary small" type="button" data-change-status="' + escapeHtml(row.appointmentId) + '">Actions</button></td>' : '') + '</tr>').join('') :
        '<tr><td colspan="' + (result.columns.length + Number(actions)) + '">No records match these filters.</td></tr>';
      previous.disabled = offset === 0; next.disabled = !result.hasMore;
      const range = result.items.length ? (offset + 1) + '–' + (offset + result.items.length) : '0';
      find('grid-summary').textContent = result.title + ' · ' + result.date + ' · ' + result.location.salonName + ' · ' + result.scope +
        ' scope · ' + result.totalCount + ' records' + (result.unit === 'money' ? ' · Total contribution: ' + formatCurrency(result.value) : '') +
        ' · Times: ' + result.location.timeZone;
      find('page-number').textContent = 'Page ' + (offset / limit + 1) + ' · Rows ' + range + ' of ' + result.totalCount;
      find('refreshed').textContent = 'Updated ' + new Date(summary.refreshedAt).toLocaleTimeString() + ' · Times shown in ' + summary.location.timeZone;
    } catch (error) {
      if (current !== sequence) return;
      stats.textContent = 'Daily metrics are unavailable.'; body.innerHTML = '<tr><td>Records could not be loaded.</td></tr>'; retry.hidden = false;
      if (error.status === 401) window.location.assign('/login.html'); else showMessage(message, error.message);
    } finally {
      if (current === sequence) { busy = false; refreshButton.disabled = false; main.setAttribute('aria-busy', 'false'); }
    }
  }
  const reset = () => { offset = 0; refresh(); };
  filter.addEventListener('submit', event => { event.preventDefault(); if (!busy) reset(); });
  dateInput.addEventListener('change', reset); locationSelect.addEventListener('change', reset); sort.addEventListener('change', reset);
  previous.addEventListener('click', () => { if (busy) return; offset = Math.max(0, offset - limit); refresh(); });
  next.addEventListener('click', () => { if (busy) return; offset += limit; refresh(); });
  retry.addEventListener('click', () => { if (!busy) refresh(); });
  find('all-appointments').addEventListener('click', () => { metric = 'appointments'; reset(); });
  stats.addEventListener('click', event => {
    const button = event.target.closest('[data-open-metric]'); if (!button || busy) return;
    metric = button.dataset.openMetric; reset();
    document.querySelector('#appointments').scrollIntoView({ block: 'start' });
  });
  try {
    const { user } = await api.getSession();
    find('user-label').textContent = user.firstName + ' ' + user.lastName + ' · ' + user.role;
    find('scope-label').textContent = user.role === 'Administrator' ? 'Salon operations for the selected date.' :
      user.role === 'Staff' ? 'Your assigned appointments for the selected date.' : 'Your appointments and payments for the selected date.';
    const locations = await api.listLocations();
    locationSelect.innerHTML = locations.map(l => '<option value="' + l.locationId + '">' + escapeHtml(l.salonName) + '</option>').join('');
    if (!locations.length) throw new Error('No active salon location is available.');
    dateInput.value = localDate(locations[0].timeZone); await refresh();
  } catch (error) { if (error.status === 401) window.location.assign('/login.html'); else showMessage(message, error.message); }
  const dialog = find('status-dialog'), form = dialog.querySelector('form');
  const renderer = new HairFixForm(form.querySelector('[data-metadata-fields]'));
  const dialogMessage = dialog.querySelector('[data-dialog-message]'), save = form.querySelector('[type=submit]');
  let appointmentId = null;
  body.addEventListener('click', async event => {
    const button = event.target.closest('[data-change-status]'); if (!button) return;
    appointmentId = button.dataset.changeStatus; button.disabled = true;
    try {
      const screen = await api.getScreen('appointment-status', { appointmentId });
      renderer.render(screen);
      const allowed = screen.fields.find(f => f.fieldKey === 'status')?.options || [];
      save.disabled = !allowed.length; dialog.querySelector('h2').textContent = screen.title;
      dialogMessage.textContent = allowed.length ? 'Appointment ' + appointmentId : 'No status changes are available for this appointment.';
      dialog.showModal();
    } catch (error) { showMessage(message, error.message); }
    finally { button.disabled = false; }
  });
  dialog.querySelector('[data-close-dialog]').addEventListener('click', () => dialog.close());
  form.addEventListener('submit', async event => {
    event.preventDefault(); if (save.disabled) return;
    renderer.validate(); if (!form.reportValidity()) return;
    save.disabled = true;
    try { await api.updateAppointmentStatus(appointmentId, renderer.values()); dialog.close(); await refresh(); }
    catch (error) { dialogMessage.textContent = error.message + ' Close and reopen Actions to reload the current workflow.'; }
    finally { save.disabled = false; }
  });
});
