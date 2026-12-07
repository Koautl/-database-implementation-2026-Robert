import { readFileSync } from 'node:fs';
export function getConfig(env = process.env) {
  const port = Number(env.PORT || 3000);
  const origin = new URL(env.APP_ORIGIN || `http://localhost:${port}`);
  const sessionHours = Number(env.SESSION_HOURS || 8);
  if (origin.pathname !== '/' || origin.search || origin.hash || origin.username || origin.password) {
    throw new Error('APP_ORIGIN must be an origin such as http://localhost:3000');
  }
  if (!['http:', 'https:'].includes(origin.protocol)) throw new Error('Invalid APP_ORIGIN protocol');
  if (env.NODE_ENV === 'production' && origin.protocol !== 'https:') {
    throw new Error('Production requires an HTTPS APP_ORIGIN');
  }
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid PORT');
  if (!Number.isInteger(sessionHours) || sessionHours < 1 || sessionHours > 24) throw new Error('SESSION_HOURS must be 1–24');
  const dbUser = env.DB_USER || 'hfs_web';
  if (dbUser !== 'hfs_web') throw new Error('Use the limited hfs_web database account, not root');
  if (!env.DB_PASSWORD || env.DB_PASSWORD.startsWith('replace-')) throw new Error('Set DB_PASSWORD in .env');
  const dbHost = env.DB_HOST || '127.0.0.1';
  const loopback = ['127.0.0.1', 'localhost', '::1'].includes(dbHost);
  if (!loopback && !env.DB_SSL_CA) throw new Error('Remote MySQL connections require DB_SSL_CA');
  return {
    port, host: env.HOST || '127.0.0.1', origin: origin.origin,
    secureCookie: origin.protocol === 'https:', sessionHours,
    db: {
      host: dbHost, port: Number(env.DB_PORT || 3306),
      allowPublicKeyRetrieval: loopback,
      ...(env.DB_SSL_CA ? { ssl: { ca: readFileSync(env.DB_SSL_CA, 'utf8'), rejectUnauthorized: true } } : {}),
      database: env.DB_NAME || 'hair_fix_salon', user: dbUser, password: env.DB_PASSWORD,
      waitForConnections: true, connectionLimit: 10, queueLimit: 100,
      dateStrings: true, timezone: 'Z', supportBigNumbers: true, bigNumberStrings: true,
      multipleStatements: false, connectTimeout: 5000
    }
  };
}
