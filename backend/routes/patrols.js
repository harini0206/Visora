import { Router } from 'express';
import { randomBytes, timingSafeEqual } from 'node:crypto';
import mongoose from 'mongoose';
import PatrolCheckpoint from '../models/PatrolCheckpoint.js';
import PatrolSchedule, {
  patrolRecurrences,
  patrolStatuses,
} from '../models/PatrolSchedule.js';
import User from '../models/User.js';
import Incident, { incidentCategories } from '../models/Incident.js';
import { allowRoles } from '../middleware/auth.js';
import { buildIncidentReportedNotification } from '../services/visitor_notifications.js';

const router = Router();

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const ensureObjectBody = (body) =>
  body && typeof body === 'object' && !Array.isArray(body) ? body : {};

const makeQrToken = () => `VISORA-CP-${randomBytes(12).toString('hex').toUpperCase()}`;
const makePatrolReference = (date) =>
  `PTL-${date.toISOString().slice(0, 10).replaceAll('-', '')}-${randomBytes(4)
    .toString('hex')
    .toUpperCase()}`;
const makeIncidentReference = (date) =>
  `INC-${date.toISOString().slice(0, 10).replaceAll('-', '')}-${randomBytes(4)
    .toString('hex')
    .toUpperCase()}`;

const safeEqualString = (a, b) => {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const bufA = Buffer.from(a);
  const bufB = Buffer.from(b);
  if (bufA.length !== bufB.length) return false;
  return timingSafeEqual(bufA, bufB);
};

const parseDate = (value, endOfDay = false) => {
  if (typeof value !== 'string' || !value.trim()) return null;
  const dateOnly = /^\d{4}-\d{2}-\d{2}$/.test(value.trim());
  const parsed = dateOnly
    ? new Date(`${value.trim()}T${endOfDay ? '23:59:59.999' : '00:00:00.000'}`)
    : new Date(value.trim());
  return Number.isNaN(parsed.getTime()) ? null : parsed;
};

const buildActivity = (req, action, summary) => ({
  action,
  actorId: req.user._id,
  actorName: req.user.name,
  actorRole: req.user.role,
  summary: summary.slice(0, 500),
  createdAt: new Date(),
});

const isOverduePatrol = (patrol, now = new Date()) =>
  ['scheduled', 'in_progress'].includes(patrol.status) &&
  patrol.scheduledEnd < now;

const canAccessPatrol = (user, patrol) =>
  user.role === 'admin' || patrol.assignedGuard.toString() === user._id.toString();

const serializeCheckpoint = (checkpoint) => ({
  id: checkpoint._id.toString(),
  name: checkpoint.name,
  code: checkpoint.code,
  location: checkpoint.location,
  zone: checkpoint.zone || 'General',
  description: checkpoint.description || '',
  order: checkpoint.order ?? 0,
  qrToken: checkpoint.qrToken,
  active: Boolean(checkpoint.active),
  createdByName: checkpoint.createdByName || '',
  createdAt: checkpoint.createdAt,
  updatedAt: checkpoint.updatedAt,
});

