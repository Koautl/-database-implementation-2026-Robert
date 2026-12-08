/* All business data comes from the server. No mock fallback. */
(function (global) {
  let csrfToken = null;
  class ApiError extends Error {
    constructor(message, status) { super(message); this.status = status; }
  }
  async function request(path, options = {}) {
    const method = options.method || 'GET';
    if (method !== 'GET' && path !== '/auth/login' && !csrfToken) await session();
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), global.HAIR_FIX_CONFIG.requestTimeoutMs);
    try {
      const response = await fetch(global.HAIR_FIX_CONFIG.apiBaseUrl + path, {
        ...options, credentials: 'same-origin', signal: controller.signal,
        headers: { Accept: 'application/json', 'Content-Type': 'application/json',
          ...(csrfToken ? { 'X-CSRF-Token': csrfToken } : {}) }
      });
      const result = response.status === 204 ? null : await response.json();
      if (!response.ok) {
        if (response.status === 401) csrfToken = null;
        throw new ApiError(result.message || 'The request failed.', response.status);
      }
      if (result?.csrfToken) csrfToken = result.csrfToken;
      return result;
    } catch (error) {
      if (error.name === 'AbortError') throw new ApiError('The request timed out. Please try again.', 0);
      throw error;
    } finally { clearTimeout(timer); }
  }
  const session = () => request('/auth/session');
  const query = values => new URLSearchParams(Object.entries(values).filter(([, v]) => v !== '' && v != null)).toString();
  global.HairFixApi = {
    getSession: session,
    authenticate: credentials => request('/auth/login', { method: 'POST', body: JSON.stringify(credentials) }),
    logout: async () => { await request('/auth/logout', { method: 'POST', body: '{}' }); csrfToken = null; },
    listServices: () => request('/services'),
    listStaff: (serviceId, locationId = 1) => request('/staff?' + query({ serviceId, locationId })),
    listLocations: () => request('/locations'),
    getAvailability: parameters => request('/availability?' + query(parameters)),
    createAppointment: body => request('/appointments', { method: 'POST', body: JSON.stringify(body) }),
    updateAppointmentStatus: (id, body) => request('/appointments/' + encodeURIComponent(id) + '/status', { method: 'PATCH', body: JSON.stringify(body) }),
    getTransitions: id => request('/appointments/' + encodeURIComponent(id) + '/transitions'),
    getDailyDashboard: parameters => request('/dashboard/daily?' + query(parameters)),
    getDrilldown: parameters => request('/dashboard/drilldown?' + query(parameters)),
    getScreen: (key, parameters = {}) => request('/metadata/screens/' + encodeURIComponent(key) + '?' + query(parameters)),
    getAudit: parameters => request('/audit?' + query(parameters)),
    getAppointments: parameters => request('/appointments?' + query(parameters))
  };
  global.HairFixApiError = ApiError;
})(window);
