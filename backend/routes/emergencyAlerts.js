import { Router } from 'express';
import { randomBytes } from 'node:crypto';
import mongoose from 'mongoose';
import EmergencyAlert, {
  emergencySeverities,
  emergencyStatuses,
  emergencyTypes,
} from '../models/EmergencyAlert.js';
import Notification from '../models/Notification.js';
import User from '../models/User.js';

const router = Router();
const openStatuses = ['active', 'acknowledged', 'responding'];
const closedStatuses = ['resolved', 'false_alarm'];

const typeLabels = {
  medical: 'Medical emergency',
  fire: 'Fire emergency',
  security_threat: 'Security threat',
  suspicious_activity: 'Suspicious activity',
  accident: 'Accident',
  power_hazard: 'Power / utility hazard',
  other: 'Emergency alert',
};

const defaultSeverityForType = (type) => {
  if (['medical', 'fire', 'security_threat'].includes(type)) return 'critical';
  if (['accident', 'suspicious_activity'].includes(type)) return 'high';
  return 'medium';
};

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const ensureObjectBody = (body) =>
  body && typeof body === 'object' && !Array.isArray(body) ? body : {};

const makeReference = (date) =>
  `SOS-${date.toISOString().slice(0, 10).replaceAll('-', '')}-${randomBytes(4)
    .toString('hex')
    .toUpperCase()}`;

const isStaff = (user) => user.role === 'admin' || user.role === 'security';
const canAccessAlert = (user, alert) =>
  isStaff(user) || alert.triggeredBy.toString() === user._id.toString();

const parseOptionalCoord = (value, min, max) => {
  if (value === undefined || value === null || value === '') return { ok: true, value: null };
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) {
    return { ok: false, value: null };
  }
  return { ok: true, value };
};

const notifyUsers = async (recipientIds, { eventKey, type, title, message }) => {
  const unique = [...new Set(recipientIds.map((id) => id.toString()))];
  if (unique.length === 0) return 0;
  const results = await Promise.allSettled(
    unique.map((recipient) =>
      Notification.updateOne(
        { recipient, eventKey },
        {
          $setOnInsert: {
            recipient,
            eventKey,
            type,
            title: title.slice(0, 120),
            message: message.slice(0, 500),
            visitor: null,
            incident: null,
            readAt: null,
          },
        },
        { upsert: true, runValidators: true },
      ),
    ),
  );
  return results.filter((r) => r.status === 'fulfilled').length;
};

const notifyStaffOfSos = async (alert, actorId) => {
  const staff = await User.find({ role: { $in: ['admin', 'security'] } })
    .select('_id')
    .lean();
  const recipientIds = staff
    .map((u) => u._id.toString())
    .filter((id) => id !== actorId.toString());
  const label = typeLabels[alert.type] || 'Emergency alert';
  const unitInfo = alert.triggeredByUnit ? ` (${alert.triggeredByUnit})` : '';
  return notifyUsers(recipientIds, {
    eventKey: `sos:${alert._id}:triggered`,
    type: 'incident_reported',
    title: `SOS ALERT: ${label}`,
    message: `${alert.triggeredByName}${unitInfo} triggered ${label} (${alert.reference}) at ${alert.currentLocation.label}.`,
  });
};

const buildHistory = (req, action, status, note = '') => ({
  action,
  status,
  note: note.slice(0, 500),
  actorId: req.user._id,
  actorName: req.user.name,
  actorRole: req.user.role,
  createdAt: new Date(),
});

const serializePing = (ping) => ({
  id: ping._id ? ping._id.toString() : '',
  label: ping.label,
  latitude: ping.latitude ?? null,
  longitude: ping.longitude ?? null,
  accuracyMeters: ping.accuracyMeters ?? null,
  recordedAt: ping.recordedAt,
  recordedByName: ping.recordedByName,
});

