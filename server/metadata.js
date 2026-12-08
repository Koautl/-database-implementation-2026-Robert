import { DateTime } from 'luxon';
import { HttpError, date, id } from './validation.js';
import { appointmentScope, locationContext } from './dashboard.js';
import { withActor } from './database.js';

const roleColumns = { Customer: 'CustomerAllowed', Staff: 'StaffAllowed', Administrator: 'AdministratorAllowed' };
const activePeriod = 'ActiveFlag = 1 AND EffectiveFrom <= UTC_TIMESTAMP() AND (EffectiveTo IS NULL OR EffectiveTo > UTC_TIMESTAMP())';

export async function getScreen(pool, auth, screenKey, values = {}, appointmentId) {
  const user = auth.user;
  const [[screen]] = await pool.execute('SELECT Title, AllowedRoles FROM ScreenDefinition WHERE ScreenKey = ? AND ActiveFlag = 1', [screenKey]);
  if (!screen) throw new HttpError(404, 'Screen metadata not found');
  if (!screen.AllowedRoles.includes(user.role)) throw new HttpError(403, 'This screen is not available to your role');
  const [rows] = await pool.execute(`SELECT FieldKey AS fieldKey, Label AS label, DataType AS dataType,
    RequiredFlag AS required, VisibleRoles AS visibleRoles, EditableRoles AS editableRoles,
    MinimumValue AS minimum, MaximumValue AS maximum, MaxLength AS maxLength, PatternRule AS pattern,
    ValueSource AS source, RequiredWhen AS requiredWhen, MinToday AS minToday
    FROM INDICATOR WHERE ScreenKey = ? AND ${activePeriod} ORDER BY DisplayOrder, FieldKey`, [screenKey]);
  const [allowedValues] = await pool.execute(`SELECT FieldKey AS fieldKey, ValueKey AS value, Label AS label
    FROM \`VALUE\` WHERE ScreenKey = ? AND ${activePeriod} ORDER BY DisplayOrder, ValueKey`, [screenKey]);
  const fields = rows.filter(f => f.visibleRoles.includes(user.role)).map(f => ({
    ...f, editable: f.editableRoles.includes(user.role), required: Boolean(f.required),
    minimum: f.minimum === null ? null : Number(f.minimum), maximum: f.maximum === null ? null : Number(f.maximum)
  }));
  let context;
  if (screenKey === 'booking') context = await locationContext(pool, user, { locationId: values.locationId });
  let transitions = [];
  if (screenKey === 'appointment-status') {
    const scope = appointmentScope(user);
    const [[row]] = await pool.execute(`SELECT a.StatusID FROM Appointment a WHERE a.AppointmentID = ? ${scope.sql}`,
      [id(appointmentId, 'Appointment'), ...scope.values]);
    if (!row) throw new HttpError(404, 'Appointment not found');
    const [options] = await pool.execute(`SELECT s.StatusName AS value, t.RequiresReason AS requiresReason
      FROM AppointmentStatusTransition t JOIN AppointmentStatus s ON s.StatusID = t.ToStatusID
      WHERE t.FromStatusID = ? AND t.${roleColumns[user.role]} = 1 ORDER BY s.SortOrder`, [row.StatusID]);
    transitions = options;
  }
  for (const f of fields) {
    delete f.visibleRoles; delete f.editableRoles;
    if (f.minToday) f.minDate = DateTime.now().setZone(context?.location.timeZone || 'UTC').toISODate();
    const catalog = allowedValues.filter(v => v.fieldKey === f.fieldKey).map(({ value, label }) => ({ value, label }));
    if (f.source === 'locations') {
      const [options] = await pool.query('SELECT CAST(LocationID AS CHAR) AS value, SalonName AS label FROM Location WHERE ActiveFlag = 1 ORDER BY LocationID');
      f.options = options;
    } else if (f.source === 'services') {
      const [options] = await pool.query('SELECT CAST(ServiceID AS CHAR) AS value FROM Service WHERE ActiveFlag = 1');
      f.options = catalog.filter(v => options.some(o => o.value === v.value));
    } else if (f.source === 'staff') {
      f.options = [];
      if (values.serviceId && values.locationId) {
        const [options] = await pool.execute(`SELECT CAST(s.StaffID AS CHAR) AS value, CONCAT(u.FirstName, ' ', u.LastName) AS label
          FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID JOIN StaffService ss ON ss.StaffID = s.StaffID
          WHERE ss.ServiceID = ? AND ss.IsActive = 1 AND s.LocationID = ? AND s.ActiveFlag = 1 AND u.AccountStatus = 'Active' ORDER BY s.StaffID`,
          [id(values.serviceId, 'Service'), id(values.locationId, 'Location')]);
        f.options = options;
      }
    } else if (f.source === 'slots') {
      f.options = [];
      if (values.serviceId && values.staffId && values.locationId && values.appointmentDate) {
        const [[member]] = await pool.execute(`SELECT s.StaffID FROM Staff s JOIN UserAccount u ON u.UserID = s.UserID
          JOIN StaffService ss ON ss.StaffID = s.StaffID WHERE s.StaffID = ? AND s.LocationID = ?
          AND ss.ServiceID = ? AND ss.IsActive = 1 AND s.ActiveFlag = 1 AND u.AccountStatus = 'Active'`,
          [id(values.staffId), id(values.locationId), id(values.serviceId)]);
        if (member) {
          const slots = await withActor(pool, auth.sessionHash, async conn => {
            const [sets] = await conn.execute('CALL sp_GetAvailableSlots(?, ?, ?, ?)',
              [user.userId, id(values.serviceId), date(values.appointmentDate), id(values.staffId)]);
            return sets[0];
          });
          f.options = slots.map(s => ({ value: s.StartDateTime.slice(11, 16), label: s.StartDateTime.slice(11, 16) }));
        }
      }
    } else if (f.source === 'workflow') {
      f.options = catalog.flatMap(v => {
        const transition = transitions.find(t => t.value === v.value);
        return transition ? [{ ...v, requiresReason: Boolean(transition.requiresReason) }] : [];
      });
    } else if (f.source === 'values') f.options = catalog;
  }
  return { screenKey, title: screen.Title, fields, fetchedAt: new Date().toISOString() };
}