const serializePatrol = (patrol, now = new Date()) => {
  const visits = [...(patrol.checkpoints || [])].sort(
    (a, b) => (a.order ?? 0) - (b.order ?? 0),
  );
  const totalCheckpoints = visits.length;
  const verifiedCount = visits.filter((v) => v.status === 'verified').length;
  const skippedCount = visits.filter((v) => v.status === 'skipped').length;
  const completedCount = verifiedCount + skippedCount;
  const progressPercent =
    totalCheckpoints > 0 ? Math.round((completedCount / totalCheckpoints) * 100) : 0;

  return {
    id: patrol._id.toString(),
    reference: patrol.reference,
    title: patrol.title,
    description: patrol.description || '',
    assignedGuardId: patrol.assignedGuard?.toString() ?? '',
    assignedGuardName: patrol.assignedGuardName,
    scheduledStart: patrol.scheduledStart,
    scheduledEnd: patrol.scheduledEnd,
    recurrence: patrol.recurrence || 'once',
    status: patrol.status,
    overdue: isOverduePatrol(patrol, now),
    startedAt: patrol.startedAt || null,
    completedAt: patrol.completedAt || null,
    totalCheckpoints,
    verifiedCount,
    skippedCount,
    pendingCount: Math.max(totalCheckpoints - completedCount, 0),
    progressPercent,
    createdByName: patrol.createdByName || '',
    createdAt: patrol.createdAt,
    updatedAt: patrol.updatedAt,
    checkpoints: visits.map((visit) => ({
      id: visit._id.toString(),
      checkpointId: visit.checkpoint.toString(),
      name: visit.name,
      code: visit.code,
      location: visit.location,
      zone: visit.zone || 'General',
      order: visit.order ?? 0,
      status: visit.status,
      scannedAt: visit.scannedAt || null,
      scannedByName: visit.scannedByName || null,
      verifiedVia: visit.verifiedVia || null,
      notes: visit.notes || '',
      incidentId: visit.incidentId ? visit.incidentId.toString() : null,
      incidentReference: visit.incidentReference || null,
    })),
    activity: (patrol.activity || []).map((entry) => ({
      id: entry._id.toString(),
      action: entry.action,
      actorName: entry.actorName,
      actorRole: entry.actorRole,
      summary: entry.summary,
      createdAt: entry.createdAt,
    })),
  };
};

// ---------------------------------------------------------------------------
// Dashboard & Guard Listing
// ---------------------------------------------------------------------------

router.get('/dashboard', allowRoles('admin', 'security'), async (req, res) => {
  const scope =
    req.user.role === 'security' ? { assignedGuard: req.user._id } : {};
  const now = new Date();
  const [patrols, totalCheckpoints, activeCheckpoints] = await Promise.all([
    PatrolSchedule.find(scope).sort({ scheduledStart: -1 }).limit(500),
    PatrolCheckpoint.countDocuments(),
    PatrolCheckpoint.countDocuments({ active: true }),
  ]);

  let scheduled = 0;
  let inProgress = 0;
  let completed = 0;
  let missed = 0;
  let cancelled = 0;
  let overdue = 0;
  let totalVisits = 0;
  let verifiedVisits = 0;
  let incidentsLinked = 0;

  const workloadMap = new Map();
  for (const patrol of patrols) {
    if (patrol.status === 'scheduled') scheduled += 1;
    if (patrol.status === 'in_progress') inProgress += 1;
    if (patrol.status === 'completed') completed += 1;
    if (patrol.status === 'missed') missed += 1;
    if (patrol.status === 'cancelled') cancelled += 1;
    if (isOverduePatrol(patrol, now)) overdue += 1;

    const pVisits = patrol.checkpoints || [];
    const pVerified = pVisits.filter((v) => v.status === 'verified').length;
    totalVisits += pVisits.length;
    verifiedVisits += pVerified;
    incidentsLinked += pVisits.filter((v) => Boolean(v.incidentId)).length;

    const gKey = patrol.assignedGuard.toString();
    const existing = workloadMap.get(gKey) || {
      guardId: gKey,
      guardName: patrol.assignedGuardName,
      total: 0,
      active: 0,
      completed: 0,
      overdue: 0,
      verifiedVisits: 0,
      totalVisits: 0,
    };
    existing.total += 1;
    if (patrol.status === 'in_progress' || patrol.status === 'scheduled') {
      existing.active += 1;
    }
    if (patrol.status === 'completed') existing.completed += 1;
    if (isOverduePatrol(patrol, now)) existing.overdue += 1;
    existing.verifiedVisits += pVerified;
    existing.totalVisits += pVisits.length;
    workloadMap.set(gKey, existing);
  }

  const completionRate =
    totalVisits > 0 ? Math.round((verifiedVisits / totalVisits) * 100) : 0;

  return res.json({
    summary: {
      totalPatrols: patrols.length,
      scheduled,
      inProgress,
      completed,
      missed,
      cancelled,
      overdue,
      totalCheckpoints,
      activeCheckpoints,
      totalVisits,
      verifiedVisits,
      completionRate,
      incidentsLinked,
      guardWorkload: [...workloadMap.values()].sort(
        (a, b) => b.active - a.active || b.total - a.total,
      ),
    },
  });
});

