import { DateTime } from 'luxon';
import { HttpError, id, date, page } from './validation.js';

export async function locationContext(pool, user, query) {
  const locationId = id(query.locationId || user.staffLocationId || '1', 'Location');
  if (user.role === 'Staff' && String(user.staffLocationId) !== locationId) throw new HttpError(403, 'Use your assigned salon location');
  const [[location]] = await pool.execute('SELECT LocationID AS locationId, SalonName AS salonName, TimeZone AS timeZone FROM Location WHERE LocationID = ? AND ActiveFlag = 1', [locationId]);
  if (!location) throw new HttpError(404, 'Salon location not found');
  const now = DateTime.now().setZone(location.timeZone);
  if (!now.isValid) throw new HttpError(503, 'Salon time zone is not configured correctly');
  const day = query.date === undefined ? now.toISODate() : date(query.date);
  return { location, date: day, start: `${day} 00:00:00`, end: `${DateTime.fromISO(day).plus({ days: 1 }).toISODate()} 00:00:00` };
}

export function appointmentScope(user) {
  if (user.role === 'Customer') return { sql: ' AND a.CustomerID = ?', values: [user.customerId] };
  if (user.role === 'Staff') return { sql: ' AND a.StaffID = ?', values: [user.staffId] };
  return { sql: '', values: [] };
}

export async function getMetrics(pool, user, context) {
  const { start, end, date: day, location } = context;
  const scope = appointmentScope(user);
  const connection = await pool.getConnection();
  try {
    await connection.query('START TRANSACTION READ ONLY');
    const [[counts]] = await connection.execute(`SELECT COUNT(*) AS appointments,
      COALESCE(SUM(st.StatusName = 'Scheduled'), 0) AS scheduled,
      COALESCE(SUM(st.StatusName = 'Confirmed'), 0) AS confirmed,
      COALESCE(SUM(st.StatusName = 'In Progress'), 0) AS inProgress,
      COALESCE(SUM(st.StatusName = 'Completed'), 0) AS completed,
      COALESCE(SUM(st.StatusName = 'Cancelled'), 0) AS cancelled,
      COALESCE(SUM(st.StatusName = 'No-Show'), 0) AS noShows,
      COALESCE(SUM(CASE WHEN st.StatusName <> 'Cancelled' THEN a.BookedDurationMinutes ELSE 0 END), 0) AS bookedMinutes
      FROM Appointment a JOIN AppointmentStatus st ON st.StatusID = a.StatusID
      WHERE a.LocationID = ? AND a.StartDateTime >= ? AND a.StartDateTime < ? ${scope.sql}`,
      [location.locationId, start, end, ...scope.values]);
    const [[money]] = await connection.execute(`SELECT
      COALESCE(SUM(CASE WHEN p.TransactionType = 'Charge' THEN p.Amount ELSE 0 END), 0) AS charges,
      COALESCE(SUM(CASE WHEN p.TransactionType = 'Refund' THEN p.Amount ELSE 0 END), 0) AS refunds
      FROM PaymentTransaction p JOIN Appointment a ON a.AppointmentID = p.AppointmentID
      WHERE p.PaymentStatus = 'Succeeded' AND a.LocationID = ?
      AND p.TransactionDate >= ? AND p.TransactionDate < ? ${scope.sql}`,
      [location.locationId, start, end, ...scope.values]);
    let capacity = {};
    if (user.role !== 'Customer') {
      const staffFilter = user.role === 'Staff' ? ' AND s.StaffID = ?' : '';
      const staffParams = user.role === 'Staff' ? [user.staffId] : [];
      const [[staff]] = await connection.execute(`SELECT COUNT(*) AS activeStaff FROM Staff s
        JOIN UserAccount u ON u.UserID = s.UserID WHERE s.ActiveFlag = 1 AND u.AccountStatus = 'Active'
        AND s.LocationID = ? ${staffFilter}`, [location.locationId, ...staffParams]);
      const [[slots]] = await connection.execute(`WITH RECURSIVE ticks AS (
        SELECT 0 AS n UNION ALL SELECT n + 15 FROM ticks WHERE n < 1425
      ), available AS (
        SELECT s.StaffID, TIMESTAMP(?) + INTERVAL ticks.n MINUTE AS slotStart
        FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID CROSS JOIN ticks
        WHERE s.LocationID = ? AND s.ActiveFlag = 1 AND u.AccountStatus = 'Active' ${staffFilter}
        AND fn_IsStaffAvailable(s.StaffID, TIMESTAMP(?) + INTERVAL ticks.n MINUTE,
          TIMESTAMP(?) + INTERVAL (ticks.n + 15) MINUTE)
      ) SELECT COUNT(DISTINCT StaffID) AS workingStaff,
        COALESCE(SUM(NOT EXISTS (SELECT 1 FROM Appointment a JOIN AppointmentStatus st ON st.StatusID = a.StatusID
          WHERE a.StaffID = available.StaffID AND st.StatusName <> 'Cancelled'
          AND available.slotStart < a.EndDateTime AND available.slotStart + INTERVAL 15 MINUTE > a.StartDateTime)), 0) AS availableQuarterHours
        FROM available`, [day, location.locationId, ...staffParams, day, day]);
      capacity = { ...staff, ...slots };
    }
    await connection.commit();
    const metrics = Object.fromEntries(Object.entries({ ...counts, ...money, ...capacity }).map(([key, value]) => [key, Number(value)]));
    // Money subtraction happens in SQL DECIMAL in reports; round the two daily DECIMAL totals here.
    metrics.netRevenue = Math.round((metrics.charges - metrics.refunds) * 100) / 100;
    return { date: day, location, metrics, refreshedAt: new Date().toISOString(), scope: user.role };
  } catch (error) { await connection.rollback(); throw error; }
  finally { connection.release(); }
}

export async function getAppointments(pool, user, context, query) {
  const { limit, offset } = page(query);
  const scope = appointmentScope(user);
  const params = [context.location.locationId, context.start, context.end, ...scope.values];
  const [rows] = await pool.query(`SELECT a.AppointmentID AS appointmentId, a.StartDateTime AS startDateTime,
    a.EndDateTime AS endDateTime, a.BookedPrice AS bookedPrice, ast.StatusName AS status,
    CONCAT(cu.FirstName, ' ', cu.LastName) AS customerName,
    CONCAT(su.FirstName, ' ', su.LastName) AS staffName, sv.ServiceName AS serviceName
    FROM Appointment a JOIN AppointmentStatus ast ON ast.StatusID = a.StatusID
    JOIN Customer c ON c.CustomerID = a.CustomerID JOIN UserAccount cu ON cu.UserID = c.UserID
    JOIN Staff s ON s.StaffID = a.StaffID JOIN UserAccount su ON su.UserID = s.UserID
    JOIN Service sv ON sv.ServiceID = a.ServiceID
    WHERE a.LocationID = ? AND a.StartDateTime >= ? AND a.StartDateTime < ? ${scope.sql}
    ORDER BY a.StartDateTime, a.AppointmentID LIMIT ? OFFSET ?`, [...params, limit + 1, offset]);
  return { items: rows.slice(0, limit), limit, offset, hasMore: rows.length > limit, date: context.date };
}
