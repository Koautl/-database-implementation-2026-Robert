import { DateTime } from 'luxon';
export class HttpError extends Error {
  constructor(status, message, code = 'REQUEST_REJECTED') { super(message); this.status = status; this.code = code; }
}
export function id(value, name = 'ID') {
  const s = String(value ?? '');
  if (!/^[1-9]\d{0,14}$/.test(s)) throw new HttpError(400, `${name} must be a positive ID`);
  return s;
}
export function date(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value) || !DateTime.fromISO(value).isValid) {
    throw new HttpError(400, 'Use a valid date in YYYY-MM-DD format');
  }
  return value;
}
export function text(value, max, name, required = false) {
  if (value == null && !required) return null;
  if (typeof value !== 'string' || value.length > max || (required && !value.trim())) {
    throw new HttpError(400, `${name} is required or exceeds ${max} characters`);
  }
  return value.trim() || null;
}
export function page(query) {
  const limit = String(query.limit ?? '25'), offset = String(query.offset ?? '0');
  if (!/^\d+$/.test(limit) || !/^\d+$/.test(offset) || +limit < 1 || +limit > 100 || +offset > 1000000) {
    throw new HttpError(400, 'Use limit 1–100 and offset 0–1000000');
  }
  return { limit: +limit, offset: +offset };
}
export function rejectIdentityFields(body) {
  for (const key of ['role', 'roleId', 'userId', 'actorId', 'actorUserId', 'changedByUserId']) {
    if (Object.hasOwn(body || {}, key)) throw new HttpError(400, 'Identity and role are determined by your session');
  }
}
export function startDateTime(day, time, zone) {
  date(day);
  if (typeof time !== 'string' || !/^\d{2}:\d{2}(:\d{2})?$/.test(time)) throw new HttpError(400, 'Invalid start time');
  const value = DateTime.fromISO(`${day}T${time}`, { zone });
  if (!value.isValid || value.toFormat('HH:mm') !== time.slice(0, 5)) throw new HttpError(400, 'This local time does not exist');
  if (value.getPossibleOffsets().length > 1) throw new HttpError(400, 'Choose a time outside the daylight-saving overlap');
  return value.toFormat('yyyy-MM-dd HH:mm:ss');
}
