import { getConfig } from './config.js';
import { createPool } from './database.js';
import { createApp } from './app.js';
const config = getConfig();
const pool = createPool(config);
try {
  await pool.query('SELECT 1 FROM WebSession LIMIT 1');
  const app = await createApp({ pool, config });
  const server = app.listen(config.port, config.host, () => console.log(`Hair Fix Salon: ${config.origin}`));
  server.on('error', async error => { console.error('Server could not start:', error.code); await pool.end(); process.exitCode = 1; });
  for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => {
    server.close(async () => { await pool.end(); process.exit(0); });
  });
} catch (error) {
  console.error(`Startup failed (${error.code || 'configuration'}). Check .env, MySQL, and npm run setup:web.`);
  await pool.end();
  process.exitCode = 1;
}
