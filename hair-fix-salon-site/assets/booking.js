document.addEventListener('DOMContentLoaded', async () => {
  const form = document.querySelector('[data-booking-form]');
  if (!form) return;
  const message = document.querySelector('[data-booking-message]');
  const submit = form.querySelector('[type=submit]'), reload = form.querySelector('[data-reload-metadata]');
  const container = form.querySelector('[data-metadata-fields]');
  const renderer = new HairFixForm(container);
  let sequence = 0, busy = false, screen;
  function summary() {
    const values = renderer.values();
    const label = name => screen?.fields.find(f => f.fieldKey === name)?.options?.find(o => o.value === values[name])?.label || 'Not selected';
    for (const [name, value] of Object.entries({ service: label('serviceId'), stylist: label('staffId'), date: values.appointmentDate || 'Not selected', time: values.startTime || 'Not selected' })) {
      document.querySelector('[data-summary-' + name + ']').textContent = value;
    }
  }
  async function refresh(values = renderer.values()) {
    const current = ++sequence;
    submit.disabled = true; reload.disabled = true; container.setAttribute('aria-busy', 'true');
    message.hidden = true;
    try {
      const loaded = await api.getScreen('booking', values);
      if (current !== sequence) return;
      screen = loaded;
      renderer.render(screen, values);
      summary(); submit.disabled = false;
    } catch (error) {
      if (current !== sequence) return;
      if (error.status === 401) window.location.assign('/login.html');
      else showMessage(message, error.message + ' Use Reload form to retry.');
    } finally {
      if (current === sequence) { reload.disabled = false; container.setAttribute('aria-busy', 'false'); }
    }
  }
  container.addEventListener('change', event => {
    const field = event.target.name;
    const values = renderer.values();
    if (['locationId', 'serviceId', 'staffId', 'appointmentDate'].includes(field)) {
      values.startTime = '';
      if (field === 'locationId' || field === 'serviceId') values.staffId = '';
      refresh(values);
    } else summary();
  });
  reload.addEventListener('click', () => refresh());
  form.addEventListener('submit', async event => {
    event.preventDefault(); if (busy || submit.disabled) return;
    renderer.validate(); if (!form.reportValidity()) return;
    busy = true; submit.disabled = true;
    try {
      const result = await api.createAppointment(renderer.values());
      const values = renderer.values(); values.startTime = '';
      await refresh(values);
      showMessage(message, 'Appointment ' + result.appointmentId + ' was saved. You can view it on your dashboard for the selected date.');
    } catch (error) {
      await refresh(); showMessage(message, error.message + ' The form has been refreshed; review your selection before retrying.');
    } finally { busy = false; }
  });
  try {
    const { user } = await api.getSession();
    document.querySelector('[data-booking-account]').textContent = user.firstName + ' ' + user.lastName + ' · ' + user.email;
    const locations = await api.listLocations();
    if (!locations.length) throw new Error('No active salon location is available.');
    await refresh({ locationId: String(locations[0].locationId) });
  } catch (error) { showMessage(message, error.message); }
});