router.get('/guards', allowRoles('admin'), async (_req, res) => {
  const guards = await User.find({ role: { $in: ['security', 'admin'] } })
    .select('name email role phone unit')
    .sort({ role: -1, name: 1 });
  return res.json({
    guards: guards.map((g) => ({
      id: g._id.toString(),
      name: g.name,
      email: g.email,
      role: g.role,
      phone: g.phone || '',
      unit: g.unit || '',
    })),
  });
});

// ---------------------------------------------------------------------------
// Checkpoints CRUD & QR Token Management
// ---------------------------------------------------------------------------

router.get('/checkpoints', allowRoles('admin', 'security'), async (req, res) => {
  const { search = '', zone = 'all', active = 'all' } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (typeof zone !== 'string' || zone.length > 80) {
    return res.status(400).json({ message: 'Choose a valid zone filter.' });
  }
  if (!['all', 'true', 'false'].includes(active)) {
    return res.status(400).json({ message: 'Choose a valid active filter.' });
  }

  const query = {};
  if (active === 'true') query.active = true;
  if (active === 'false') query.active = false;
  if (zone !== 'all' && zone.trim()) query.zone = zone.trim();
  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { name: pattern },
      { code: pattern },
      { location: pattern },
      { zone: pattern },
      { description: pattern },
    ];
  }

  const checkpoints = await PatrolCheckpoint.find(query).sort({ order: 1, name: 1 });
  return res.json({ checkpoints: checkpoints.map(serializeCheckpoint) });
});

router.post('/checkpoints', allowRoles('admin'), async (req, res) => {
  const body = ensureObjectBody(req.body);
  const { name, code, location, zone = 'General', description = '', order = 0 } = body;

  if (
    typeof name !== 'string' || name.trim().length < 2 || name.trim().length > 100 ||
    typeof code !== 'string' || code.trim().length < 2 || code.trim().length > 32 ||
    typeof location !== 'string' || location.trim().length < 2 || location.trim().length > 160 ||
    typeof zone !== 'string' || zone.trim().length > 80 ||
    typeof description !== 'string' || description.trim().length > 500 ||
    typeof order !== 'number' || !Number.isInteger(order) || order < 0 || order > 9999
  ) {
    return res.status(400).json({
      message: 'Enter a valid checkpoint name, code, location, zone and order.',
    });
  }

  const normalizedCode = code.trim().toUpperCase().replace(/\s+/g, '-');
  const existing = await PatrolCheckpoint.findOne({ code: normalizedCode });
  if (existing) {
    return res.status(409).json({ message: `Checkpoint code ${normalizedCode} already exists.` });
  }

  const checkpoint = await PatrolCheckpoint.create({
    name: name.trim(),
    code: normalizedCode,
    location: location.trim(),
    zone: zone.trim() || 'General',
    description: description.trim(),
    order,
    qrToken: makeQrToken(),
    active: true,
    createdBy: req.user._id,
    createdByName: req.user.name,
  });

  return res.status(201).json({ checkpoint: serializeCheckpoint(checkpoint) });
});

