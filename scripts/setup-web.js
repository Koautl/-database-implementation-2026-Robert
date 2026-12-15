import mysql from 'mysql2/promise';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { hashPassword } from '../server/security.js';
import { getConfig } from '../server/config.js';

function currentGitCommit() {
  try {
    const hash = execFileSync('git', ['rev-parse', '--short', 'HEAD'], {
      cwd: fileURLToPath(new URL('..', import.meta.url)),
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore']
    }).trim();
    return hash || 'unknown';
  } catch {
    return 'unknown';
  }
}

const config = getConfig();
const demoPassword = process.env.DEMO_PASSWORD;
if (demoPassword && (demoPassword.startsWith('choose-') || demoPassword.length < 12 || demoPassword.length > 256)) {
  throw new Error('Choose a DEMO_PASSWORD with 12–256 characters, or leave it unset');
}
if (config.db.database !== 'hair_fix_salon') throw new Error('The supplied ODS migration targets hair_fix_salon');
const host = process.env.DB_ACCOUNT_HOST || 'localhost';
if (!/^[a-zA-Z0-9.%:_-]+$/.test(host)) throw new Error('Invalid DB_ACCOUNT_HOST');
const account = `'hfs_web'@${mysql.escape(host)}`;
const connection = await mysql.createConnection({ ...config.db,
  user: process.env.SETUP_DB_USER || 'root', password: process.env.SETUP_DB_PASSWORD || '', multipleStatements: false });
