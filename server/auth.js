import { cookieToken, randomToken, sha256, sameToken, verifyPassword, hashPassword } from './security.js';
import { HttpError } from './validation.js';

export const dashboardRoutes = { Customer: '/customer-dashboard.html', Staff: '/staff-dashboard.html', Administrator: '/admin-dashboard.html' };
const userSelect = `SELECT u.UserID AS userId, u.Email AS email, u.FirstName AS firstName,
  u.LastName AS lastName, u.PasswordHash AS passwordHash, u.AccountStatus AS accountStatus,
  r.RoleName AS role, c.CustomerID AS customerId, c.ProfileStatus AS profileStatus,
  c.Phone AS phone, s.StaffID AS staffId, s.ActiveFlag AS staffActive, s.LocationID AS staffLocationId
  FROM UserAccount u JOIN Role r ON r.RoleID = u.RoleID
  LEFT JOIN Customer c ON c.UserID = u.UserID LEFT JOIN Staff s ON s.UserID = u.UserID`;

export function publicUser(user) {
  const { passwordHash, accountStatus, profileStatus, staffActive, ...safe } = user;
  return { ...safe, dashboardUrl: dashboardRoutes[user.role] };
}

function usable(user) {
  return user && user.accountStatus === 'Active' && dashboardRoutes[user.role] &&
    (user.role !== 'Customer' || (user.customerId && user.profileStatus === 'Active')) &&
    (user.role !== 'Staff' || (user.staffId && user.staffActive));
}

export async function buildAuth(pool, config) {
  // Equal-cost password work for an unknown email or seed placeholder.
  const dummyHash = await hashPassword(randomToken());
  const cookieOptions = { httpOnly: true, sameSite: 'strict', secure: config.secureCookie, path: '/' };
  async function load(req, res, next) {
    const token = cookieToken(req);
    if (token) {
      const sessionHash = sha256(token);
      const [[session]] = await pool.execute(`SELECT UserID, CsrfToken FROM WebSession
        WHERE SessionHash = ? AND ExpiresAt > UTC_TIMESTAMP(6)`, [sessionHash]);
      if (session) {
        const [[user]] = await pool.execute(`${userSelect} WHERE u.UserID = ?`, [session.UserID]);
        const [[valid]] = await pool.execute('SELECT 1 AS ok FROM WebSession WHERE SessionHash = ? AND AuthVersion = ?',
          [sessionHash, sha256(user?.passwordHash || '')]);
        if (usable(user) && valid) req.auth = { user, sessionHash, csrfToken: session.CsrfToken };
        else await pool.execute('DELETE FROM WebSession WHERE SessionHash = ?', [sessionHash]);
      }
    }
    next();
  }
  async function login(req, res) {
    const { email, password } = req.body || {};
    if (typeof email !== 'string' || email.length > 254 || typeof password !== 'string' || password.length > 256) {
      throw new HttpError(400, 'Enter your email and password');
    }
    const [[user]] = await pool.execute(`${userSelect} WHERE u.Email = ?`, [email.trim().toLowerCase()]);
    const encoded = user?.passwordHash?.startsWith('scrypt$') ? user.passwordHash : dummyHash;
    const matches = await verifyPassword(password, encoded);
    if (!matches || !usable(user)) throw new HttpError(401, 'Email or password is incorrect');
    const token = randomToken(), csrfToken = randomToken();
    const oldToken = cookieToken(req);
    if (oldToken) await pool.execute('DELETE FROM WebSession WHERE SessionHash = ?', [sha256(oldToken)]);
    await pool.execute('DELETE FROM WebSession WHERE ExpiresAt <= UTC_TIMESTAMP(6)');
    await pool.execute(`INSERT INTO WebSession (SessionHash, UserID, CsrfToken, AuthVersion, ExpiresAt)
      VALUES (?, ?, ?, ?, DATE_ADD(UTC_TIMESTAMP(6), INTERVAL ? HOUR))`,
      [sha256(token), user.userId, csrfToken, sha256(user.passwordHash), config.sessionHours]);
    res.cookie('hfs_session', token, { ...cookieOptions, maxAge: config.sessionHours * 3600000 });
    req.auth = { user };
    res.json({ authenticated: true, user: publicUser(user), csrfToken });
  }
  async function logout(req, res) {
    await pool.execute('DELETE FROM WebSession WHERE SessionHash = ?', [req.auth.sessionHash]);
    res.clearCookie('hfs_session', cookieOptions).status(204).end();
  }
  return { load, login, logout };
}
export function requireAuth(req, res, next) {
  if (!req.auth) throw new HttpError(401, 'Please sign in');
  next();
}
export const allow = (...roles) => (req, res, next) => {
  requireAuth(req, res, () => {});
  if (!roles.includes(req.auth.user.role)) throw new HttpError(403, 'Your account cannot access this operation');
  next();
};
export function csrf(req, res, next) {
  if (!sameToken(req.get('X-CSRF-Token'), req.auth?.csrfToken)) throw new HttpError(403, 'Refresh the page before trying again');
  next();
}