router.patch('/checkpoints/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid checkpoint.' });
  }
  const body = ensureObjectBody(req.body);
  const { name, code, location, zone, description, order, active, regenerateQr } = body;

  if (
    (name !== undefined && (typeof name !== 'string' || name.trim().length < 2 || name.trim().length > 100)) ||
    (code !== undefined && (typeof code !== 'string' || code.trim().length < 2 || code.trim().length > 32)) ||
    (location !== undefined && (typeof location !== 'string' || location.trim().length < 2 || location.trim().length > 160)) ||
    (zone !== undefined && (typeof zone !== 'string' || zone.trim().length > 80)) ||
    (description !== undefined && (typeof description !== 'string' || description.trim().length > 500)) ||
    (order !== undefined && (typeof order !== 'number' || !Number.isInteger(order) || order < 0 || order > 9999)) ||
    (active !== undefined && typeof active !== 'boolean') ||
    (regenerateQr !== undefined && typeof regenerateQr !== 'boolean')
  ) {
    return res.status(400).json({ message: 'Enter valid checkpoint details.' });
  }

  const checkpoint = await PatrolCheckpoint.findById(req.params.id);
  if (!checkpoint) {
    return res.status(404).json({ message: 'Checkpoint not found.' });
  }

  if (code !== undefined) {
    const normalizedCode = code.trim().toUpperCase().replace(/\s+/g, '-');
    if (normalizedCode !== checkpoint.code) {
      const duplicate = await PatrolCheckpoint.findOne({ code: normalizedCode });
      if (duplicate) {
        return res.status(409).json({ message: `Checkpoint code ${normalizedCode} already exists.` });
      }
      checkpoint.code = normalizedCode;
    }
  }
  if (name !== undefined) checkpoint.name = name.trim();
  if (location !== undefined) checkpoint.location = location.trim();
  if (zone !== undefined) checkpoint.zone = zone.trim() || 'General';
  if (description !== undefined) checkpoint.description = description.trim();
  if (order !== undefined) checkpoint.order = order;
  if (active !== undefined) checkpoint.active = active;
  if (regenerateQr === true) checkpoint.qrToken = makeQrToken();

  await checkpoint.save();
  return res.json({ checkpoint: serializeCheckpoint(checkpoint) });
});

router.delete('/checkpoints/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid checkpoint.' });
  }
  const checkpoint = await PatrolCheckpoint.findById(req.params.id);
  if (!checkpoint) {
    return res.status(404).json({ message: 'Checkpoint not found.' });
  }

  const usedInActive = await PatrolSchedule.exists({
    status: { $in: ['scheduled', 'in_progress'] },
    'checkpoints.checkpoint': checkpoint._id,
  });
  if (usedInActive) {
    return res.status(409).json({
      message: 'This checkpoint is assigned to an active patrol. Deactivate it instead.',
    });
  }

  await checkpoint.deleteOne();
  return res.json({ removed: true });
});

// ---------------------------------------------------------------------------
// Patrol Schedules & Assignments
// ---------------------------------------------------------------------------

router.get('/', allowRoles('admin', 'security'), async (req, res) => {
  const { search = '', status = 'all', guardId = '', from, to } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (status !== 'all' && !patrolStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid patrol status.' });
  }

  const query = {};
  if (req.user.role === 'security') {
    query.assignedGuard = req.user._id;
  } else if (guardId && guardId !== 'all') {
    if (!mongoose.isValidObjectId(guardId)) {
      return res.status(400).json({ message: 'Choose a valid security guard.' });
    }
    query.assignedGuard = guardId;
  }

  if (status !== 'all') query.status = status;

  if (from !== undefined || to !== undefined) {
    query.scheduledStart = {};
    if (from !== undefined && String(from).trim()) {
      const start = parseDate(String(from));
      if (!start) return res.status(400).json({ message: 'Choose a valid start date.' });
      query.scheduledStart.$gte = start;
    }
    if (to !== undefined && String(to).trim()) {
      const end = parseDate(String(to), true);
      if (!end) return res.status(400).json({ message: 'Choose a valid end date.' });
      query.scheduledStart.$lte = end;
    }
    if (
      query.scheduledStart.$gte &&
      query.scheduledStart.$lte &&
      query.scheduledStart.$gte > query.scheduledStart.$lte
    ) {
      return res.status(400).json({ message: 'Start date must be before end date.' });
    }
    if (Object.keys(query.scheduledStart).length === 0) {
      delete query.scheduledStart;
    }
  }

  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { title: pattern },
      { reference: pattern },
      { description: pattern },
      { assignedGuardName: pattern },
      { 'checkpoints.name': pattern },
      { 'checkpoints.code': pattern },
    ];
  }

  const now = new Date();
  const patrols = await PatrolSchedule.find(query)
    .sort({ scheduledStart: -1, _id: -1 })
    .limit(200);

  return res.json({ patrols: patrols.map((p) => serializePatrol(p, now)) });
});