try {
  const [[version]] = await connection.query('SELECT VERSION() AS version');
  if (!/^8\./.test(version.version) || /MariaDB/i.test(version.version)) throw new Error('Use MySQL 8.x, not MariaDB');
  const [[tz]] = await connection.query("SELECT CONVERT_TZ(UTC_TIMESTAMP(), '+00:00', 'America/New_York') AS salon_now");
  if (!tz.salon_now) throw new Error('Load the MySQL named time-zone tables before setup; see TASKS_1_2_3_README.md');
  const gitCommit = currentGitCommit();
  await connection.query(`CREATE TABLE IF NOT EXISTS SchemaVersion (
    Version    SMALLINT UNSIGNED NOT NULL,
    ScriptName VARCHAR(64)       NOT NULL,
    Checksum   CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    AppliedAt  DATETIME(6)       NOT NULL,
    GitCommit  VARCHAR(40)       NULL,
    PRIMARY KEY (Version)
  ) ENGINE = InnoDB`);
  const [[setupLock]] = await connection.query("SELECT GET_LOCK('hair_fix_schema_setup',0) acquired");
  if (Number(setupLock.acquired) !== 1) throw new Error('Another schema setup is running');
  const migrations = ['001_web_sessions.sql', '002_screen_metadata.sql', '003_temporal_history.sql', '004_region_and_cost.sql', '005_integrity.sql', '006_salon_time.sql', '007_booking_guards.sql', '008_payment_lock.sql'];
  // Validate ALL applied scripts before executing any pending migration.
  const [applied] = await connection.query('SELECT Version,ScriptName,Checksum FROM SchemaVersion');
  for (const record of applied) {
    const name = migrations.find(m => Number(m.slice(0,3)) === Number(record.Version));
    if (!name || name !== record.ScriptName) throw new Error(`Unknown applied migration ${record.Version}; use the matching release`);
    const bytes = await readFile(new URL('../schema/migrations/' + name, import.meta.url), 'utf8');
    if (createHash('sha256').update(bytes).digest('hex') !== record.Checksum)
      throw new Error(`Applied migration checksum mismatch: ${name}. Restore the original file and add a new numbered migration; no migrations were applied.`);
  }
  if (!applied.some(r => Number(r.Version) === 7)) {
    for (const key of ['StaffID','CustomerID']) {
      const [[bad]] = await connection.query(`SELECT COUNT(*) n FROM (
        SELECT a.StartDateTime,MAX(a.EndDateTime) OVER(PARTITION BY a.${key} ORDER BY a.StartDateTime,a.AppointmentID ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) previousEnd
        FROM Appointment a JOIN AppointmentStatus s USING(StatusID) WHERE s.StatusName<>'Cancelled'
      ) intervals WHERE StartDateTime<previousEnd`);
      if (Number(bad.n)) throw new Error(`Existing ${key} booking overlaps (${bad.n}) block migration 007. No business rows were changed. Correct approved data separately, or recreate only a disposable legacy demo database.`);
    }
  }
  for (const migration of migrations) {
  const scriptVersion = Number(migration.slice(0, 3));
  if (!Number.isInteger(scriptVersion) || scriptVersion < 1) throw new Error(`Migration name must start with a number: ${migration}`);
  const source = await readFile(new URL('../schema/migrations/' + migration, import.meta.url), 'utf8');
  const checksum = createHash('sha256').update(source).digest('hex');
  const [[recorded]] = await connection.execute('SELECT Checksum FROM SchemaVersion WHERE Version = ?', [scriptVersion]);
  if (recorded?.Checksum === checksum) continue;
  if (recorded) throw new Error(`Applied migration changed during setup: ${migration}`);
  let delimiter = ';', buffer = '';
  for (const line of source.split('\n')) {
    if (line.startsWith('DELIMITER ')) { delimiter = line.slice(10).trim(); continue; }
    if (!buffer && (line.trim().startsWith('--') || !line.trim())) continue;
    buffer += `${line}\n`;
    if (buffer.trimEnd().endsWith(delimiter)) {
      await connection.query(buffer.trimEnd().slice(0, -delimiter.length));
      buffer = '';
    }
  }
  if (buffer.trim()) throw new Error(`Incomplete migration statement in ${migration}`);
  await connection.execute(`INSERT INTO SchemaVersion (Version, ScriptName, Checksum, AppliedAt, GitCommit)
    VALUES (?, ?, ?, UTC_TIMESTAMP(6), ?) AS incoming
    ON DUPLICATE KEY UPDATE ScriptName = incoming.ScriptName, Checksum = incoming.Checksum,
      AppliedAt = incoming.AppliedAt, GitCommit = incoming.GitCommit`,
    [scriptVersion, migration, checksum, gitCommit]);
  }
  // MySQL has no CREATE INDEX IF NOT EXISTS. Check exact names before creating.
  const indexes = [
    ['Appointment', 'idx_Web_LocationStartID', 'LocationID, StartDateTime, AppointmentID'],
    ['Appointment', 'idx_Web_LocationStatusStartID', 'LocationID, StatusID, StartDateTime, AppointmentID'],
    ['PaymentTransaction', 'idx_Web_PaymentStatusDateID', 'PaymentStatus, TransactionDate, TransactionID'],
    ['Staff', 'idx_Web_StaffLocationActive', 'LocationID, ActiveFlag, StaffID']
  ];
  for (const [table, name, columns] of indexes) {
    const [[row]] = await connection.execute('SELECT COUNT(*) AS n FROM information_schema.statistics WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND INDEX_NAME = ?', ['hair_fix_salon', table, name]);
    if (!Number(row.n)) await connection.query(`CREATE INDEX ${name} ON ${table} (${columns})`);
  }
  await connection.query(`CREATE USER IF NOT EXISTS ${account} IDENTIFIED BY ?`, [config.db.password]);
  await connection.query(`ALTER USER ${account} IDENTIFIED BY ?`, [config.db.password]);
  await connection.query(`REVOKE ALL PRIVILEGES, GRANT OPTION FROM ${account}`);
  for (const table of ['Role', 'Location', 'AppointmentStatus', 'AppointmentStatusTransition', 'UserAccount',
    'Customer', 'Staff', 'Service', 'ServiceCost', 'StaffService', 'StaffSchedule', 'Appointment', 'PaymentTransaction',
    'ScreenDefinition', 'INDICATOR', 'VALUE',
    'LocationVersion', 'CustomerVersion', 'StaffVersion', 'ServiceVersion', 'StaffServiceVersion',
    'StaffScheduleVersion', 'AppointmentStatusTransitionVersion', 'AppointmentVersion', 'PaymentTransactionVersion']) {
    await connection.query(`GRANT SELECT ON hair_fix_salon.\`${table}\` TO ${account}`);
  }
  await connection.query(`GRANT SELECT ON hair_fix_salon.vw_TemporalAudit TO ${account}`);
  await connection.query(`GRANT SELECT, INSERT, DELETE ON hair_fix_salon.WebSession TO ${account}`);
  for (const procedure of ['sp_GetAvailableSlots', 'sp_BookAppointment', 'sp_RescheduleAppointment',
    'sp_CancelAppointment', 'sp_ChangeAppointmentStatus']) {
    await connection.query(`GRANT EXECUTE ON PROCEDURE hair_fix_salon.${procedure} TO ${account}`);
  }
  await connection.query(`GRANT EXECUTE ON FUNCTION hair_fix_salon.fn_IsStaffAvailable TO ${account}`);
  let initialized = 0;
  if (demoPassword) {
    const [users] = await connection.query(`SELECT UserID, PasswordHash FROM UserAccount
      WHERE (Email LIKE '%@hairfix.example.test' OR Email LIKE '%@example.test')
      AND PasswordHash LIKE 'TEST_HASH_NOT_FOR_AUTHENTICATION_%'`);
    for (const user of users) {
      const hash = await hashPassword(demoPassword);
      await connection.execute('UPDATE UserAccount SET PasswordHash = ? WHERE UserID = ? AND PasswordHash = ?',
        [hash, user.UserID, user.PasswordHash]);
      initialized++;
    }
  }
  const [[schema]] = await connection.query('SELECT MAX(Version) AS schemaVersion FROM SchemaVersion');
  console.log(`Web setup complete on MySQL ${version.version}; schema version ${schema.schemaVersion}; git ${gitCommit}; initialized ${initialized} demo password(s).`);
  console.log('Existing business data and real password hashes were preserved.');
} catch (error) {
  // Database errors may include SQL containing credentials. Do not print that SQL.
  console.error(error.code ? `Web setup failed (${error.code}). Check the setup account privileges and ODS build.` : error.message);
  process.exitCode = 1;
} finally { await connection.end(); }
