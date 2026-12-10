import { HttpError, date, id, page } from './validation.js';

export const auditEntities = ['Appointment', 'UserAccount', 'Customer', 'Staff', 'Service', 'StaffService',
  'StaffSchedule', 'PaymentTransaction', 'Location', 'AppointmentStatusTransition'];
const actions = new Set(['INSERT', 'UPDATE', 'DELETE']);
const columns = [['entityType', 'Entity'], ['entityId', 'Entity ID'], ['changeTime', 'Change time (UTC)'],
  ['changedBy', 'Changed by'], ['action', 'Action'], ['attributeName', 'Attribute'],
  ['oldValue', 'Old value'], ['newValue', 'New value'], ['validFrom', 'Valid from (UTC)'], ['validTo', 'Valid to (UTC)']
].map(([key, label]) => ({ key, label }));

function optionalId(value, name) {
  if (value == null || value === '') return null;
  return id(value, name);
}

export function auditQuery(user, query = {}) {
  if (!user || !['Staff', 'Administrator'].includes(user.role)) throw new HttpError(403, 'Your account cannot view the audit history');
  if (user.role === 'Staff' && !user.staffLocationId) throw new HttpError(403, 'Your staff profile has no salon location');
  for (const key of ['locationId', 'role', 'roleId', 'userId', 'actorId', 'actorUserId']) {
    if (Object.hasOwn(query, key)) throw new HttpError(400, 'Identity and location come from your session. Filter the actor with changedBy.');
  }
  const entityType = query.entityType == null || query.entityType === '' ? null : String(query.entityType);
  if (entityType && !auditEntities.includes(entityType)) throw new HttpError(400, 'Unknown audit entity');
  const entityId = query.entityId == null || query.entityId === '' ? null : String(query.entityId);
  if (entityId && !/^[1-9]\d{0,14}(?::[1-9]\d{0,14})?$/.test(entityId)) throw new HttpError(400, 'Entity ID must be a positive ID');
  const from = query.from ? date(query.from) : null;
  const to = query.to ? date(query.to) : null;
  if (from && to && to < from) throw new HttpError(400, 'The end date must be on or after the start date');
  const action = query.action == null || query.action === '' ? null : String(query.action);
  if (action && !actions.has(action)) throw new HttpError(400, 'Action must be INSERT, UPDATE, or DELETE');
  const attribute = query.attribute == null || query.attribute === '' ? null : String(query.attribute);
  if (attribute && attribute !== '(record)' && !/^[A-Za-z][A-Za-z0-9]{0,63}$/.test(attribute)) {
    throw new HttpError(400, 'Attribute name is not valid');
  }
  const changedBy = optionalId(query.changedBy, 'Changed by');
  const { limit, offset } = page(query);
  const clauses = ['1 = 1'];
  const params = [];
  if (entityType) { clauses.push('EntityType = ?'); params.push(entityType); }
  if (entityId) { clauses.push('EntityID = ?'); params.push(entityId); }
  if (from) { clauses.push('ChangeTime >= ?'); params.push(`${from} 00:00:00`); }
  if (to) { clauses.push('ChangeTime < DATE_ADD(?, INTERVAL 1 DAY)'); params.push(`${to} 00:00:00`); }
  if (action) { clauses.push('ChangeAction = ?'); params.push(action); }
  if (attribute) { clauses.push('AttributeName = ?'); params.push(attribute); }
  if (changedBy) { clauses.push('ChangedByUserID = ?'); params.push(changedBy); }
  if (user.role === 'Staff') {
    const locationId = user.staffLocationId;
    clauses.push(`(
      ScopeLocationID = ?
      OR EntityType IN ('Service', 'AppointmentStatusTransition')
      OR (EntityType = 'Customer' AND (
        EXISTS (SELECT 1 FROM Appointment a WHERE a.CustomerID = CAST(EntityID AS UNSIGNED) AND a.LocationID = ?)
        OR EXISTS (SELECT 1 FROM AppointmentVersion av WHERE av.CustomerID = CAST(EntityID AS UNSIGNED) AND av.LocationID = ?)
      ))
      OR (EntityType = 'UserAccount' AND (
        EXISTS (SELECT 1 FROM Staff s WHERE s.UserID = CAST(EntityID AS UNSIGNED) AND s.LocationID = ?)
        OR EXISTS (SELECT 1 FROM StaffVersion sv WHERE sv.UserID = CAST(EntityID AS UNSIGNED) AND sv.LocationID = ? AND sv.ValidTo IS NULL)
        OR EXISTS (SELECT 1 FROM Customer c JOIN Appointment a ON a.CustomerID = c.CustomerID
          WHERE c.UserID = CAST(EntityID AS UNSIGNED) AND a.LocationID = ?)
      ))
    )`);
    params.push(locationId, locationId, locationId, locationId, locationId, locationId);
  }
  return { sql: clauses.join(' AND '), params, limit, offset,
    filters: { entityType, entityId, from, to, action, attribute, changedBy } };
}

export async function getAudit(pool, user, query) {
  const parsed = auditQuery(user, query);
  const connection = await pool.getConnection();
  try {
    await connection.query('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ');
    await connection.query('START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY');
    const [[count]] = await connection.query(`SELECT COUNT(*) AS totalCount FROM vw_TemporalAudit WHERE ${parsed.sql}`, parsed.params);
    const [items] = await connection.query(`SELECT EntityType AS entityType, EntityID AS entityId, ChangeTime AS changeTime,
      ChangedBy AS changedBy, ChangeAction AS action, AttributeName AS attributeName, OldValue AS oldValue,
      NewValue AS newValue, ValidFrom AS validFrom, ValidTo AS validTo, VersionID AS versionId
      FROM vw_TemporalAudit WHERE ${parsed.sql}
      ORDER BY ChangeTime DESC, EntityType ASC, VersionID DESC, AttributeName ASC LIMIT ? OFFSET ?`,
      [...parsed.params, parsed.limit, parsed.offset]);
    await connection.commit();
    const totalCount = Number(count.totalCount);
    return { title: 'Temporal audit', columns, items, totalCount, limit: parsed.limit, offset: parsed.offset,
      hasMore: parsed.offset + items.length < totalCount, filters: parsed.filters, scope: user.role,
      refreshedAt: new Date().toISOString() };
  } catch (error) {
    await connection.rollback();
    throw error;
  } finally { connection.release(); }
}