router.post('/', allowRoles('admin'), async (req, res) => {
  const body = ensureObjectBody(req.body);
  const {
    title,
    description = '',
    assignedGuardId,
    scheduledStart,
    scheduledEnd,
    recurrence = 'once',
    checkpointIds,
  } = body;

  if (
    typeof title !== 'string' || title.trim().length < 3 || title.trim().length > 120 ||
    typeof description !== 'string' || description.trim().length > 1000 ||
    !mongoose.isValidObjectId(assignedGuardId) ||
    !patrolRecurrences.includes(recurrence) ||
    !Array.isArray(checkpointIds) || checkpointIds.length === 0 || checkpointIds.length > 50
  ) {
    return res.status(400).json({
      message: 'Enter a valid title, guard, recurrence and at least one checkpoint.',
    });
  }

  const start = parseDate(scheduledStart);
  const end = parseDate(scheduledEnd);
  if (!start || !end || end <= start) {
    return res.status(400).json({
      message: 'Scheduled end time must be after the start time.',
    });
  }

  const uniqueIds = [...new Set(checkpointIds)];
  if (!uniqueIds.every((id) => mongoose.isValidObjectId(id))) {
    return res.status(400).json({ message: 'One or more checkpoint IDs are invalid.' });
  }

  const [guard, checkpoints] = await Promise.all([
    User.findById(assignedGuardId).select('name role'),
    PatrolCheckpoint.find({ _id: { $in: uniqueIds }, active: true }).sort({
      order: 1,
      name: 1,
    }),
  ]);
  if (!guard || !['security', 'admin'].includes(guard.role)) {
    return res.status(400).json({ message: 'Assign the patrol to a valid Security Staff or Admin user.' });
  }
  if (checkpoints.length !== uniqueIds.length) {
    return res.status(400).json({ message: 'All selected checkpoints must exist and be active.' });
  }

  const visits = checkpoints.map((cp, index) => ({
    checkpoint: cp._id,
    name: cp.name,
    code: cp.code,
    location: cp.location,
    zone: cp.zone || 'General',
    order: cp.order ?? index,
    status: 'pending',
  }));

  const now = new Date();
  let patrol;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const candidate = new PatrolSchedule({
      reference: makePatrolReference(now),
      title: title.trim(),
      description: description.trim(),
      assignedGuard: guard._id,
      assignedGuardName: guard.name,
      scheduledStart: start,
      scheduledEnd: end,
      recurrence,
      status: 'scheduled',
      checkpoints: visits,
      activity: [
        buildActivity(
          req,
          'scheduled',
          `Scheduled patrol with ${visits.length} checkpoint(s) assigned to ${guard.name}.`,
        ),
      ],
      createdBy: req.user._id,
      createdByName: req.user.name,
    });
    try {
      await candidate.save();
      patrol = candidate;
      break;
    } catch (error) {
      if (error.code !== 11000 || attempt === 2) throw error;
    }
  }

  return res.status(201).json({ patrol: serializePatrol(patrol, now) });
});

router.get('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only view patrols assigned to you.' });
  }
  return res.json({ patrol: serializePatrol(patrol) });
});

