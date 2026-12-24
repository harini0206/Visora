import { Router } from 'express';
import { createHash, randomBytes } from 'node:crypto';
import mongoose from 'mongoose';
import Visitor from '../models/Visitor.js';
import User from '../models/User.js';
import { syncParkingForVisitor } from '../services/parking.js';
import {
  notifyVisitorActivity,
  notifyVisitorApproved,
  notifyVisitorRejected,
  notifyVisitorRegistered,
  notifyVisitorRequestCreated,
} from '../services/visitor_notifications.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
const visibleTo = (user) => (user.role === 'resident' ? { resident: user._id } : {});
const parseScheduleBoundary = (value, endOfDay = false) => {
  if (typeof value !== 'string') return null;
  const dateOnly = /^\d{4}-\d{2}-\d{2}$/.test(value);
  const parsed = dateOnly
    ? new Date(`${value}T${endOfDay ? '23:59:59.999' : '00:00:00.000'}`)
    : new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
};

const hashPassToken = (token) =>
  createHash('sha256').update(token).digest('hex');

const isPassToken = (token) =>
  typeof token === 'string' && /^[A-Za-z0-9_-]{43}$/.test(token);

const passVisitorDetails = (visitor, { includeContact = false } = {}) => ({
  id: visitor._id.toString(),
  name: visitor.name,
  ...(includeContact ? { phone: visitor.phone } : {}),
  purpose: visitor.purpose,
  unit: visitor.unit,
  residentName: visitor.resident?.name || 'Resident',
  scheduledAt: visitor.scheduledAt,
  expectedDepartureAt: visitor.expectedDepartureAt,
  status: visitor.status,
});

const passUnavailable = (visitor, now) => {
  if (visitor.status === 'rejected') {
    return { status: 409, message: 'Rejected visitor requests do not have valid passes.' };
  }
  if (visitor.qrUsedAt || visitor.status === 'checked-out') {
    return { status: 409, message: 'This visitor pass has already been used.' };
  }
  if (!visitor.qrExpiresAt || visitor.qrExpiresAt <= now) {
    return { status: 410, message: 'This visitor pass has expired.' };
  }
  if (visitor.qrValidFrom && visitor.qrValidFrom > now) {
    return { status: 409, message: 'This visitor pass is not valid yet.' };
  }
  if (!['approved', 'checked-in'].includes(visitor.status)) {
    return { status: 409, message: 'Only approved visitor requests have valid passes.' };
  }
  return null;
};

const qrActionFor = (visitor) =>
  visitor.status === 'approved'
    ? 'check-in'
    : visitor.status === 'checked-in'
      ? 'check-out'
      : null;

const canTransition = (visitor, action, status) => {
  const transitions = {
    approve: visitor.status === 'pending' && status === 'approved',
    reject: visitor.status === 'pending' && status === 'rejected',
    'check-in': ['approved', 'checked-out'].includes(visitor.status) && status === 'checked-in',
    'check-out': visitor.status === 'checked-in' && status === 'checked-out',
  };
  return transitions[action] === true;
};

router.get('/pre-registrations', allowRoles('admin', 'resident'), async (req, res) => {
  const query = { isPreRegistration: true, ...visibleTo(req.user) };
  const { status } = req.query;
  if (status && status !== 'all') {
    if (!['pending', 'approved', 'rejected', 'checked-in', 'checked-out'].includes(status)) {
      return res.status(400).json({ message: 'Choose a valid visitor status.' });
    }
    query.status = status;
  }
  const requests = await Visitor.find(query)
    .populate('resident', 'name unit')
    .sort({ scheduledAt: -1 });
  return res.json({ requests });
});