const serializeAlert = (alert) => ({
  id: alert._id.toString(),
  reference: alert.reference,
  type: alert.type,
  severity: alert.severity,
  status: alert.status,
  message: alert.message || '',
  triggeredById: alert.triggeredBy.toString(),
  triggeredByName: alert.triggeredByName,
  triggeredByRole: alert.triggeredByRole,
  triggeredByUnit: alert.triggeredByUnit || '',
  triggeredByPhone: alert.triggeredByPhone || '',
  currentLocation: serializePing(alert.currentLocation),
  locationHistory: (alert.locationHistory || []).map(serializePing),
  assignedResponderId: alert.assignedResponder
    ? alert.assignedResponder.toString()
    : null,
  assignedResponderName: alert.assignedResponderName || null,
  acknowledgedAt: alert.acknowledgedAt || null,
  resolvedAt: alert.resolvedAt || null,
  notificationsSentCount: alert.notificationsSentCount ?? 0,
  createdAt: alert.createdAt,
  updatedAt: alert.updatedAt,
  history: (alert.history || []).map((entry) => ({
    id: entry._id ? entry._id.toString() : '',
    action: entry.action,
    status: entry.status,
    note: entry.note || '',
    actorName: entry.actorName,
    actorRole: entry.actorRole,
    createdAt: entry.createdAt,
  })),
});

router.get('/summary', async (req, res) => {
  const match = isStaff(req.user) ? {} : { triggeredBy: req.user._id };
  const alerts = await EmergencyAlert.find(match)
    .select('status severity')
    .lean();

  const summary = {
    active: 0,
    acknowledged: 0,
    responding: 0,
    resolved: 0,
    falseAlarm: 0,
    criticalActive: 0,
    total: alerts.length,
  };
  for (const alert of alerts) {
    if (alert.status === 'active') summary.active += 1;
    if (alert.status === 'acknowledged') summary.acknowledged += 1;
    if (alert.status === 'responding') summary.responding += 1;
    if (alert.status === 'resolved') summary.resolved += 1;
    if (alert.status === 'false_alarm') summary.falseAlarm += 1;
    if (openStatuses.includes(alert.status) && alert.severity === 'critical') {
      summary.criticalActive += 1;
    }
  }
  return res.json({ summary });
});

router.get('/', async (req, res) => {
  const { search = '', status = 'all', type = 'all', scope = 'all' } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (status !== 'all' && !emergencyStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid emergency status.' });
  }
  if (type !== 'all' && !emergencyTypes.includes(type)) {
    return res.status(400).json({ message: 'Choose a valid emergency type.' });
  }
  if (!['all', 'active', 'history'].includes(scope)) {
    return res.status(400).json({ message: 'Choose a valid alert scope.' });
  }

  const query = isStaff(req.user) ? {} : { triggeredBy: req.user._id };
  if (status !== 'all') {
    query.status = status;
  } else if (scope === 'active') {
    query.status = { $in: openStatuses };
  } else if (scope === 'history') {
    query.status = { $in: closedStatuses };
  }
  if (type !== 'all') query.type = type;
  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { reference: pattern },
      { triggeredByName: pattern },
      { triggeredByUnit: pattern },
      { 'currentLocation.label': pattern },
      { message: pattern },
    ];
  }

  const alerts = await EmergencyAlert.find(query)
    .sort({ createdAt: -1, _id: -1 })
    .limit(200);
  return res.json({ alerts: alerts.map(serializeAlert) });
});