router.patch('/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const body = ensureObjectBody(req.body);
  const { title, description, assignedGuardId, scheduledStart, scheduledEnd, recurrence, status } = body;

  if (
    (title !== undefined && (typeof title !== 'string' || title.trim().length < 3 || title.trim().length > 120)) ||
    (description !== undefined && (typeof description !== 'string' || description.trim().length > 1000)) ||
    (assignedGuardId !== undefined && !mongoose.isValidObjectId(assignedGuardId)) ||
    (recurrence !== undefined && !patrolRecurrences.includes(recurrence)) ||
    (status !== undefined && !patrolStatuses.includes(status))
  ) {
    return res.status(400).json({ message: 'Enter valid patrol schedule details.' });
  }

  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });

  const changes = [];
  if (title !== undefined && patrol.title !== title.trim()) {
    patrol.title = title.trim();
    changes.push('title');
  }
  if (description !== undefined && patrol.description !== description.trim()) {
    patrol.description = description.trim();
    changes.push('description');
  }
  if (recurrence !== undefined && patrol.recurrence !== recurrence) {
    patrol.recurrence = recurrence;
    changes.push(`recurrence (${recurrence})`);
  }
  if (scheduledStart !== undefined) {
    const start = parseDate(scheduledStart);
    if (!start) return res.status(400).json({ message: 'Choose a valid start time.' });
    patrol.scheduledStart = start;
    changes.push('start time');
  }
  if (scheduledEnd !== undefined) {
    const end = parseDate(scheduledEnd);
    if (!end) return res.status(400).json({ message: 'Choose a valid end time.' });
    patrol.scheduledEnd = end;
    changes.push('end time');
  }
  if (patrol.scheduledEnd <= patrol.scheduledStart) {
    return res.status(400).json({ message: 'Scheduled end time must be after the start time.' });
  }
  if (assignedGuardId !== undefined && patrol.assignedGuard.toString() !== assignedGuardId) {
    const guard = await User.findById(assignedGuardId).select('name role');
    if (!guard || !['security', 'admin'].includes(guard.role)) {
      return res.status(400).json({ message: 'Assign the patrol to a valid Security Staff or Admin user.' });
    }
    patrol.assignedGuard = guard._id;
    patrol.assignedGuardName = guard.name;
    changes.push(`assigned guard (${guard.name})`);
  }
  if (status !== undefined && patrol.status !== status) {
    const prev = patrol.status;
    patrol.status = status;
    if (status === 'completed' && !patrol.completedAt) patrol.completedAt = new Date();
    changes.push(`status (${prev} -> ${status})`);
  }

  if (changes.length > 0) {
    const action =
      status === 'cancelled'
        ? 'cancelled'
        : status === 'missed'
          ? 'missed'
          : status === 'completed'
            ? 'completed'
            : 'updated';
    patrol.activity.push(buildActivity(req, action, `Updated ${changes.join(', ')}.`));
  }

  await patrol.save();
  return res.json({ patrol: serializePatrol(patrol) });
});

router.delete('/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  await patrol.deleteOne();
  return res.json({ removed: true });
});

// ---------------------------------------------------------------------------
// Execution: Start, QR Checkpoint Verification, Skip, Complete & Incident
// ---------------------------------------------------------------------------

router.post('/:id/start', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only start patrols assigned to you.' });
  }
  if (['completed', 'cancelled'].includes(patrol.status)) {
    return res.status(409).json({ message: 'This patrol can no longer be started.' });
  }

  if (patrol.status !== 'in_progress') {
    const now = new Date();
    patrol.status = 'in_progress';
    patrol.startedAt = patrol.startedAt || now;
    patrol.activity.push(buildActivity(req, 'started', 'Patrol started.'));
    await patrol.save();
  }
  return res.json({ patrol: serializePatrol(patrol) });
});

