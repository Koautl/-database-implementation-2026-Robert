import { HttpError, page } from './validation.js';
import { appointmentScope } from './dashboard.js';

export const metricLabels = {
  appointments: 'Appointments', scheduled: 'Scheduled', confirmed: 'Confirmed', inProgress: 'In progress',
  completed: 'Completed', cancelled: 'Cancelled', noShows: 'No-shows', charges: 'Collected charges',
  refunds: 'Refunds', netRevenue: 'Net revenue', activeStaff: 'Active staff',
  workingStaff: 'Staff available that day', availableQuarterHours: 'Open 15-minute intervals'
};
const statuses = { scheduled: 'Scheduled', confirmed: 'Confirmed', inProgress: 'In Progress',
  completed: 'Completed', cancelled: 'Cancelled', noShows: 'No-Show' };
const cols = names => names.map(([key, label, format]) => ({ key, label, format }));
const appointmentColumns = cols([['appointmentId', 'Appointment'], ['startDateTime', 'Start'],
  ['customerName', 'Customer'], ['staffName', 'Stylist'], ['serviceName', 'Service'],
  ['status', 'Status'], ['bookedPrice', 'Booked price', 'money'], ['locationName', 'Location']]);
const joins = `FROM Appointment a JOIN AppointmentStatus ast ON ast.StatusID = a.StatusID
  JOIN Customer c ON c.CustomerID = a.CustomerID JOIN UserAccount cu ON cu.UserID = c.UserID
  JOIN Staff s ON s.StaffID = a.StaffID JOIN UserAccount su ON su.UserID = s.UserID
  JOIN Service sv ON sv.ServiceID = a.ServiceID JOIN Location l ON l.LocationID = a.LocationID`;

