const api = window.HairFixApi;
function escapeHtml(value) {
  return String(value ?? '').replaceAll('&', '&amp;').replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#039;');
}
function formatCurrency(value) {
  return new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(value);
}
function showMessage(node, message) {
  if (!node) return;
  node.classList.add('show'); node.hidden = false; node.textContent = message;
}
function localDate(zone) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
}
async function loadServices() {
  const list = document.querySelector('[data-service-list]');
  if (!list) return;
  list.innerHTML = '<p role="status">Loading services…</p>';
  try {
    const services = await api.listServices();
    list.innerHTML = services.map(s => '<article class="service-card"><p class="eyebrow">Salon service</p><h3>' +
      escapeHtml(s.serviceName) + '</h3><p class="muted">' + escapeHtml(s.description) +
      '</p><div class="card-row"><span class="price">' + formatCurrency(s.price) +
      '</span><span class="meta">' + Number(s.durationMinutes) + ' min</span></div></article>').join('');
  } catch (e) { list.textContent = 'Services could not be loaded. ' + e.message; }
}
function configureLogin() {
  const form = document.querySelector('[data-login-form]');
  if (!form) return;
  form.addEventListener('submit', async event => {
    event.preventDefault();
    const button = form.querySelector('button[type=submit]'); button.disabled = true;
    const message = document.querySelector('[data-login-message]'); message.hidden = true;
    try {
      const data = new FormData(form);
      await api.authenticate({ email: data.get('email'), password: data.get('password') });
      window.location.assign('/portal');
    } catch (e) { showMessage(message, e.message); }
    finally { button.disabled = false; }
  });
}
async function configureBooking() {
  const form = document.querySelector('[data-booking-form]');
  if (!form) return;
  const message = document.querySelector('[data-booking-message]');
  const submit = form.querySelector('button[type=submit]');
  submit.disabled = true;
  try {
    const { user } = await api.getSession();
    const locations = await api.listLocations();
    const location = locations.find(l => Number(l.locationId) === window.HAIR_FIX_CONFIG.defaultLocationId) || locations[0];
    if (!location) throw new Error('No active salon location is available.');
    const services = await api.listServices();
    const service = form.querySelector('#service'), stylist = form.querySelector('#stylist'), day = form.querySelector('#date');
    const slots = form.querySelector('[data-availability-list]');
    let selected = null, sequence = 0, submitting = false;
    service.innerHTML = '<option value="">Select a service</option>' + services.map(s => '<option value="' + s.serviceId + '">' + escapeHtml(s.serviceName) + '</option>').join('');
    day.min = localDate(location.timeZone);
    document.querySelector('[data-booking-account]').textContent = user.firstName + ' ' + user.lastName + ' · ' + user.email;
    document.querySelector('[data-admin-customer]').hidden = user.role !== 'Administrator';
    form.querySelector('#customer-id').required = user.role === 'Administrator';
    async function refresh() {
      const current = ++sequence;
      selected = null; submit.disabled = true;
      document.querySelector('[data-summary-time]').textContent = 'Not selected';
      document.querySelector('[data-summary-date]').textContent = day.value || 'Not selected';
      const chosen = services.find(s => String(s.serviceId) === service.value);
      document.querySelector('[data-summary-service]').textContent = chosen?.serviceName || 'Not selected';
      document.querySelector('[data-summary-price]').textContent = chosen ? formatCurrency(chosen.price) : '--';
      slots.textContent = 'Select a service and date to see openings.';
      if (!service.value || !day.value) return;
      slots.textContent = 'Loading available times…';
      try {
        const times = await api.getAvailability({ serviceId: service.value, staffId: stylist.value, date: day.value, locationId: location.locationId });
        if (current !== sequence) return;
        slots.innerHTML = '';
        if (!times.length) slots.textContent = 'No openings for this selection.';
        for (const slot of times) {
          const button = document.createElement('button'); button.type = 'button'; button.className = 'slot-button';
          button.textContent = slot.displayTime;
          button.addEventListener('click', () => {
            selected = slot;
            slots.querySelectorAll('button').forEach(b => b.classList.remove('active'));
            button.classList.add('active'); submit.disabled = false;
            document.querySelector('[data-summary-time]').textContent = slot.startTime;
            document.querySelector('[data-summary-stylist]').textContent = slot.staffName;
          });
          slots.append(button);
        }
      } catch (e) { if (current === sequence) { slots.textContent = e.message; showMessage(message, e.message); } }
    }
    service.addEventListener('change', async () => {
      const currentService = service.value;
      ++sequence; selected = null; submit.disabled = true; slots.textContent = 'Loading stylists…';
      try {
        const members = await api.listStaff(service.value, location.locationId);
        if (currentService !== service.value) return;
        stylist.innerHTML = '<option value="">No preference</option>' + members.map(s => '<option value="' + s.staffId + '">' + escapeHtml(s.displayName) + '</option>').join('');
        await refresh();
      } catch (e) { showMessage(message, e.message); }
    });
    stylist.addEventListener('change', refresh); day.addEventListener('change', refresh);
    form.addEventListener('submit', async event => {
      event.preventDefault(); if (!selected || submitting) return;
      submitting = true; submit.disabled = true;
      try {
        const result = await api.createAppointment({
          serviceId: service.value, staffId: selected.staffId, locationId: location.locationId,
          appointmentDate: day.value, startTime: selected.startTime, notes: form.querySelector('#notes').value,
          ...(user.role === 'Administrator' ? { customerId: form.querySelector('#customer-id').value } : {})
        });
        await refresh();
        showMessage(message, 'Appointment ' + result.appointmentId + ' was saved. You can view it on your dashboard for the selected date.');
      } catch (e) { showMessage(message, e.message); }
      finally { submitting = false; submit.disabled = !selected; }
    });
  } catch (e) {
    if (e.status === 401) window.location.assign('/login.html');
    else showMessage(message, e.message);
  }
}
document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('[data-current-year]').forEach(n => n.textContent = new Date().getFullYear());
  const toggle = document.querySelector('[data-menu-toggle]'), menu = document.querySelector('[data-menu]');
  toggle?.addEventListener('click', () => {
    toggle.setAttribute('aria-expanded', String(menu.classList.toggle('open')));
  });
  configureLogin(); loadServices(); configureBooking();
  document.querySelectorAll('[data-logout]').forEach(button => button.addEventListener('click', async () => {
    button.disabled = true;
    try { await api.logout(); window.location.assign('/login.html'); }
    catch (e) { button.disabled = false; showMessage(document.querySelector('[data-page-message]'), e.message); }
  }));
});