router.post('/:id/verify-checkpoint', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const body = ensureObjectBody(req.body);
  const { qrToken, checkpointCode, notes = '' } = body;

  const hasQr = typeof qrToken === 'string' && qrToken.trim().length > 0;
  const hasCode = typeof checkpointCode === 'string' && checkpointCode.trim().length > 0;
  if (!hasQr && !hasCode) {
    return res.status(400).json({ message: 'Scan a checkpoint QR code or enter its code.' });
  }
  if (typeof notes !== 'string' || notes.trim().length > 500) {
    return res.status(400).json({ message: 'Notes must be 500 characters or fewer.' });
  }

  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only verify checkpoints for your assigned patrols.' });
  }
  if (['completed', 'cancelled'].includes(patrol.status)) {
    return res.status(409).json({ message: 'This patrol is already closed.' });
  }

  const checkpointIds = patrol.checkpoints.map((v) => v.checkpoint);
  const masterCheckpoints = await PatrolCheckpoint.find({ _id: { $in: checkpointIds } });

  let matchedMaster = null;
  let verifiedVia = 'manual';
  if (hasQr) {
    const submitted = qrToken.trim();
    matchedMaster = masterCheckpoints.find((cp) => safeEqualString(cp.qrToken, submitted));
    verifiedVia = 'qr';
    if (!matchedMaster) {
      return res.status(400).json({
        message: 'QR code does not match any checkpoint on this patrol.',
      });
    }
  } else {
    const normalized = checkpointCode.trim().toUpperCase().replace(/\s+/g, '-');
    matchedMaster = masterCheckpoints.find((cp) => cp.code === normalized);
    if (!matchedMaster) {
      return res.status(400).json({
        message: `Checkpoint code ${normalized} is not assigned to this patrol.`,
      });
    }
  }

  const visit = patrol.checkpoints.find(
    (v) => v.checkpoint.toString() === matchedMaster._id.toString(),
  );
  if (!visit) {
    return res.status(404).json({ message: 'Checkpoint visit not found on this patrol.' });
  }
  if (visit.status === 'verified') {
    return res.status(409).json({ message: `${visit.name} has already been verified.` });
  }

  const now = new Date();
  if (patrol.status !== 'in_progress') {
    patrol.status = 'in_progress';
    patrol.startedAt = patrol.startedAt || now;
    patrol.activity.push(buildActivity(req, 'started', 'Patrol started automatically on first check-in.'));
  }

  visit.status = 'verified';
  visit.scannedAt = now;
  visit.scannedBy = req.user._id;
  visit.scannedByName = req.user.name;
  visit.verifiedVia = verifiedVia;
  if (notes.trim()) visit.notes = notes.trim();

  patrol.activity.push(
    buildActivity(
      req,
      'checkpoint_verified',
      `Verified ${visit.name} (${visit.code}) via ${verifiedVia.toUpperCase()}.`,
    ),
  );

  const allDone = patrol.checkpoints.every((v) => v.status !== 'pending');
  if (allDone) {
    patrol.status = 'completed';
    patrol.completedAt = now;
    patrol.activity.push(
      buildActivity(req, 'completed', 'All checkpoints completed; patrol finished.'),
    );
  }

  await patrol.save();
  return res.json({
    patrol: serializePatrol(patrol, now),
    verifiedCheckpoint: {
      code: visit.code,
      name: visit.name,
      scannedAt: now,
      verifiedVia,
    },
  });
});

router.post('/:id/skip-checkpoint', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const body = ensureObjectBody(req.body);
  const { checkpointId, notes = '' } = body;
  if (!mongoose.isValidObjectId(checkpointId)) {
    return res.status(400).json({ message: 'Choose a valid checkpoint.' });
  }
  if (typeof notes !== 'string' || notes.trim().length < 5 || notes.trim().length > 500) {
    return res.status(400).json({ message: 'Provide a reason for skipping (at least 5 characters).' });
  }

  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only update patrols assigned to you.' });
  }
  if (['completed', 'cancelled'].includes(patrol.status)) {
    return res.status(409).json({ message: 'This patrol is already closed.' });
  }

  const visit = patrol.checkpoints.find((v) => v.checkpoint.toString() === checkpointId);
  if (!visit) return res.status(404).json({ message: 'Checkpoint not found on this patrol.' });
  if (visit.status === 'verified') {
    return res.status(409).json({ message: 'A verified checkpoint cannot be skipped.' });
  }

  const now = new Date();
  visit.status = 'skipped';
  visit.scannedAt = now;
  visit.scannedBy = req.user._id;
  visit.scannedByName = req.user.name;
  visit.notes = notes.trim();
  patrol.activity.push(
    buildActivity(req, 'checkpoint_skipped', `Skipped ${visit.name} (${visit.code}): ${notes.trim()}`),
  );

  if (patrol.checkpoints.every((v) => v.status !== 'pending')) {
    patrol.status = 'completed';
    patrol.completedAt = now;
    patrol.activity.push(buildActivity(req, 'completed', 'Patrol completed with remaining checkpoints processed.'));
  }

  await patrol.save();
  return res.json({ patrol: serializePatrol(patrol, now) });
});