router.post('/pre-registrations', allowRoles('resident'), async (req, res) => {
  const { name, phone, purpose, scheduledAt, expectedDepartureAt } = req.body ?? {};
  if (
    typeof name !== 'string' ||
    !name.trim() ||
    name.trim().length > 80 ||
    typeof phone !== 'string' ||
    !phone.trim() ||
    typeof purpose !== 'string' ||
    !purpose.trim() ||
    purpose.trim().length > 160
  ) {
    return res.status(400).json({ message: 'Enter a visitor name, phone number and purpose.' });
  }
  if (!/^[+\d\s().-]{7,20}$/.test(phone.trim())) {
    return res.status(400).json({ message: 'Enter a valid phone number.' });
  }
  const arrival = typeof scheduledAt === 'string' ? new Date(scheduledAt) : null;
  const departure = typeof expectedDepartureAt === 'string' ? new Date(expectedDepartureAt) : null;
  if (!arrival || Number.isNaN(arrival.getTime()) || !departure || Number.isNaN(departure.getTime())) {
    return res.status(400).json({ message: 'Enter a valid arrival and departure date and time.' });
  }
  if (arrival <= new Date()) {
    return res.status(400).json({ message: 'The arrival time must be in the future.' });
  }
  if (departure <= arrival) {
    return res.status(400).json({ message: 'Departure must be later than arrival.' });
  }
  const unit = req.user.unit?.trim();
  if (!unit) {
    return res.status(400).json({ message: 'Add a home or flat number to your resident profile before scheduling a visit.' });
  }

  const visitor = await Visitor.create({
    name: name.trim(),
    phone: phone.trim(),
    purpose: purpose.trim(),
    resident: req.user._id,
    unit,
    scheduledAt: arrival,
    expectedDepartureAt: departure,
    isPreRegistration: true,
    status: 'pending',
    createdBy: req.user._id,
  });
  await visitor.populate('resident', 'name unit');
  await notifyVisitorRequestCreated(visitor);
  return res.status(201).json({ visitor });
});

router.post('/pre-registrations/:id/pass', allowRoles('admin', 'resident'), async (req, res) => {
  const visitor = await Visitor.findOne({
    _id: req.params.id,
    isPreRegistration: true,
    ...visibleTo(req.user),
  })
    .select('+qrTokenHash')
    .populate('resident', 'name unit');
  if (!visitor) return res.status(404).json({ message: 'Visitor request not found.' });
  if (visitor.status !== 'approved') {
    return res.status(409).json({ message: 'Only approved visitor requests can receive a pass.' });
  }
  const validFrom = visitor.scheduledAt;
  const validUntil = visitor.expectedDepartureAt;
  if (!validFrom || !validUntil || validUntil <= new Date()) {
    return res.status(410).json({ message: 'This visitor request is outside its valid visit period.' });
  }

  const token = randomBytes(32).toString('base64url');
  visitor.qrTokenHash = hashPassToken(token);
  visitor.qrValidFrom = validFrom;
  visitor.qrExpiresAt = validUntil;
  visitor.qrCheckedInAt = null;
  visitor.qrUsedAt = null;
  await visitor.save();

  return res.status(201).json({
    pass: {
      token,
      validFrom,
      validUntil,
      approvalStatus: 'approved',
      visitor: passVisitorDetails(visitor, { includeContact: true }),
    },
  });
});

router.get('/pre-registrations/:id/pass-status', allowRoles('admin', 'resident'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid visitor request.' });
  }
  const visitor = await Visitor.findOne({
    _id: req.params.id,
    isPreRegistration: true,
    qrExpiresAt: { $ne: null },
    ...visibleTo(req.user),
  }).select('status');
  if (!visitor) return res.status(404).json({ message: 'Visitor pass not found.' });
  return res.json({ status: visitor.status });
});

router.post('/qr/validate', allowRoles('admin', 'security'), async (req, res) => {
  const token = req.body?.token;
  if (!isPassToken(token)) {
    return res.status(400).json({ message: 'The scanned QR code is not a valid Visora pass.' });
  }
  const visitor = await Visitor.findOne({
    qrTokenHash: hashPassToken(token),
    isPreRegistration: true,
  })
    .select('+qrTokenHash')
    .populate('resident', 'name unit');
  if (!visitor) return res.status(404).json({ message: 'Visitor pass not found.' });

  const unavailable = passUnavailable(visitor, new Date());
  if (unavailable) {
    return res.status(unavailable.status).json({ message: unavailable.message });
  }
  return res.json({
    visitor: passVisitorDetails(visitor),
    approvalStatus: 'approved',
    nextAction: qrActionFor(visitor),
  });
});

