import mysql from 'mysql2/promise';
export function createPool(config) { return mysql.createPool(config.db); }

// Always clear the request context on the SAME connection before returning it.
export async function withActor(pool, sessionHash, work) {
  const connection = await pool.getConnection();
  let reusable = true;
  try {
    await connection.query('SET @hfs_web_session_hash = ?, @hfs_new_appointment = NULL, @hfs_temporal_write = NULL', [sessionHash]);
    return await work(connection);
  } finally {
    try {
      await connection.rollback();
      await connection.query('SET @hfs_web_session_hash = NULL, @hfs_new_appointment = NULL, @hfs_temporal_write = NULL');
    } catch { reusable = false; connection.destroy(); }
    if (reusable) connection.release();
  }
}