router.post('/:id/complete', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only complete patrols assigned to you.' });
  }
  if (['completed', 'cancelled'].includes(patrol.status)) {
    return res.status(409).json({ message: 'This patrol is already closed.' });
  }

  const now = new Date();
  patrol.status = 'completed';
  patrol.startedAt = patrol.startedAt || now;
  patrol.completedAt = now;
  patrol.activity.push(buildActivity(req, 'completed', 'Patrol marked completed.'));
  await patrol.save();
  return res.json({ patrol: serializePatrol(patrol, now) });
});

router.post('/:id/incidents', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid patrol.' });
  }
  const body = ensureObjectBody(req.body);
  const { checkpointId, title, description, category = 'security_concern', location } = body;

  if (
    typeof title !== 'string' || title.trim().length < 5 || title.trim().length > 120 ||
    typeof description !== 'string' || description.trim().length < 10 || description.trim().length > 3000 ||
    typeof category !== 'string' || !incidentCategories.includes(category) ||
    (location !== undefined && (typeof location !== 'string' || location.trim().length < 2 || location.trim().length > 160)) ||
    (checkpointId !== undefined && checkpointId !== null && !mongoose.isValidObjectId(checkpointId))
  ) {
    return res.status(400).json({
      message: 'Enter a valid incident title, description, category and location.',
    });
  }

  const patrol = await PatrolSchedule.findById(req.params.id);
  if (!patrol) return res.status(404).json({ message: 'Patrol schedule not found.' });
  if (!canAccessPatrol(req.user, patrol)) {
    return res.status(403).json({ message: 'You can only report incidents on your assigned patrols.' });
  }

  let visit = null;
  if (checkpointId) {
    visit = patrol.checkpoints.find((v) => v.checkpoint.toString() === checkpointId);
    if (!visit) {
      return res.status(404).json({ message: 'Checkpoint not found on this patrol.' });
    }
  }

  const resolvedLocation = (location?.trim() || visit?.location || patrol.title).slice(0, 160);
  const now = new Date();
  let incident;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const candidate = new Incident({
      reference: makeIncidentReference(now),
      reportedBy: req.user._id,
      title: title.trim(),
      description: `${description.trim()}\n\n[Patrol: ${patrol.reference}${visit ? ` · Checkpoint: ${visit.code}` : ''}]`,
      category,
      location: resolvedLocation,
      reportedAt: now,
      status: 'reported',
      history: [
        {
          status: 'reported',
          note: `Reported during patrol ${patrol.reference}${visit ? ` at ${visit.name} (${visit.code})` : ''}.`,
          changedBy: req.user._id,
          changedByName: req.user.name,
          changedByRole: req.user.role,
          createdAt: now,
        },
      ],
    });
    candidate.notificationOutbox.push(buildIncidentReportedNotification(candidate));
    try {
      await candidate.save();
      incident = candidate;
      break;
    } catch (error) {
      if (error.code !== 11000 || attempt === 2) throw error;
    }
  }

  if (visit) {
    visit.incidentId = incident._id;
    visit.incidentReference = incident.reference;
  }
  patrol.activity.push(
    buildActivity(
      req,
      'incident_reported',
      `Reported incident ${incident.reference}${visit ? ` at ${visit.code}` : ''}: ${incident.title}.`,
    ),
  );
  await patrol.save();

  return res.status(201).json({
    patrol: serializePatrol(patrol, now),
    incident: {
      id: incident._id.toString(),
      reference: incident.reference,
      title: incident.title,
      category: incident.category,
      location: incident.location,
      status: incident.status,
      reportedAt: incident.reportedAt,
    },
  });
});

export default router;
