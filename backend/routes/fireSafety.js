import { Router } from 'express';
import mongoose from 'mongoose';
import FireEquipment, {
  fireEquipmentTypes,
  fireSafetyStatuses,
  inspectionResults,
} from '../models/FireEquipment.js';
import Notification from '../models/Notification.js';
import User from '../models/User.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
const DAY_MS = 24 * 60 * 60 * 1000;
const INSPECTION_SOON_DAYS = 14;
const EXPIRY_SOON_DAYS = 30;
const pressureStatuses = ['normal', 'low', 'overcharged', 'not_applicable'];

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const ensureObjectBody = (body) =>
  body && typeof body === 'object' && !Array.isArray(body) ? body : {};

const parseDate = (value) => {
  if (typeof value !== 'string' || !value.trim()) return null;
  const parsed = new Date(value.trim());
  return Number.isNaN(parsed.getTime()) ? null : parsed;
};

const computeAlertFlags = (item, now = new Date()) => {
  const expired = Boolean(item.expiryDate && item.expiryDate < now);
  const expiringSoon = Boolean(
    item.expiryDate &&
      !expired &&
      item.expiryDate <= new Date(now.getTime() + EXPIRY_SOON_DAYS * DAY_MS),
  );
  const inspectionOverdue = Boolean(
    item.nextInspectionDue && item.nextInspectionDue < now,
  );
  const inspectionDueSoon = Boolean(
    item.nextInspectionDue &&
      !inspectionOverdue &&
      item.nextInspectionDue <=
        new Date(now.getTime() + INSPECTION_SOON_DAYS * DAY_MS),
  );
  const effectiveStatus = expired ? 'expired' : item.status;
  return {
    effectiveStatus,
    expired,
    expiringSoon,
    inspectionOverdue,
    inspectionDueSoon,
    hasAlert:
      expired ||
      expiringSoon ||
      inspectionOverdue ||
      inspectionDueSoon ||
      item.status === 'needs_maintenance' ||
      item.status === 'out_of_service',
  };
};

const serializeInspection = (entry, equipment = null) => ({
  id: entry._id ? entry._id.toString() : '',
  ...(equipment
    ? {
        equipmentId: equipment._id.toString(),
        assetCode: equipment.assetCode,
        equipmentName: equipment.name,
        location: equipment.location,
      }
    : {}),
  result: entry.result,
  pressureStatus: entry.pressureStatus || 'normal',
  sealIntact: entry.sealIntact ?? true,
  accessible: entry.accessible ?? true,
  notes: entry.notes || '',
  nextInspectionDue: entry.nextInspectionDue,
  inspectorName: entry.inspectorName,
  inspectorRole: entry.inspectorRole,
  inspectedAt: entry.inspectedAt,
});

const serializeEquipment = (item, now = new Date()) => {
  const flags = computeAlertFlags(item, now);
  return {
    id: item._id.toString(),
    assetCode: item.assetCode,
    name: item.name,
    type: item.type,
    capacity: item.capacity || '',
    manufacturer: item.manufacturer || '',
    modelNumber: item.modelNumber || '',
    serialNumber: item.serialNumber || '',
    building: item.building || '',
    floor: item.floor || '',
    zone: item.zone || 'General',
    location: item.location,
    status: item.status,
    effectiveStatus: flags.effectiveStatus,
    installedAt: item.installedAt,
    expiryDate: item.expiryDate || null,
    inspectionFrequencyDays: item.inspectionFrequencyDays ?? 90,
    lastInspectedAt: item.lastInspectedAt || null,
    nextInspectionDue: item.nextInspectionDue,
    notes: item.notes || '',
    expired: flags.expired,
    expiringSoon: flags.expiringSoon,
    inspectionOverdue: flags.inspectionOverdue,
    inspectionDueSoon: flags.inspectionDueSoon,
    hasAlert: flags.hasAlert,
    inspectionCount: (item.inspections || []).length,
    inspections: (item.inspections || []).map((entry) =>
      serializeInspection(entry),
    ),
    createdByName: item.createdByName || '',
    createdAt: item.createdAt,
    updatedAt: item.updatedAt,
  };
};