router.post('/qr/action', allowRoles('admin', 'security'), async (req, res) => {
  const token = req.body?.token;
  const action = req.body?.action;
  if (!isPassToken(token)) {
    return res.status(400).json({ message: 'The scanned QR code is not a valid Visora pass.' });
  }
  if (!['check-in', 'check-out'].includes(action)) {
    return res.status(400).json({ message: 'Choose check-in or check-out for this pass.' });
  }
  const now = new Date();
  const tokenHash = hashPassToken(token);
  const visitor = await Visitor.findOne({
    qrTokenHash: tokenHash,
    isPreRegistration: true,
  })
    .select('+qrTokenHash')
    .populate('resident', 'name unit');
  if (!visitor) return res.status(404).json({ message: 'Visitor pass not found.' });

  const unavailable = passUnavailable(visitor, now);
  if (unavailable) {
    return res.status(unavailable.status).json({ message: unavailable.message });
  }
  const status = action === 'check-in' ? 'checked-in' : 'checked-out';
  if (!canTransition(visitor, action, status)) {
    return res.status(409).json({ message: 'The visitor status changed. Scan the pass again.' });
  }
  const update = action === 'check-in'
    ? { status, checkedInAt: now, qrCheckedInAt: now }
    : { status, checkedOutAt: now, qrUsedAt: now };
  const updatedVisitor = await Visitor.findOneAndUpdate(
    {
      _id: visitor._id,
      qrTokenHash: tokenHash,
      status: visitor.status,
      qrValidFrom: { $lte: now },
      qrExpiresAt: { $gt: now },
      qrUsedAt: null,
    },
    { $set: update },
    { new: true, runValidators: true },
  )
    .select('+qrTokenHash')
    .populate('resident', 'name unit');
  if (!updatedVisitor) {
    return res.status(409).json({ message: 'The visitor status changed. Scan the pass again.' });
  }
  await syncParkingForVisitor(updatedVisitor._id);
  await notifyVisitorActivity(updatedVisitor, action);
  return res.json({
    visitor: passVisitorDetails(updatedVisitor),
    approvalStatus: 'approved',
    nextAction: qrActionFor(updatedVisitor),
  });
});

router.patch('/pre-registrations/:id/decision', allowRoles('admin'), async (req, res) => {
  const status = req.body?.status;
  if (!['approved', 'rejected'].includes(status)) {
    return res.status(400).json({ message: 'Choose approve or reject for this request.' });
  }
  const visitor = await Visitor.findOne({
    _id: req.params.id,
    isPreRegistration: true,
  });
  if (!visitor) return res.status(404).json({ message: 'Visitor request not found.' });
  if (visitor.status !== 'pending') {
    return res.status(409).json({ message: 'This request has already been reviewed.' });
  }
  visitor.status = status;
  await visitor.save();
  await visitor.populate('resident', 'name unit');
  if (status === 'approved') {
    await notifyVisitorApproved(visitor);
  } else {
    await notifyVisitorRejected(visitor);
  }
  return res.json({ visitor });
});