router.post('/', async (req, res) => {
  const body = ensureObjectBody(req.body);
  const {
    type,
    severity,
    message = '',
    locationLabel,
    latitude,
    longitude,
    accuracyMeters,
  } = body;

  if (!emergencyTypes.includes(type)) {
    return res.status(400).json({ message: 'Select a valid emergency type.' });
  }
  if (severity !== undefined && !emergencySeverities.includes(severity)) {
    return res.status(400).json({ message: 'Select a valid emergency severity.' });
  }
  if (
    typeof locationLabel !== 'string' ||
    locationLabel.trim().length < 2 ||
    locationLabel.trim().length > 160
  ) {
    return res.status(400).json({ message: 'Enter your current location or unit.' });
  }
  if (typeof message !== 'string' || message.trim().length > 1000) {
    return res.status(400).json({ message: 'Message must be 1000 characters or fewer.' });
  }

  const lat = parseOptionalCoord(latitude, -90, 90);
  const lng = parseOptionalCoord(longitude, -180, 180);
  const acc = parseOptionalCoord(accuracyMeters, 0, 100000);
  if (!lat.ok || !lng.ok || !acc.ok) {
    return res.status(400).json({ message: 'Provide valid GPS coordinates.' });
  }
  if ((lat.value === null) !== (lng.value === null)) {
    return res.status(400).json({ message: 'Provide both latitude and longitude together.' });
  }

  const now = new Date();
  const resolvedSeverity = severity || defaultSeverityForType(type);
  const ping = {
    label: locationLabel.trim(),
    latitude: lat.value,
    longitude: lng.value,
    accuracyMeters: acc.value,
    recordedAt: now,
    recordedBy: req.user._id,
    recordedByName: req.user.name,
  };

  let alert;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const candidate = new EmergencyAlert({
      reference: makeReference(now),
      type,
      severity: resolvedSeverity,
      status: 'active',
      message: message.trim(),
      triggeredBy: req.user._id,
      triggeredByName: req.user.name,
      triggeredByRole: req.user.role,
      triggeredByUnit: req.user.unit || '',
      triggeredByPhone: req.user.phone || '',
      currentLocation: ping,
      locationHistory: [ping],
      history: [
        buildHistory(
          req,
          'triggered',
          'active',
          `SOS triggered (${typeLabels[type] || type}) at ${ping.label}.`,
        ),
      ],
    });
    try {
      await candidate.save();
      alert = candidate;
      break;
    } catch (error) {
      if (error.code !== 11000 || attempt === 2) throw error;
    }
  }

  const sentCount = await notifyStaffOfSos(alert, req.user._id);
  if (sentCount > 0) {
    alert.notificationsSentCount = sentCount;
    await alert.save();
  }

  return res.status(201).json({ alert: serializeAlert(alert) });
});

router.get('/:id', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid emergency alert.' });
  }
  const alert = await EmergencyAlert.findById(req.params.id);
  if (!alert) return res.status(404).json({ message: 'Emergency alert not found.' });
  if (!canAccessAlert(req.user, alert)) {
    return res.status(403).json({ message: 'You do not have access to this alert.' });
  }
  return res.json({ alert: serializeAlert(alert) });
});

router.post('/:id/location', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid emergency alert.' });
  }
  const body = ensureObjectBody(req.body);
  const { label, latitude, longitude, accuracyMeters } = body;
  if (
    typeof label !== 'string' ||
    label.trim().length < 2 ||
    label.trim().length > 160
  ) {
    return res.status(400).json({ message: 'Enter a valid location update.' });
  }
  const lat = parseOptionalCoord(latitude, -90, 90);
  const lng = parseOptionalCoord(longitude, -180, 180);
  const acc = parseOptionalCoord(accuracyMeters, 0, 100000);
  if (!lat.ok || !lng.ok || !acc.ok || (lat.value === null) !== (lng.value === null)) {
    return res.status(400).json({ message: 'Provide valid latitude and longitude together.' });
  }

  const alert = await EmergencyAlert.findById(req.params.id);
  if (!alert) return res.status(404).json({ message: 'Emergency alert not found.' });
  if (!canAccessAlert(req.user, alert)) {
    return res.status(403).json({ message: 'You do not have permission to update this location.' });
  }
  if (closedStatuses.includes(alert.status)) {
    return res.status(409).json({ message: 'Location cannot be updated on a closed alert.' });
  }

  const now = new Date();
  const ping = {
    label: label.trim(),
    latitude: lat.value,
    longitude: lng.value,
    accuracyMeters: acc.value,
    recordedAt: now,
    recordedBy: req.user._id,
    recordedByName: req.user.name,
  };
  alert.currentLocation = ping;
  alert.locationHistory.push(ping);
  if (alert.locationHistory.length > 50) {
    alert.locationHistory = alert.locationHistory.slice(-50);
  }
  const coordNote =
    lat.value !== null ? ` (${lat.value.toFixed(5)}, ${lng.value.toFixed(5)})` : '';
  alert.history.push(
    buildHistory(
      req,
      'location_updated',
      alert.status,
      `Location updated to ${ping.label}${coordNote}.`,
    ),
  );
  await alert.save();
  return res.json({ alert: serializeAlert(alert) });
});

