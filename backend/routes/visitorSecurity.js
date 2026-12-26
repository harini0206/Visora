import { Router } from 'express';
import mongoose from 'mongoose';
import VisitorSecurityRecord, {
  securityAuditActions,
  securityStatuses,
} from '../models/VisitorSecurityRecord.js';
import VisitorSecurityAudit from '../models/VisitorSecurityAudit.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
const imagePattern = /^data:image\/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})$/;

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

const ensureObjectBody = (body) =>
  body && typeof body === 'object' && !Array.isArray(body) ? body : {};

const buildAuditEntry = (req, action, summary, { previousStatus = null, nextStatus = null } = {}) => ({
  action,
  actorId: req.user._id,
  actorName: req.user.name,
  actorRole: req.user.role,
  summary: summary.slice(0, 500),
  previousStatus,
  nextStatus,
  createdAt: new Date(),
});

const persistAudit = async (req, record, entry) => {
  await VisitorSecurityAudit.create({
    recordId: record._id.toString(),
    visitorName: record.visitorName,
    phone: record.phone,
    ...entry,
  });
};

const serializeRecord = (record, includePhoto = false) => ({
  id: record._id.toString(),
  visitorName: record.visitorName,
  phone: record.phone,
  hasPhoto: Boolean(record.hasPhoto || record.photo),
  ...(includePhoto && record.photo ? { photo: record.photo } : {}),
  reason: record.reason,
  status: record.status,
  createdByName: record.createdByName,
  lastReviewedAt: record.lastReviewedAt || null,
  lastReviewedByName: record.lastReviewedByName || null,
  createdAt: record.createdAt,
  updatedAt: record.updatedAt,
  audit: record.audit.map((item) => ({
    id: item._id.toString(),
    action: item.action,
    actorName: item.actorName,
    actorRole: item.actorRole,
    summary: item.summary,
    previousStatus: item.previousStatus || null,
    nextStatus: item.nextStatus || null,
    createdAt: item.createdAt,
  })),
});

const serializeAudit = (entry) => ({
  id: entry._id.toString(),
  recordId: entry.recordId,
  visitorName: entry.visitorName,
  phone: entry.phone,
  action: entry.action,
  actorName: entry.actorName,
  actorRole: entry.actorRole,
  summary: entry.summary,
  previousStatus: entry.previousStatus || null,
  nextStatus: entry.nextStatus || null,
  createdAt: entry.createdAt,
});

const computeSummary = async () => {
  const counts = await VisitorSecurityRecord.aggregate([
    { $group: { _id: '$status', count: { $sum: 1 } } },
  ]);
  const summary = { flagged: 0, blacklisted: 0, cleared: 0, total: 0 };
  for (const row of counts) {
    if (Object.prototype.hasOwnProperty.call(summary, row._id)) {
      summary[row._id] = row.count;
      summary.total += row.count;
    }
  }
  return summary;
};

const isValidPhoto = (photo) =>
  photo === null ||
  (typeof photo === 'string' && photo.length <= 3000000 && imagePattern.test(photo));

router.get('/', allowRoles('admin', 'security'), async (req, res) => {
  const { search = '', status = 'all' } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (status !== 'all' && !securityStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid visitor security status.' });
  }

  const query = {};
  if (status !== 'all') query.status = status;
  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { visitorName: pattern },
      { phone: pattern },
      { reason: pattern },
      { createdByName: pattern },
    ];
  }

  const [records, summary] = await Promise.all([
    VisitorSecurityRecord.find(query).sort({ updatedAt: -1, _id: -1 }),
    computeSummary(),
  ]);

  return res.json({
    records: records.map((record) => serializeRecord(record)),
    summary,
  });
});

router.get('/audit', allowRoles('admin', 'security'), async (req, res) => {
  const { search = '', action = 'all', recordId = '' } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (action !== 'all' && !securityAuditActions.includes(action)) {
    return res.status(400).json({ message: 'Choose a valid audit action.' });
  }
  if (typeof recordId !== 'string' || recordId.length > 32) {
    return res.status(400).json({ message: 'Choose a valid record identifier.' });
  }

  const query = {};
  if (action !== 'all') query.action = action;
  if (recordId.trim()) query.recordId = recordId.trim();
  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { visitorName: pattern },
      { phone: pattern },
      { actorName: pattern },
      { summary: pattern },
    ];
  }

  const entries = await VisitorSecurityAudit.find(query)
    .sort({ createdAt: -1, _id: -1 })
    .limit(300);

  return res.json({ audit: entries.map(serializeAudit) });
});