router.get('/', async (req, res) => {
  const query = { ...visibleTo(req.user) };
  const { status, from, to, search } = req.query;
  if (status && status !== 'all') {
    if (
      typeof status !== 'string' ||
      !['pending', 'approved', 'rejected', 'checked-in', 'checked-out'].includes(status)
    ) {
      return res.status(400).json({ message: 'Choose a valid visitor status.' });
    }
    query.status = status;
  }
  if (from || to) {
    query.scheduledAt = {};
    if (from) {
      const start = parseScheduleBoundary(from);
      if (!start) return res.status(400).json({ message: 'Choose a valid start date.' });
      query.scheduledAt.$gte = start;
    }
    if (to) {
      const end = parseScheduleBoundary(to, true);
      if (!end) return res.status(400).json({ message: 'Choose a valid end date.' });
      query.scheduledAt.$lte = end;
    }
    if (
      query.scheduledAt.$gte &&
      query.scheduledAt.$lte &&
      query.scheduledAt.$gte > query.scheduledAt.$lte
    ) {
      return res.status(400).json({ message: 'The start date must not be after the end date.' });
    }
  }
  if (search !== undefined && (typeof search !== 'string' || search.length > 100)) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (typeof search === 'string' && search.trim()) {
    const safeSearch = search.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    query.$or = [
      { name: new RegExp(safeSearch, 'i') },
      { phone: new RegExp(safeSearch, 'i') },
      { purpose: new RegExp(safeSearch, 'i') },
      { unit: new RegExp(safeSearch, 'i') },
      { vehicle: new RegExp(safeSearch, 'i') },
    ];
  }
  const visitors = await Visitor.find(query).populate('resident', 'name unit').sort({ scheduledAt: -1 });
  return res.json({ visitors });
});

router.get('/:id', async (req, res) => {
  const visitor = await Visitor.findOne({ _id: req.params.id, ...visibleTo(req.user) }).populate('resident', 'name unit');
  if (!visitor) return res.status(404).json({ message: 'Visitor record not found.' });
  return res.json({ visitor });
});

router.post('/', async (req, res) => {
  const { name, phone, purpose, resident: residentId, unit, vehicle, scheduledAt, photo } = req.body;
  if (!name?.trim() || !phone?.trim() || !purpose?.trim() || !unit?.trim()) {
    return res.status(400).json({ message: 'Name, phone, purpose and unit are required.' });
  }
  if (!/^[+\d\s().-]{7,20}$/.test(phone.trim())) return res.status(400).json({ message: 'Enter a valid phone number.' });
  if (photo && (!photo.startsWith('data:image/') || photo.length > 4500000)) return res.status(400).json({ message: 'Photo must be an image smaller than 3 MB.' });
  const resident = req.user.role === 'resident'
    ? req.user
    : residentId && mongoose.isValidObjectId(residentId) ? await User.findOne({ _id: residentId, role: 'resident' }) : null;
  if (!resident) return res.status(400).json({ message: 'Select a valid resident for this visit.' });
  if (resident.unit?.trim() && unit.trim() !== resident.unit.trim()) return res.status(400).json({ message: 'The unit must match the selected resident’s profile.' });
  const visitor = await Visitor.create({
    name, phone, purpose, resident: resident._id, unit: unit.trim(), vehicle, photo,
    scheduledAt: scheduledAt ? new Date(scheduledAt) : new Date(),
    status: req.user.role === 'resident' ? 'approved' : 'pending',
    createdBy: req.user._id,
  });
  await visitor.populate('resident', 'name unit');
  if (visitor.status === 'pending') {
    await notifyVisitorRequestCreated(visitor);
  } else if (req.user.role === 'resident') {
    await Promise.all([
      notifyVisitorApproved(visitor),
      notifyVisitorRegistered(visitor),
    ]);
  }
  return res.status(201).json({ visitor });
});