// Both cards and drill-downs use these exact predicates. SQL identifiers are fixed,
// never supplied by a browser or by editable metadata.
export function metricSpec(user, context, metric) {
  if (!Object.hasOwn(metricLabels, metric)) throw new HttpError(400, 'Unknown dashboard metric');
  const scope = appointmentScope(user);
  const params = [context.location.locationId, context.start, context.end, ...scope.values];
  if (metric === 'appointments' || Object.hasOwn(statuses, metric)) {
    let where = `WHERE a.LocationID = ? AND a.StartDateTime >= ? AND a.StartDateTime < ? ${scope.sql}`;
    if (statuses[metric]) { where += ' AND ast.StatusName = ?'; params.push(statuses[metric]); }
    return { cte: '', from: `${joins} ${where}`, params, order: 'a.StartDateTime, a.AppointmentID',
      select: `a.AppointmentID AS appointmentId, a.StartDateTime AS startDateTime,
        CONCAT(cu.FirstName, ' ', cu.LastName) AS customerName, CONCAT(su.FirstName, ' ', su.LastName) AS staffName,
        sv.ServiceName AS serviceName, ast.StatusName AS status, a.BookedPrice AS bookedPrice, l.SalonName AS locationName`,
      aggregate: 'COUNT(*)', columns: appointmentColumns, unit: 'records' };
  }
  if (['charges', 'refunds', 'netRevenue'].includes(metric)) {
    let where = `WHERE a.LocationID = ? AND p.TransactionDate >= ? AND p.TransactionDate < ?
      ${scope.sql} AND p.PaymentStatus = 'Succeeded' AND p.TransactionType IN ('Charge', 'Refund')`;
    if (metric !== 'netRevenue') { where += ' AND p.TransactionType = ?'; params.push(metric === 'charges' ? 'Charge' : 'Refund'); }
    const contribution = metric === 'netRevenue' ? "CASE WHEN p.TransactionType = 'Refund' THEN -p.Amount ELSE p.Amount END" : 'p.Amount';
    return { cte: '', from: `${joins} JOIN PaymentTransaction p ON p.AppointmentID = a.AppointmentID ${where}`, params,
      order: 'p.TransactionDate, p.TransactionID', select: `p.TransactionID AS transactionId, p.TransactionDate AS transactionDate,
        a.AppointmentID AS appointmentId, CONCAT(cu.FirstName, ' ', cu.LastName) AS customerName,
        CONCAT(su.FirstName, ' ', su.LastName) AS staffName, sv.ServiceName AS serviceName,
        p.TransactionType AS transactionType, p.PaymentStatus AS paymentStatus, p.Amount AS amount,
        ${contribution} AS contribution, l.SalonName AS locationName`, aggregate: `COALESCE(SUM(${contribution}), 0)`, unit: 'money',
      columns: cols([['transactionId', 'Transaction'], ['transactionDate', 'Payment time'], ['appointmentId', 'Appointment'],
        ['customerName', 'Customer'], ['staffName', 'Stylist'], ['serviceName', 'Service'], ['transactionType', 'Type'],
        ['paymentStatus', 'Payment status'], ['amount', 'Amount', 'money'], ['contribution', 'Metric contribution', 'money'], ['locationName', 'Location']]) };
  }
  if (user.role === 'Customer') throw new HttpError(403, 'Staff capacity is not available to customer accounts');
  const staffFilter = user.role === 'Staff' ? ' AND s.StaffID = ?' : '';
  const staffParams = user.role === 'Staff' ? [user.staffId] : [];
  const staffColumns = cols([['staffId', 'Staff ID'], ['staffName', 'Staff member'], ['locationName', 'Location']]);
  if (metric === 'activeStaff') return { cte: '',
    from: `FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID JOIN Location l ON l.LocationID = s.LocationID
      WHERE s.ActiveFlag = 1 AND u.AccountStatus = 'Active' AND s.LocationID = ? ${staffFilter}`,
    params: [context.location.locationId, ...staffParams], order: 's.StaffID',
    select: "s.StaffID AS staffId, CONCAT(u.FirstName, ' ', u.LastName) AS staffName, l.SalonName AS locationName",
    aggregate: 'COUNT(*)', columns: staffColumns, unit: 'records' };
  const cte = `WITH RECURSIVE ticks AS (SELECT 0 AS n UNION ALL SELECT n + 15 FROM ticks WHERE n < 1425),
    available AS (SELECT s.StaffID AS staffId, CONCAT(u.FirstName, ' ', u.LastName) AS staffName,
      l.SalonName AS locationName, TIMESTAMP(?) + INTERVAL ticks.n MINUTE AS slotStart
      FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID JOIN Location l ON l.LocationID = s.LocationID CROSS JOIN ticks
      WHERE s.LocationID = ? AND s.ActiveFlag = 1 AND u.AccountStatus = 'Active' ${staffFilter}
      AND fn_IsStaffAvailable(s.StaffID, TIMESTAMP(?) + INTERVAL ticks.n MINUTE, TIMESTAMP(?) + INTERVAL (ticks.n + 15) MINUTE))`;
  const capacityParams = [context.date, context.location.locationId, ...staffParams, context.date, context.date];
  if (metric === 'workingStaff') return { cte,
    from: 'FROM (SELECT DISTINCT staffId, staffName, locationName FROM available) workers', params: capacityParams,
    select: 'staffId, staffName, locationName', order: 'staffId', aggregate: 'COUNT(*)', columns: staffColumns, unit: 'records' };
  return { cte, from: `FROM available WHERE NOT EXISTS (SELECT 1 FROM Appointment a
    JOIN AppointmentStatus st ON st.StatusID = a.StatusID WHERE a.StaffID = available.staffId
    AND st.StatusName <> 'Cancelled' AND available.slotStart < a.EndDateTime
    AND available.slotStart + INTERVAL 15 MINUTE > a.StartDateTime)`, params: capacityParams,
    select: 'staffId, staffName, locationName, slotStart, slotStart + INTERVAL 15 MINUTE AS slotEnd',
    order: 'slotStart, staffId', aggregate: 'COUNT(*)', unit: 'records',
    columns: [...staffColumns, ...cols([['slotStart', 'Interval start'], ['slotEnd', 'Interval end']])] };
}

export async function metricTotal(connection, spec) {
  const [[row]] = await connection.execute(`${spec.cte} SELECT COUNT(*) AS totalCount, ${spec.aggregate} AS value ${spec.from}`, spec.params);
  return { totalCount: Number(row.totalCount), value: Number(row.value) };
}

export async function getDrilldown(pool, user, context, query) {
  const metric = query.metric ?? 'appointments', spec = metricSpec(user, context, metric);
  const { limit, offset } = page(query);
  if (query.sort !== undefined && !['asc', 'desc'].includes(query.sort)) throw new HttpError(400, 'Sort must be asc or desc');
  const direction = query.sort === 'desc' ? 'DESC' : 'ASC';
  const connection = await pool.getConnection();
  try {
    await connection.query('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ');
    await connection.query('START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY');
    const totals = await metricTotal(connection, spec);
    const [items] = await connection.query(`${spec.cte} SELECT ${spec.select} ${spec.from}
      ORDER BY ${spec.order.split(', ').map(key => `${key} ${direction}`).join(', ')} LIMIT ? OFFSET ?`, [...spec.params, limit, offset]);
    await connection.commit();
    return { metric, title: metricLabels[metric], unit: spec.unit, columns: spec.columns, items, ...totals,
      limit, offset, hasMore: offset + items.length < totals.totalCount, sort: direction.toLowerCase(),
      date: context.date, location: context.location, scope: user.role, refreshedAt: new Date().toISOString() };
  } catch (error) { await connection.rollback(); throw error; }
  finally { connection.release(); }
}
