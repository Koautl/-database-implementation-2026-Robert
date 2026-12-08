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
document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('[data-current-year]').forEach(n => n.textContent = new Date().getFullYear());
  const toggle = document.querySelector('[data-menu-toggle]'), menu = document.querySelector('[data-menu]');
  toggle?.addEventListener('click', () => {
    toggle.setAttribute('aria-expanded', String(menu.classList.toggle('open')));
  });
  configureLogin(); loadServices();
  document.querySelectorAll('[data-logout]').forEach(button => button.addEventListener('click', async () => {
    button.disabled = true;
    try { await api.logout(); window.location.assign('/login.html'); }
    catch (e) { button.disabled = false; showMessage(document.querySelector('[data-page-message]'), e.message); }
  }));
});