// ---------------------------------------------------------------------------
// Dashboard, Alerts & Community Inspection History
// ---------------------------------------------------------------------------

router.get('/summary', allowRoles('admin', 'security'), async (_req, res) => {
  const now = new Date();
  const items = await FireEquipment.find().lean();

  const summary = {
    total: items.length,
    operational: 0,
    needsMaintenance: 0,
    outOfService: 0,
    expired: 0,
    expiringSoon: 0,
    inspectionOverdue: 0,
    inspectionDueSoon: 0,
    alertsTotal: 0,
  };

  for (const item of items) {
    const flags = computeAlertFlags(item, now);
    if (flags.effectiveStatus === 'operational') summary.operational += 1;
    if (flags.effectiveStatus === 'needs_maintenance') {
      summary.needsMaintenance += 1;
    }
    if (flags.effectiveStatus === 'out_of_service') summary.outOfService += 1;
    if (flags.expired) summary.expired += 1;
    if (flags.expiringSoon) summary.expiringSoon += 1;
    if (flags.inspectionOverdue) summary.inspectionOverdue += 1;
    if (flags.inspectionDueSoon) summary.inspectionDueSoon += 1;
    if (flags.hasAlert) summary.alertsTotal += 1;
  }

  return res.json({ summary });
});

router.get('/inspections', allowRoles('admin', 'security'), async (req, res) => {
  const { search = '', result = 'all' } = req.query;
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (result !== 'all' && !inspectionResults.includes(result)) {
    return res.status(400).json({ message: 'Choose a valid inspection result filter.' });
  }

  const items = await FireEquipment.find({ 'inspections.0': { $exists: true } }).lean();
  const term = search.trim().toLowerCase();
  const entries = [];
  for (const item of items) {
    for (const entry of item.inspections || []) {
      if (result !== 'all' && entry.result !== result) continue;
      if (term) {
        const haystack = [
          item.assetCode,
          item.name,
          item.location,
          entry.inspectorName,
          entry.notes || '',
        ]
          .join(' ')
          .toLowerCase();
        if (!haystack.includes(term)) continue;
      }
      entries.push(serializeInspection(entry, item));
    }
  }
  entries.sort((a, b) => new Date(b.inspectedAt) - new Date(a.inspectedAt));
  return res.json({ inspections: entries.slice(0, 300) });
});