router.patch('/:id/status', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid emergency alert.' });
  }
  const body = ensureObjectBody(req.body);
  const { status, note = '' } = body;
  if (!emergencyStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid emergency status.' });
  }
  if (typeof note !== 'string' || note.trim().length > 500) {
    return res.status(400).json({ message: 'Response note must be 500 characters or fewer.' });
  }

  const alert = await EmergencyAlert.findById(req.params.id);
  if (!alert) return res.status(404).json({ message: 'Emergency alert not found.' });

  const owner = alert.triggeredBy.toString() === req.user._id.toString();
  if (!isStaff(req.user)) {
    if (!owner) {
      return res.status(403).json({ message: 'You do not have permission to update this alert.' });
    }
    if (!(alert.status === 'active' && status === 'false_alarm')) {
      return res.status(403).json({
        message: 'Only Admin and Security staff can update alert response status.',
      });
    }
  }
  if (closedStatuses.includes(alert.status)) {
    return res.status(409).json({ message: 'This emergency alert is already closed.' });
  }
  if (status === 'active') {
    return res.status(400).json({ message: 'Alert is already active or in response.' });
  }

  const now = new Date();
  alert.status = status;
  if (isStaff(req.user) && (status === 'acknowledged' || status === 'responding')) {
    alert.assignedResponder = req.user._id;
    alert.assignedResponderName = req.user.name;
    if (!alert.acknowledgedAt) alert.acknowledgedAt = now;
  }
  if (closedStatuses.includes(status)) {
    alert.resolvedAt = now;
  }

  const summaryNote = note.trim()
    ? `${status.replaceAll('_', ' ')}: ${note.trim()}`
    : `Status updated to ${status.replaceAll('_', ' ')}.`;
  alert.history.push(buildHistory(req, status, status, summaryNote));
  await alert.save();

  const recipients = [];
  if (!owner) recipients.push(alert.triggeredBy.toString());
  if (closedStatuses.includes(status) && !isStaff(req.user)) {
    const staff = await User.find({ role: { $in: ['admin', 'security'] } })
      .select('_id')
      .lean();
    recipients.push(...staff.map((u) => u._id.toString()));
  }
  if (recipients.length > 0) {
    await notifyUsers(recipients, {
      eventKey: `sos:${alert._id}:status:${status}:${now.getTime()}`,
      type: 'incident_updated',
      title: `SOS ${status.replaceAll('_', ' ')}: ${alert.reference}`,
      message: `${req.user.name} updated ${alert.reference} to ${status.replaceAll('_', ' ')}.${note.trim() ? ` ${note.trim()}` : ''}`,
    });
  }

  return res.json({ alert: serializeAlert(alert) });
});

router.post('/:id/notes', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid emergency alert.' });
  }
  const body = ensureObjectBody(req.body);
  const { note } = body;
  if (typeof note !== 'string' || note.trim().length < 2 || note.trim().length > 500) {
    return res.status(400).json({ message: 'Enter a note between 2 and 500 characters.' });
  }
  const alert = await EmergencyAlert.findById(req.params.id);
  if (!alert) return res.status(404).json({ message: 'Emergency alert not found.' });
  if (!canAccessAlert(req.user, alert)) {
    return res.status(403).json({ message: 'You do not have access to this alert.' });
  }
  alert.history.push(buildHistory(req, 'note_added', alert.status, note.trim()));
  await alert.save();
  return res.json({ alert: serializeAlert(alert) });
});

export default router;