router.patch('/:id', async (req, res) => {
  const visitor = await Visitor.findOne({ _id: req.params.id, ...visibleTo(req.user) });
  if (!visitor) return res.status(404).json({ message: 'Visitor record not found.' });
  if (!['admin', 'security'].includes(req.user.role) && visitor.createdBy.toString() !== req.user.id) {
    return res.status(403).json({ message: 'You can only edit records you created.' });
  }
  if (req.body.vehicle !== undefined && visitor.parkingSlot) {
    return res.status(409).json({ message: 'Vehicle details cannot be changed while a parking slot is assigned.' });
  }
  let assignedResident = null;
  if (req.body.resident !== undefined) {
    if (!['admin', 'security'].includes(req.user.role)) return res.status(403).json({ message: 'Only staff can reassign a visitor to another resident.' });
    if (!mongoose.isValidObjectId(req.body.resident)) return res.status(400).json({ message: 'Select a valid resident for this visit.' });
    assignedResident = await User.findOne({ _id: req.body.resident, role: 'resident' });
    if (!assignedResident) return res.status(400).json({ message: 'Select a valid resident for this visit.' });
    visitor.resident = assignedResident._id;
  }
  const fields = ['name', 'phone', 'purpose', 'vehicle', 'scheduledAt', 'photo'];
  fields.forEach((field) => { if (req.body[field] !== undefined) visitor[field] = req.body[field]; });
  if (req.body.unit !== undefined || assignedResident) {
    const resident = assignedResident || await User.findById(visitor.resident).select('unit');
    const unit = String(req.body.unit ?? assignedResident?.unit ?? visitor.unit).trim();
    if (!unit) return res.status(400).json({ message: 'Home or unit number is required.' });
    if (resident?.unit?.trim() && unit !== resident.unit.trim()) return res.status(400).json({ message: 'The unit must match the selected resident’s profile.' });
    visitor.unit = unit;
  }
  if (req.body.phone !== undefined && !/^[+\d\s().-]{7,20}$/.test(String(req.body.phone).trim())) {
    return res.status(400).json({ message: 'Enter a valid phone number.' });
  }
  if (req.body.photo && (!req.body.photo.startsWith('data:image/') || req.body.photo.length > 4500000)) {
    return res.status(400).json({ message: 'Photo must be an image smaller than 3 MB.' });
  }
  await visitor.save();
  await visitor.populate('resident', 'name unit');
  if (req.body.action === 'approve') {
    await notifyVisitorApproved(visitor);
  } else if (req.body.action === 'reject') {
    await notifyVisitorRejected(visitor);
  } else {
    await notifyVisitorActivity(visitor, req.body.action);
  }
  return res.json({ visitor });
});

router.patch('/:id/status', async (req, res) => {
  const { status } = req.body;
  const permitted = {
    approve: ['admin', 'resident'],
    reject: ['admin', 'resident'],
    'check-in': ['admin', 'security'],
    'check-out': ['admin', 'security'],
  };
  const roles = permitted[req.body.action];
  if (!roles) return res.status(400).json({ message: 'Choose a valid visitor action.' });
  if (!roles.includes(req.user.role)) return res.status(403).json({ message: 'You do not have permission to do that.' });
  if (!['approved', 'rejected', 'checked-in', 'checked-out'].includes(status)) return res.status(400).json({ message: 'Invalid visitor status.' });
  const visitor = await Visitor.findOne({ _id: req.params.id, ...visibleTo(req.user) });
  if (!visitor) return res.status(404).json({ message: 'Visitor record not found.' });
  if (
    visitor.isPreRegistration &&
    ['approve', 'reject'].includes(req.body.action) &&
    req.user.role !== 'admin'
  ) {
    return res.status(403).json({ message: 'Only an administrator can review a pre-registration request.' });
  }
  if (!canTransition(visitor, req.body.action, status)) return res.status(409).json({ message: 'This action is not available for the visitor’s current status.' });
  visitor.status = status;
  if (status === 'checked-in') {
    visitor.checkedInAt = new Date();
    if (visitor.isPreRegistration) visitor.qrCheckedInAt = visitor.checkedInAt;
  }
  if (status === 'checked-out') {
    visitor.checkedOutAt = new Date();
    if (visitor.isPreRegistration) visitor.qrUsedAt = visitor.checkedOutAt;
  }
  await visitor.save();
  await syncParkingForVisitor(visitor._id);
  const updatedVisitor = await Visitor.findById(visitor._id).populate('resident', 'name unit');
  return res.json({ visitor: updatedVisitor });
});

router.delete('/:id', allowRoles('admin', 'security'), async (req, res) => {
  const existing = await Visitor.findById(req.params.id);
  if (!existing) return res.status(404).json({ message: 'Visitor record not found.' });
  await syncParkingForVisitor(existing._id, { forceRelease: true });
  const visitor = await Visitor.findByIdAndDelete(req.params.id);
  return res.json({ message: 'Visitor record deleted.' });
});

export default router;