router.post('/send-reminders', allowRoles('admin'), async (_req, res) => {
  const now = new Date();
  const items = await FireEquipment.find().lean();
  const alerts = items
    .map((item) => ({ item, flags: computeAlertFlags(item, now) }))
    .filter(({ flags }) => flags.expired || flags.expiringSoon || flags.inspectionOverdue || flags.inspectionDueSoon);

  if (alerts.length === 0) {
    return res.json({ remindersSent: 0, flaggedEquipment: 0 });
  }

  const staff = await User.find({ role: { $in: ['admin', 'security'] } })
    .select('_id')
    .lean();
  const dateKey = now.toISOString().slice(0, 10);

  let sent = 0;
  for (const { item, flags } of alerts.slice(0, 50)) {
    const reasons = [];
    if (flags.expired) reasons.push('expired');
    else if (flags.expiringSoon) reasons.push('expiring soon');
    if (flags.inspectionOverdue) reasons.push('inspection overdue');
    else if (flags.inspectionDueSoon) reasons.push('inspection due soon');
    const title = `Fire safety alert: ${item.assetCode}`;
    const message = `${item.name} at ${item.location} needs attention (${reasons.join(', ')}).`;

    const outcomes = await Promise.allSettled(
      staff.map((user) =>
        Notification.updateOne(
          {
            recipient: user._id,
            eventKey: `fire:${item._id}:${dateKey}`,
          },
          {
            $setOnInsert: {
              recipient: user._id,
              eventKey: `fire:${item._id}:${dateKey}`,
              type: 'incident_updated',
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
    sent += outcomes.filter((o) => o.status === 'fulfilled').length;
  }

  return res.json({ remindersSent: sent, flaggedEquipment: alerts.length });
});

// ---------------------------------------------------------------------------
// Equipment CRUD & Inspections
// ---------------------------------------------------------------------------

router.get('/', allowRoles('admin', 'security'), async (req, res) => {
  const {
    search = '',
    status = 'all',
    type = 'all',
    zone = 'all',
    alertsOnly = 'false',
  } = req.query;

  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (status !== 'all' && !fireSafetyStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid safety status.' });
  }
  if (type !== 'all' && !fireEquipmentTypes.includes(type)) {
    return res.status(400).json({ message: 'Choose a valid equipment type.' });
  }
  if (typeof zone !== 'string' || zone.length > 60) {
    return res.status(400).json({ message: 'Choose a valid zone filter.' });
  }

  const query = {};
  if (type !== 'all') query.type = type;
  if (zone !== 'all' && zone.trim()) query.zone = zone.trim();
  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { assetCode: pattern },
      { name: pattern },
      { location: pattern },
      { building: pattern },
      { zone: pattern },
      { serialNumber: pattern },
      { manufacturer: pattern },
    ];
  }

  const now = new Date();
  const rows = await FireEquipment.find(query).sort({
    nextInspectionDue: 1,
    assetCode: 1,
  });

  let serialized = rows.map((row) => serializeEquipment(row, now));
  if (status !== 'all') {
    serialized = serialized.filter((item) => item.effectiveStatus === status);
  }
  if (alertsOnly === 'true') {
    serialized = serialized.filter((item) => item.hasAlert);
  }

  return res.json({ equipment: serialized });
});

router.post('/', allowRoles('admin'), async (req, res) => {
  const body = ensureObjectBody(req.body);
  const {
    assetCode,
    name,
    type,
    capacity = '',
    manufacturer = '',
    modelNumber = '',
    serialNumber = '',
    building = '',
    floor = '',
    zone = 'General',
    location,
    status = 'operational',
    installedAt,
    expiryDate = null,
    inspectionFrequencyDays = 90,
    nextInspectionDue,
    notes = '',
  } = body;

  if (
    typeof assetCode !== 'string' || assetCode.trim().length < 2 || assetCode.trim().length > 32 ||
    typeof name !== 'string' || name.trim().length < 2 || name.trim().length > 120 ||
    !fireEquipmentTypes.includes(type) ||
    typeof location !== 'string' || location.trim().length < 2 || location.trim().length > 160 ||
    !fireSafetyStatuses.includes(status) ||
    typeof inspectionFrequencyDays !== 'number' || !Number.isInteger(inspectionFrequencyDays) ||
    inspectionFrequencyDays < 7 || inspectionFrequencyDays > 1095
  ) {
    return res.status(400).json({
      message: 'Enter valid asset code, name, equipment type, location, status and inspection frequency.',
    });
  }

  const parsedInstalled = parseDate(installedAt);
  if (!parsedInstalled) {
    return res.status(400).json({ message: 'Provide a valid installation date.' });
  }
  let parsedExpiry = null;
  if (expiryDate !== null && expiryDate !== undefined && expiryDate !== '') {
    parsedExpiry = parseDate(expiryDate);
    if (!parsedExpiry) {
      return res.status(400).json({ message: 'Provide a valid expiry date.' });
    }
  }
  const parsedNextDue = nextInspectionDue
    ? parseDate(nextInspectionDue)
    : new Date(parsedInstalled.getTime() + inspectionFrequencyDays * DAY_MS);
  if (!parsedNextDue) {
    return res.status(400).json({ message: 'Provide a valid next inspection date.' });
  }

  const normalizedCode = assetCode.trim().toUpperCase().replace(/\s+/g, '-');
  const existing = await FireEquipment.findOne({ assetCode: normalizedCode });
  if (existing) {
    return res.status(409).json({
      message: `Asset code ${normalizedCode} already exists.`,
    });
  }

  const created = await FireEquipment.create({
    assetCode: normalizedCode,
    name: name.trim(),
    type,
    capacity: typeof capacity === 'string' ? capacity.trim().slice(0, 40) : '',
    manufacturer: typeof manufacturer === 'string' ? manufacturer.trim().slice(0, 80) : '',
    modelNumber: typeof modelNumber === 'string' ? modelNumber.trim().slice(0, 80) : '',
    serialNumber: typeof serialNumber === 'string' ? serialNumber.trim().slice(0, 80) : '',
    building: typeof building === 'string' ? building.trim().slice(0, 60) : '',
    floor: typeof floor === 'string' ? floor.trim().slice(0, 30) : '',
    zone: typeof zone === 'string' && zone.trim() ? zone.trim().slice(0, 60) : 'General',
    location: location.trim(),
    status,
    installedAt: parsedInstalled,
    expiryDate: parsedExpiry,
    inspectionFrequencyDays,
    nextInspectionDue: parsedNextDue,
    notes: typeof notes === 'string' ? notes.trim().slice(0, 1000) : '',
    createdBy: req.user._id,
    createdByName: req.user.name,
  });

  return res.status(201).json({ equipment: serializeEquipment(created) });
});

router.get('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid equipment item.' });
  }
  const item = await FireEquipment.findById(req.params.id);
  if (!item) return res.status(404).json({ message: 'Fire safety equipment not found.' });
  return res.json({ equipment: serializeEquipment(item) });
});

