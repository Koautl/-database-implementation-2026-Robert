document.addEventListener('DOMContentLoaded', async () => {
  const main = document.querySelector('[data-dashboard]');
  if (!main) return;
  const message = document.querySelector('[data-page-message]');
  const filter = document.querySelector('[data-dashboard-filter]');
  const dateInput = filter.querySelector('[name=date]');
  const locationSelect = filter.querySelector('[name=locationId]');
  const refreshButton = filter.querySelector('button');
  const body = document.querySelector('[data-appointment-rows]');
  const stats = document.querySelector('[data-metrics]');
  const previous = document.querySelector('[data-previous]'), next = document.querySelector('[data-next]');
  let offset = 0, sequence = 0;
  const limit = 25;
  let user;
  async function refresh() {
    const current = ++sequence;
    refreshButton.disabled = true; previous.disabled = true; next.disabled = true;
    main.setAttribute('aria-busy', 'true'); message.hidden = true;
    stats.textContent = 'Loading daily metrics…'; body.innerHTML = '<tr><td colspan="7">Loading appointments…</td></tr>';
    document.querySelector('[data-refreshed]').textContent = '';
    const params = { date: dateInput.value, locationId: locationSelect.value, limit, offset };
    try {
      const [summary, result] = await Promise.all([api.getDailyDashboard(params), api.getAppointments(params)]);
      if (current !== sequence) return;
      const m = summary.metrics;
      const definitions = [
        ['appointments', 'Appointments', m.appointments], ['scheduled', 'Scheduled', m.scheduled],
        ['confirmed', 'Confirmed', m.confirmed], ['inProgress', 'In progress', m.inProgress],
        ['completed', 'Completed', m.completed], ['cancelled', 'Cancelled', m.cancelled],
        ['noShows', 'No-shows', m.noShows], ['charges', 'Collected charges', formatCurrency(m.charges)],
        ['refunds', 'Refunds', formatCurrency(m.refunds)], ['netRevenue', 'Net revenue', formatCurrency(m.netRevenue)]
      ];
      if (user.role !== 'Customer') definitions.push(
        ['activeStaff', 'Active staff', m.activeStaff], ['workingStaff', 'Staff available that day', m.workingStaff],
        ['availableQuarterHours', 'Open 15-minute intervals', m.availableQuarterHours]);
      stats.innerHTML = definitions.map(([key, label, value]) => '<article class="stat-card"><span class="meta">' +
        label + '</span><p class="stat-value" data-metric="' + key + '">' + escapeHtml(value) + '</p></article>').join('');
      body.innerHTML = result.items.length ? result.items.map(row => '<tr><td>' + escapeHtml(row.appointmentId) +
        '</td><td>' + escapeHtml(row.startDateTime.slice(11, 16)) + '</td><td>' + escapeHtml(row.customerName) +
        '</td><td>' + escapeHtml(row.serviceName) + '</td><td>' + escapeHtml(row.staffName) +
        '</td><td>' + escapeHtml(row.status) + '</td><td><button class="button secondary small" type="button" data-change-status="' +
        escapeHtml(row.appointmentId) + '">Actions</button></td></tr>').join('') : '<tr><td colspan="7">No appointments for this date.</td></tr>';
      previous.disabled = offset === 0; next.disabled = !result.hasMore;
      document.querySelector('[data-page-number]').textContent = 'Page ' + (offset / limit + 1);
      document.querySelector('[data-refreshed]').textContent = 'Updated ' + new Date(summary.refreshedAt).toLocaleTimeString() + ' · Times shown in ' + summary.location.timeZone;
    } catch (e) {
      if (current !== sequence) return;
      stats.textContent = 'Daily metrics are unavailable.'; body.innerHTML = '<tr><td colspan="7">Appointments could not be loaded.</td></tr>';
      if (e.status === 401) window.location.assign('/login.html');
      else showMessage(message, e.message);
    } finally {
      if (current === sequence) { refreshButton.disabled = false; main.setAttribute('aria-busy', 'false'); }
    }
  }
  try {
    ({ user } = await api.getSession());
    document.querySelector('[data-user-label]').textContent = user.firstName + ' ' + user.lastName + ' · ' + user.role;
    document.querySelector('[data-scope-label]').textContent = user.role === 'Administrator' ? 'Salon operations for the selected date.' :
      user.role === 'Staff' ? 'Your assigned appointments for the selected date.' : 'Your appointments and payments for the selected date.';
    const locations = await api.listLocations();
    locationSelect.innerHTML = locations.map(l => '<option value="' + l.locationId + '">' + escapeHtml(l.salonName) + '</option>').join('');
    if (!locations.length) throw new Error('No active salon location is available.');
    dateInput.value = localDate(locations[0].timeZone);
    filter.addEventListener('submit', e => { e.preventDefault(); offset = 0; refresh(); });
    dateInput.addEventListener('change', () => { offset = 0; refresh(); });
    locationSelect.addEventListener('change', () => { offset = 0; refresh(); });
    previous.addEventListener('click', () => { offset = Math.max(0, offset - limit); refresh(); });
    next.addEventListener('click', () => { offset += limit; refresh(); });
    await refresh();
  } catch (e) {
    if (e.status === 401) window.location.assign('/login.html');
    else showMessage(message, e.message);
  }
  const dialog = document.querySelector('[data-status-dialog]');
  const form = dialog.querySelector('form'), select = form.querySelector('[name=status]'), reason = form.querySelector('[name=reason]');
  const dialogMessage = dialog.querySelector('[data-dialog-message]'), save = form.querySelector('[type=submit]');
  let appointmentId = null, transitions = [];
  body.addEventListener('click', async event => {
    const button = event.target.closest('[data-change-status]');
    if (!button) return;
    appointmentId = button.dataset.changeStatus; button.disabled = true;
    try {
      transitions = await api.getTransitions(appointmentId);
      select.innerHTML = transitions.map(t => '<option>' + escapeHtml(t.status) + '</option>').join('');
      select.disabled = !transitions.length; save.disabled = !transitions.length; reason.value = '';
      reason.required = Boolean(transitions[0]?.requiresReason);
      dialogMessage.textContent = transitions.length ? 'Appointment ' + appointmentId : 'No status changes are available for this appointment.';
      dialog.showModal();
    } catch (e) { showMessage(message, e.message); }
    finally { button.disabled = false; }
  });
  select.addEventListener('change', () => { reason.required = Boolean(transitions.find(t => t.status === select.value)?.requiresReason); });
  dialog.querySelector('[data-close-dialog]').addEventListener('click', () => dialog.close());
  form.addEventListener('submit', async event => {
    event.preventDefault(); save.disabled = true;
    try {
      await api.updateAppointmentStatus(appointmentId, { status: select.value, reason: reason.value });
      dialog.close(); await refresh();
    } catch (e) { dialogMessage.textContent = e.message; }
    finally { save.disabled = !transitions.length; }
  });
});
