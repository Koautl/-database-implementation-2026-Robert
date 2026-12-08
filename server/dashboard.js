import { DateTime } from 'luxon';
import { metricLabels, metricSpec, metricTotal } from './drilldown.js';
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
  const connection = await pool.getConnection();
  try {
    await connection.query('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ');
    await connection.query('START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY');
    const metrics = {};
    for (const metric of Object.keys(metricLabels)) {
      if (user.role === 'Customer' && ['activeStaff', 'workingStaff', 'availableQuarterHours'].includes(metric)) continue;
      metrics[metric] = (await metricTotal(connection, metricSpec(user, context, metric))).value;
    }
    await connection.commit();
    return { date: context.date, location: context.location, metrics, refreshedAt: new Date().toISOString(), scope: user.role };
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