router.patch('/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid equipment item.' });
  }
  const body = ensureObjectBody(req.body);
  const {
    assetCode,
    name,
    type,
    capacity,
    manufacturer,
    modelNumber,
    serialNumber,
    building,
    floor,
    zone,
    location,
    status,
    installedAt,
    expiryDate,
    inspectionFrequencyDays,
    nextInspectionDue,
    notes,
  } = body;

  if (
    (assetCode !== undefined && (typeof assetCode !== 'string' || assetCode.trim().length < 2 || assetCode.trim().length > 32)) ||
    (name !== undefined && (typeof name !== 'string' || name.trim().length < 2 || name.trim().length > 120)) ||
    (type !== undefined && !fireEquipmentTypes.includes(type)) ||
    (location !== undefined && (typeof location !== 'string' || location.trim().length < 2 || location.trim().length > 160)) ||
    (status !== undefined && !fireSafetyStatuses.includes(status)) ||
    (inspectionFrequencyDays !== undefined && (typeof inspectionFrequencyDays !== 'number' || !Number.isInteger(inspectionFrequencyDays) || inspectionFrequencyDays < 7 || inspectionFrequencyDays > 1095))
  ) {
    return res.status(400).json({ message: 'Enter valid fire safety equipment details.' });
  }

  const item = await FireEquipment.findById(req.params.id);
  if (!item) return res.status(404).json({ message: 'Fire safety equipment not found.' });

  if (assetCode !== undefined) {
    const normalized = assetCode.trim().toUpperCase().replace(/\s+/g, '-');
    if (normalized !== item.assetCode) {
      const duplicate = await FireEquipment.findOne({ assetCode: normalized });
      if (duplicate) {
        return res.status(409).json({ message: `Asset code ${normalized} already exists.` });
      }
      item.assetCode = normalized;
    }
  }
  if (name !== undefined) item.name = name.trim();
  if (type !== undefined) item.type = type;
  if (capacity !== undefined) item.capacity = String(capacity).trim().slice(0, 40);
  if (manufacturer !== undefined) item.manufacturer = String(manufacturer).trim().slice(0, 80);
  if (modelNumber !== undefined) item.modelNumber = String(modelNumber).trim().slice(0, 80);
  if (serialNumber !== undefined) item.serialNumber = String(serialNumber).trim().slice(0, 80);
  if (building !== undefined) item.building = String(building).trim().slice(0, 60);
  if (floor !== undefined) item.floor = String(floor).trim().slice(0, 30);
  if (zone !== undefined) item.zone = String(zone).trim().slice(0, 60) || 'General';
  if (location !== undefined) item.location = location.trim();
  if (status !== undefined) item.status = status;
  if (notes !== undefined) item.notes = String(notes).trim().slice(0, 1000);
  if (inspectionFrequencyDays !== undefined) {
    item.inspectionFrequencyDays = inspectionFrequencyDays;
  }
  if (installedAt !== undefined) {
    const parsed = parseDate(installedAt);
    if (!parsed) return res.status(400).json({ message: 'Provide a valid installation date.' });
    item.installedAt = parsed;
  }
  if (Object.prototype.hasOwnProperty.call(body, 'expiryDate')) {
    if (expiryDate === null || expiryDate === '') {
      item.expiryDate = null;
    } else {
      const parsed = parseDate(expiryDate);
      if (!parsed) return res.status(400).json({ message: 'Provide a valid expiry date.' });
      item.expiryDate = parsed;
    }
  }
  if (nextInspectionDue !== undefined) {
    const parsed = parseDate(nextInspectionDue);
    if (!parsed) return res.status(400).json({ message: 'Provide a valid next inspection date.' });
    item.nextInspectionDue = parsed;
  }

  await item.save();
  return res.json({ equipment: serializeEquipment(item) });
});