export function validateScreen(screen, body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw new HttpError(400, 'Submit a form object');
  for (const key of Object.keys(body)) {
    if (!screen.fields.some(f => f.fieldKey === key && f.editable)) throw new HttpError(400, `Field is not editable: ${key}`, 'METADATA_VALIDATION');
  }
  for (const field of screen.fields) {
    if (!field.editable) continue;
    const raw = body[field.fieldKey];
    if (raw !== undefined && raw !== null && !['string', 'number'].includes(typeof raw)) throw new HttpError(400, `${field.label}: invalid value`, 'METADATA_VALIDATION');
    const value = String(raw ?? '').trim();
    const condition = field.requiredWhen;
    const conditionalRequired = condition && screen.fields.find(f => f.fieldKey === condition.field)?.options
      ?.find(o => o.value === String(body[condition.field]))?.[condition.optionFlag];
    const fail = message => { throw new HttpError(400, `${field.label}: ${message}`, 'METADATA_VALIDATION'); };
    if (!value) { if (field.required || conditionalRequired) fail('this field is required'); else continue; }
    if (field.maxLength !== null && value.length > field.maxLength) fail(`maximum length is ${field.maxLength}`);
    if (field.dataType === 'integer') {
      if (!/^\d+$/.test(value) || !Number.isSafeInteger(Number(value))) fail('enter a whole number');
      if (field.minimum !== null && +value < field.minimum) fail(`minimum is ${field.minimum}`);
      if (field.maximum !== null && +value > field.maximum) fail(`maximum is ${field.maximum}`);
    }
    if (field.dataType === 'date') { date(value); if (field.minDate && value < field.minDate) fail(`earliest date is ${field.minDate}`); }
    if (field.dataType === 'time' && !/^([01]\d|2[0-3]):[0-5]\d$/.test(value)) fail('enter a valid time');
    if (field.pattern) {
      let pattern;
      try { pattern = new RegExp(`^(?:${field.pattern})$`, 'u'); } catch { throw new HttpError(503, 'A metadata validation rule is invalid'); }
      if (!pattern.test(value)) fail('does not match the required format');
    }
    if (field.dataType === 'select' && !field.options?.some(o => String(o.value) === value)) {
      if (field.source === 'workflow' || field.source === 'slots') throw new HttpError(409, `${field.label}: selection is no longer available; refresh the form`, 'METADATA_VALIDATION');
      fail('choose an allowed value');
    }
  }
}