router.post('/', allowRoles('admin', 'security'), async (req, res) => {
  const body = ensureObjectBody(req.body);
  const { visitorName, phone, reason, status = 'flagged', photo = null } = body;

  if (
    typeof visitorName !== 'string' || visitorName.trim().length < 2 || visitorName.trim().length > 100 ||
    typeof phone !== 'string' || phone.trim().length < 5 || phone.trim().length > 30 ||
    typeof reason !== 'string' || reason.trim().length < 5 || reason.trim().length > 1000 ||
    !securityStatuses.includes(status)
  ) {
    return res.status(400).json({ message: 'Enter a valid visitor name, phone, reason and status.' });
  }
  if (!isValidPhoto(photo)) {
    return res.status(400).json({ message: 'Photo must be a JPEG, PNG or WebP image no larger than 2.2 MB.' });
  }

  const now = new Date();
  const entry = buildAuditEntry(
    req,
    'created',
    `Record created with status ${status}.`,
    { nextStatus: status },
  );
  const record = new VisitorSecurityRecord({
    visitorName: visitorName.trim(),
    phone: phone.trim(),
    reason: reason.trim(),
    status,
    photo,
    hasPhoto: Boolean(photo),
    createdBy: req.user._id,
    createdByName: req.user.name,
    createdAt: now,
    updatedAt: now,
    audit: [entry],
  });

  await record.save();
  await persistAudit(req, record, entry);
  return res.status(201).json({ record: serializeRecord(record, true) });
});

router.get('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid record.' });
  }
  const record = await VisitorSecurityRecord.findById(req.params.id).select('+photo');
  if (!record) {
    return res.status(404).json({ message: 'Visitor security record not found.' });
  }
  return res.json({ record: serializeRecord(record, true) });
});

router.patch('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid record.' });
  }
  const body = ensureObjectBody(req.body);
  const hasPhotoField = Object.prototype.hasOwnProperty.call(body, 'photo');
  const { visitorName, phone, reason, status, photo, reviewNote } = body;

  if (
    (visitorName !== undefined && (typeof visitorName !== 'string' || visitorName.trim().length < 2 || visitorName.trim().length > 100)) ||
    (phone !== undefined && (typeof phone !== 'string' || phone.trim().length < 5 || phone.trim().length > 30)) ||
    (reason !== undefined && (typeof reason !== 'string' || reason.trim().length < 5 || reason.trim().length > 1000)) ||
    (status !== undefined && !securityStatuses.includes(status)) ||
    (hasPhotoField && !isValidPhoto(photo)) ||
    (reviewNote !== undefined && (typeof reviewNote !== 'string' || reviewNote.trim().length > 400))
  ) {
    return res.status(400).json({ message: 'Enter valid visitor details, status and review note.' });
  }

  const query = VisitorSecurityRecord.findById(req.params.id);
  if (hasPhotoField) query.select('+photo');
  const record = await query;
  if (!record) {
    return res.status(404).json({ message: 'Visitor security record not found.' });
  }

  const changes = [];
  let previousStatus = null;
  let nextStatus = null;

  if (visitorName !== undefined) {
    const trimmed = visitorName.trim();
    if (record.visitorName !== trimmed) {
      record.visitorName = trimmed;
      changes.push('visitor name');
    }
  }
  if (phone !== undefined) {
    const trimmed = phone.trim();
    if (record.phone !== trimmed) {
      record.phone = trimmed;
      changes.push('phone');
    }
  }
  if (reason !== undefined) {
    const trimmed = reason.trim();
    if (record.reason !== trimmed) {
      record.reason = trimmed;
      changes.push('reason');
    }
  }
  if (status !== undefined && record.status !== status) {
    previousStatus = record.status;
    nextStatus = status;
    record.status = status;
    changes.push(`status (${previousStatus} -> ${nextStatus})`);
  }
  if (hasPhotoField && record.photo !== photo) {
    record.photo = photo;
    record.hasPhoto = Boolean(photo);
    changes.push(photo ? 'photo' : 'photo removed');
  }

  const trimmedNote = typeof reviewNote === 'string' ? reviewNote.trim() : '';
  const now = new Date();
  record.updatedAt = now;
  const action = changes.length > 0 ? 'updated' : 'reviewed';
  if (action === 'reviewed' || trimmedNote) {
    record.lastReviewedAt = now;
    record.lastReviewedByName = req.user.name;
  }

  let summary;
  if (changes.length > 0) {
    summary = `Updated ${changes.join(', ')}.`;
  } else {
    summary = 'Record reviewed; no field changes.';
  }
  if (trimmedNote) {
    summary = `${summary} Note: ${trimmedNote}`;
  }

  const entry = buildAuditEntry(req, action, summary, { previousStatus, nextStatus });
  record.audit.push(entry);

  await record.save();
  await persistAudit(req, record, entry);
  return res.json({ record: serializeRecord(record, hasPhotoField) });
});

router.delete('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid record.' });
  }
  const record = await VisitorSecurityRecord.findById(req.params.id);
  if (!record) {
    return res.status(404).json({ message: 'Visitor security record not found.' });
  }

  const entry = buildAuditEntry(
    req,
    'removed',
    `Removed ${record.status} record for ${record.visitorName} (${record.phone}).`,
    { previousStatus: record.status },
  );
  await persistAudit(req, record, entry);
  await record.deleteOne();
  return res.json({ removed: true });
});

export default router;
