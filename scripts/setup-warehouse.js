import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { DuckDBInstance } from '@duckdb/node-api';

const expected = ['DimAppointmentStatus', 'DimCustomer', 'DimDate', 'DimLocation', 'DimService', 'DimStaff',
  'EtlControl', 'FactAppointment', 'FactPayment'];
const databasePath = fileURLToPath(new URL('../warehouse/hair_fix_warehouse.duckdb', import.meta.url));

function statements(sql) {
  return sql.split('\n').filter(line => !line.trim().startsWith('--')).join('\n')
    .split(';').map(statement => statement.trim()).filter(Boolean);
}

await mkdir(fileURLToPath(new URL('../warehouse/', import.meta.url)), { recursive: true });
const instance = await DuckDBInstance.create(databasePath);
const connection = await instance.connect();
try {
  const source = await readFile(new URL('../warehouse/star.sql', import.meta.url), 'utf8');
  for (const statement of statements(source)) await connection.run(statement);
  const version = (await connection.runAndReadAll('SELECT version() AS engine_version')).getRowObjectsJS()[0].engine_version;
  const tables = (await connection.runAndReadAll(`SELECT table_name FROM duckdb_tables()
    WHERE schema_name = 'main' AND NOT internal ORDER BY table_name`)).getRowObjectsJS().map(row => row.table_name);
  const missing = expected.filter(name => !tables.includes(name));
  if (!String(version).startsWith('v') || missing.length) {
    throw new Error(missing.length ? `Warehouse is missing ${missing.join(', ')}` : 'The catalog query did not return a DuckDB version');
  }
  console.log(`DuckDB ${version}`);
  console.log(`Warehouse file: ${databasePath}`);
  console.log('Tables in the DuckDB catalog:');
  for (const name of tables) {
    const count = (await connection.runAndReadAll(`SELECT COUNT(*) AS n FROM ${name}`)).getRowObjectsJS()[0].n;
    console.log(`  ${name}: ${count} rows`);
  }
  console.log('These tables are in DuckDB, not in the MySQL database hair_fix_salon.');
} finally {
  connection.closeSync();
  instance.closeSync();
}
