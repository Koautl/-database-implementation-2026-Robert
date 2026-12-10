import express from 'express';
import helmet from 'helmet';
import { rateLimit } from 'express-rate-limit';
import { randomUUID } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { buildAuth, requireAuth, allow, csrf, publicUser, dashboardRoutes } from './auth.js';
import { HttpError, id, date, text, rejectIdentityFields, startDateTime } from './validation.js';
import { locationContext, getMetrics, getAppointments, appointmentScope } from './dashboard.js';
import { withActor } from './database.js';
import { getDrilldown } from './drilldown.js';
import { getScreen, validateScreen } from './metadata.js';
import { getAudit } from './audit.js';

export async function createApp({ pool, config, log = line => console.log(JSON.stringify(line)) }) {
  const app = express();
  app.disable('x-powered-by');
  // No blanket trust-proxy: do not trust client-controlled Forwarded headers.
  app.use(helmet({ contentSecurityPolicy: { directives: {
    'style-src': ["'self'", "'unsafe-inline'"], 'upgrade-insecure-requests': config.secureCookie ? [] : null
  } }, strictTransportSecurity: config.secureCookie ? undefined : false }));
  app.use((req, res, next) => {
    req.requestId = randomUUID();
    res.set('X-Request-ID', req.requestId);
    const started = performance.now();
    res.on('finish', () => log({ time: new Date().toISOString(), requestId: req.requestId,
      method: req.method, route: req.route?.path || req.path, userId: req.auth?.user.userId || null,
      status: res.statusCode, errorCode: res.locals.errorCode || null,
      durationMs: Math.round(performance.now() - started) }));
    next();
  });
  app.use('/api', (req, res, next) => {
    res.set('Cache-Control', 'no-store');
    if (['POST', 'PATCH', 'PUT', 'DELETE'].includes(req.method)) {
      if (req.get('Sec-Fetch-Site') === 'cross-site' || (req.get('Origin') && req.get('Origin') !== config.origin)) {
        throw new HttpError(403, 'This request must come from the salon site');
      }
      if (!req.is('application/json')) throw new HttpError(415, 'Use application/json');
    }
    next();
  });
  app.use(express.json({ limit: '16kb', strict: true }));
  const auth = await buildAuth(pool, config);
  app.get('/api/health', async (req, res) => {
    await pool.query('SELECT 1 FROM WebSession LIMIT 1');
    const [[tz]] = await pool.query(`SELECT COUNT(*) AS invalid FROM Location
      WHERE ActiveFlag = 1 AND CONVERT_TZ(UTC_TIMESTAMP(), '+00:00', TimeZone) IS NULL`);
    if (+tz.invalid) throw new HttpError(503, 'Named database time zones are unavailable');
    res.json({ status: 'ok', database: 'connected' });
  });
  const loginLimiter = rateLimit({ windowMs: 15 * 60000, limit: 20, standardHeaders: 'draft-8', legacyHeaders: false,
    message: { code: 'RATE_LIMITED', message: 'Too many sign-in attempts. Try again in 15 minutes.' } });
  app.post('/api/v1/auth/login', loginLimiter, (req, res, next) => { rejectIdentityFields(req.body); next(); }, auth.login);
  app.use(auth.load);
  app.get('/api/v1/auth/session', requireAuth, (req, res) => res.json({ authenticated: true, user: publicUser(req.auth.user), csrfToken: req.auth.csrfToken }));
  app.post('/api/v1/auth/logout', requireAuth, csrf, auth.logout);
  app.get('/api/v1/services', async (req, res) => {
    const [rows] = await pool.query(`SELECT ServiceID AS serviceId, ServiceName AS serviceName,
      Description AS description, CurrentPrice AS price, DurationMinutes AS durationMinutes,
      'service' AS category FROM Service WHERE ActiveFlag = 1 ORDER BY ServiceName`);
    res.json(rows);
  });
  app.get('/api/v1/staff', async (req, res) => {
    const params = [];
    let filter = '';
    if (req.query.serviceId) {
      filter = ' AND EXISTS (SELECT 1 FROM StaffService ss WHERE ss.StaffID = s.StaffID AND ss.ServiceID = ? AND ss.IsActive = 1)';
      params.push(id(req.query.serviceId, 'Service'));
    }
    if (req.query.locationId) { filter += ' AND s.LocationID = ?'; params.push(id(req.query.locationId, 'Location')); }
    const [rows] = await pool.execute(`SELECT s.StaffID AS staffId, CONCAT(u.FirstName, ' ', u.LastName) AS displayName,
      s.Specialty AS specialty, s.LocationID AS locationId FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID
      JOIN Location l ON l.LocationID = s.LocationID
      WHERE s.ActiveFlag = 1 AND u.AccountStatus = 'Active' AND l.ActiveFlag = 1 ${filter} ORDER BY s.StaffID`, params);
    res.json(rows);
  });
  app.get('/api/v1/locations', requireAuth, async (req, res) => {
    const user = req.auth.user;
    const [rows] = await pool.execute(`SELECT LocationID AS locationId, SalonName AS salonName, TimeZone AS timeZone
      FROM Location WHERE ActiveFlag = 1 ${user.role === 'Staff' ? 'AND LocationID = ?' : ''} ORDER BY LocationID`,
      user.role === 'Staff' ? [user.staffLocationId] : []);
    res.json(rows);
  });
  const metrics = async (req, res) => {
    const context = await locationContext(pool, req.auth.user, req.query);
    res.json(await getMetrics(pool, req.auth.user, context));
  };
  app.get('/api/v1/dashboard/daily', requireAuth, metrics);
  app.get('/api/v1/admin/overview', allow('Administrator'), metrics);
  app.get('/api/v1/customer/dashboard', allow('Customer'), metrics);
  app.get('/api/v1/dashboard/drilldown', requireAuth, async (req, res) => {
    const context = await locationContext(pool, req.auth.user, req.query);
    res.json(await getDrilldown(pool, req.auth.user, context, req.query));
  });
  app.get('/api/v1/metadata/screens/:screenKey', requireAuth, async (req, res) => {
    res.json(await getScreen(pool, req.auth, req.params.screenKey, req.query, req.query.appointmentId));
  });
  const appointments = async (req, res) => {
    const context = await locationContext(pool, req.auth.user, req.query);
    res.json(await getAppointments(pool, req.auth.user, context, req.query));
  };
  app.get('/api/v1/appointments', requireAuth, appointments);
  app.get('/api/v1/staff/schedule', allow('Staff', 'Administrator'), appointments);

  async function ownedAppointment(req) {
    const appointmentId = id(req.params.id, 'Appointment');
    const scope = appointmentScope(req.auth.user);
    const [[row]] = await pool.execute(`SELECT a.AppointmentID, a.LocationID, a.StatusID FROM Appointment a
      WHERE a.AppointmentID = ? ${scope.sql}`, [appointmentId, ...scope.values]);
    if (!row) throw new HttpError(404, 'Appointment not found');
    return row;
  }
  app.get('/api/v1/appointments/:id/transitions', requireAuth, async (req, res) => {
    const screen = await getScreen(pool, req.auth, 'appointment-status', {}, req.params.id);
    res.json((screen.fields.find(f => f.fieldKey === 'status')?.options || []).map(o => ({ status: o.value, requiresReason: o.requiresReason })));
  });
  app.get('/api/v1/availability', allow('Customer', 'Administrator'), async (req, res) => {
    const serviceId = id(req.query.serviceId, 'Service'), day = date(req.query.date);
    const staffId = req.query.staffId ? id(req.query.staffId, 'Staff') : null;
    const locationId = id(req.query.locationId || '1', 'Location');
    const [staff] = await pool.execute('SELECT StaffID FROM Staff WHERE LocationID = ? AND ActiveFlag = 1', [locationId]);
    const allowedIds = new Set(staff.map(s => String(s.StaffID)));
    const rows = await withActor(pool, req.auth.sessionHash, async conn => {
      const [sets] = await conn.execute('CALL sp_GetAvailableSlots(?, ?, ?, ?)', [req.auth.user.userId, serviceId, day, staffId]);
      return sets[0];
    });
    res.json(rows.filter(row => allowedIds.has(String(row.StaffID))).map(row => ({
      staffId: row.StaffID, staffName: row.StaffName, startTime: row.StartDateTime.slice(11, 16),
      displayTime: `${row.StartDateTime.slice(11, 16)} · ${row.StaffName}`
    })));
  });
  app.post('/api/v1/appointments', allow('Customer', 'Administrator'), csrf, async (req, res) => {
    rejectIdentityFields(req.body);
    const user = req.auth.user;
    const customerId = user.role === 'Customer' ? user.customerId : id(req.body.customerId, 'Customer');
    if (user.role === 'Customer' && req.body.customerId != null && String(req.body.customerId) !== String(user.customerId)) {
      throw new HttpError(403, 'You can book only for your own account');
    }
    const bookingFields = { ...req.body, locationId: req.body.locationId || '1' };
    if (user.role === 'Customer') delete bookingFields.customerId;
    validateScreen(await getScreen(pool, req.auth, 'booking', bookingFields), bookingFields);
    const staffId = id(req.body.staffId, 'Staff'), serviceId = id(req.body.serviceId, 'Service');
    const context = await locationContext(pool, user, { locationId: req.body.locationId });
    const [[member]] = await pool.execute('SELECT StaffID FROM Staff WHERE StaffID = ? AND LocationID = ?', [staffId, context.location.locationId]);
    if (!member) throw new HttpError(400, 'Select a stylist at this salon location');
    const start = startDateTime(req.body.appointmentDate, req.body.startTime, context.location.timeZone);
    const notes = text(req.body.notes, 500, 'Notes');
    const appointmentId = await withActor(pool, req.auth.sessionHash, async conn => {
      await conn.execute('CALL sp_BookAppointment(?, ?, ?, ?, ?, ?, @hfs_new_appointment)',
        [user.userId, customerId, staffId, serviceId, start, notes]);
      const [[row]] = await conn.query('SELECT @hfs_new_appointment AS appointmentId');
      return row.appointmentId;
    });
    res.status(201).json({ appointmentId, persisted: true });
  });
  app.patch('/api/v1/appointments/:id/status', requireAuth, csrf, async (req, res) => {
    rejectIdentityFields(req.body);
    await ownedAppointment(req);
    validateScreen(await getScreen(pool, req.auth, 'appointment-status', req.body, req.params.id), req.body);
    const status = text(req.body.status, 30, 'Status', true), reason = text(req.body.reason, 500, 'Reason');
    if (req.auth.user.role === 'Customer' && status !== 'Cancelled') throw new HttpError(403, 'Customers can only cancel appointments');
    await withActor(pool, req.auth.sessionHash, conn => conn.execute('CALL sp_ChangeAppointmentStatus(?, ?, ?, ?)',
      [req.params.id, req.auth.user.userId, status, reason]));
    res.json({ appointmentId: req.params.id, status, persisted: true });
  });
  app.patch('/api/v1/appointments/:id/reschedule', requireAuth, csrf, async (req, res) => {
    rejectIdentityFields(req.body);
    const row = await ownedAppointment(req);
    const context = await locationContext(pool, req.auth.user, { locationId: row.LocationID });
    const start = startDateTime(req.body.appointmentDate, req.body.startTime, context.location.timeZone);
    await withActor(pool, req.auth.sessionHash, conn => conn.execute('CALL sp_RescheduleAppointment(?, ?, ?, ?, ?)',
      [req.params.id, req.auth.user.userId, start, req.body.staffId ? id(req.body.staffId, 'Staff') : null,
        text(req.body.reason, 500, 'Reason', true)]));
    res.json({ appointmentId: req.params.id, persisted: true });
  });
  app.get('/api/v1/audit', allow('Staff', 'Administrator'), async (req, res) => {
    res.json(await getAudit(pool, req.auth.user, req.query));
  });
  app.use('/api', (req, res) => res.status(404).json({ code: 'NOT_IMPLEMENTED', message: 'This endpoint is not part of the current milestone.' }));
  const protectedPages = {
    '/admin-dashboard.html': ['Administrator'], '/staff-dashboard.html': ['Staff'],
    '/customer-dashboard.html': ['Customer'], '/reports.html': ['Administrator'],
    '/audit.html': ['Staff', 'Administrator'], '/book.html': ['Customer', 'Administrator']
  };
  for (const [path, roles] of Object.entries(protectedPages)) {
    app.get(path, (req, res, next) => {
      res.set('Cache-Control', 'no-store');
      if (!req.auth) return res.redirect('/login.html');
      if (!roles.includes(req.auth.user.role)) return res.status(403).type('text').send('Your account cannot open this page.');
      next();
    });
  }
  app.get('/portal', requireAuth, (req, res) => res.redirect(dashboardRoutes[req.auth.user.role]));
  // Explicit allowlist prevents alternate spellings or encoded paths bypassing a page guard.
  const siteRoot = fileURLToPath(new URL('../hair-fix-salon-site/', import.meta.url));
  const pages = new Set(['/', '/index.html', '/services.html', '/login.html', ...Object.keys(protectedPages)]);
  app.use((req, res, next) => {
    if (!['GET', 'HEAD'].includes(req.method) || (!pages.has(req.path) && !/^\/assets\/[a-z0-9-]+\.(css|js)$/.test(req.path))) return res.sendStatus(404);
    next();
  });
  app.use(express.static(siteRoot, { dotfiles: 'deny', redirect: false, index: 'index.html' }));
  app.use((error, req, res, next) => {
    let status = error.status || 500, message = error.message, code = error.code || 'SERVER_ERROR';
    if (error.sqlState === '45000') { status = 409; code = 'BUSINESS_RULE'; message = error.sqlMessage; }
    else if (error.code === 'ER_DUP_ENTRY') { status = 409; code = 'CONFLICT'; message = 'That record already exists'; }
    else if (error.code === 'ER_LOCK_DEADLOCK' || error.code === 'ER_LOCK_WAIT_TIMEOUT') {
      status = 409; code = 'RETRY_TRANSACTION'; message = 'The appointment changed while you were working. Refresh and try again.';
    } else if (error.type === 'entity.parse.failed') { status = 400; code = 'INVALID_JSON'; message = 'Request body must be valid JSON'; }
    else if (error.code === 'ECONNREFUSED' || error.code === 'ETIMEDOUT' || error.code === 'PROTOCOL_CONNECTION_LOST') {
      status = 503; message = 'The database is unavailable. Please try again.'; code = 'DATABASE_UNAVAILABLE';
    } else if (status >= 500) message = 'The server could not complete the request.';
    res.locals.errorCode = code;
    res.status(status).json({ code, message, requestId: req.requestId });
  });
  return app;
}