router.post('/:id/inspections', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid equipment item.' });
  }
  const body = ensureObjectBody(req.body);
  const {
    result,
    pressureStatus = 'normal',
    sealIntact = true,
    accessible = true,
    notes = '',
    nextInspectionDue,
  } = body;

  if (!inspectionResults.includes(result)) {
    return res.status(400).json({ message: 'Select a valid inspection result.' });
  }
  if (!pressureStatuses.includes(pressureStatus)) {
    return res.status(400).json({ message: 'Select a valid pressure status.' });
  }
  if (typeof sealIntact !== 'boolean' || typeof accessible !== 'boolean') {
    return res.status(400).json({ message: 'Seal and accessibility checks must be boolean.' });
  }
  if (typeof notes !== 'string' || notes.trim().length > 1000) {
    return res.status(400).json({ message: 'Notes must be 1000 characters or fewer.' });
  }

  const item = await FireEquipment.findById(req.params.id);
  if (!item) return res.status(404).json({ message: 'Fire safety equipment not found.' });

  const now = new Date();
  const nextDue = nextInspectionDue
    ? parseDate(nextInspectionDue)
    : new Date(now.getTime() + (item.inspectionFrequencyDays || 90) * DAY_MS);
  if (!nextDue || nextDue <= now) {
    return res.status(400).json({
      message: 'Next inspection due date must be in the future.',
    });
  }

  item.inspections.push({
    result,
    pressureStatus,
    sealIntact,
    accessible,
    notes: notes.trim(),
    nextInspectionDue: nextDue,
    inspectorId: req.user._id,
    inspectorName: req.user.name,
    inspectorRole: req.user.role,
    inspectedAt: now,
  });
  item.lastInspectedAt = now;
  item.nextInspectionDue = nextDue;

  if (result === 'passed') {
    item.status = item.expiryDate && item.expiryDate < now ? 'expired' : 'operational';
  } else if (result === 'needs_attention') {
    item.status = 'needs_maintenance';
  } else {
    item.status = 'out_of_service';
  }

  await item.save();
  return res.status(201).json({ equipment: serializeEquipment(item, now) });
});

router.delete('/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid equipment item.' });
  }
  const item = await FireEquipment.findById(req.params.id);
  if (!item) return res.status(404).json({ message: 'Fire safety equipment not found.' });
  await item.deleteOne();
  return res.json({ removed: true });
});

export default router;
