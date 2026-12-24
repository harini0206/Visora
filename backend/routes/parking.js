import { Router } from 'express';
import mongoose from 'mongoose';
import ParkingSlot from '../models/ParkingSlot.js';
import Visitor from '../models/Visitor.js';
import { allowRoles } from '../middleware/auth.js';
import { syncParkingForVisitor } from '../services/parking.js';

const router = Router();
const vehicleTypes = ['car', 'motorcycle', 'van', 'truck', 'other'];
const historyStatuses = ['reserved', 'occupied', 'released'];

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const validSlotNumber = (value) =>
  typeof value === 'string' && /^[A-Za-z0-9][A-Za-z0-9 -]{0,19}$/.test(value.trim());

const serializeSlot = (slot, includeAssignment) => ({
  id: slot._id.toString(),
  slotNumber: slot.slotNumber,
  active: slot.active,
  status: !slot.active ? 'inactive' : slot.currentAssignment?.status || 'available',
  ...(includeAssignment && slot.currentAssignment
    ? {
        assignment: {
          visitorId: slot.currentAssignment.visitor.toString(),
          visitorName: slot.currentAssignment.visitorName,
          residentName: slot.currentAssignment.residentName,
          unit: slot.currentAssignment.unit,
          vehicleRegistration: slot.currentAssignment.vehicleRegistration,
          vehicleType: slot.currentAssignment.vehicleType,
          vehicleModel: slot.currentAssignment.vehicleModel,
          assignedAt: slot.currentAssignment.assignedAt,
          checkedInAt: slot.currentAssignment.checkedInAt,
        },
      }
    : {}),
});

router.get('/', async (req, res) => {
  const status = req.query.status ?? 'all';
  const search = req.query.search ?? '';
  if (!['all', 'available', 'reserved', 'occupied', 'inactive'].includes(status)) {
    return res.status(400).json({ message: 'Choose a valid parking status.' });
  }
  if (req.user.role === 'resident' && status === 'inactive') {
    return res.status(403).json({ message: 'Residents can only view active parking slots.' });
  }
  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }

  const query = {};
  if (req.user.role === 'resident') query.active = true;
  if (status === 'inactive') query.active = false;
  if (status === 'available') Object.assign(query, { active: true, currentAssignment: null });
  if (status === 'reserved' || status === 'occupied') {
    query.active = true;
    query['currentAssignment.status'] = status;
  }
  if (search.trim()) {
    const regex = new RegExp(escapeRegex(search.trim()), 'i');
    query.$or = [
      { slotNumber: regex },
      ...(req.user.role === 'resident'
        ? []
        : [
            { 'currentAssignment.visitorName': regex },
            { 'currentAssignment.residentName': regex },
            { 'currentAssignment.unit': regex },
            { 'currentAssignment.vehicleRegistration': regex },
            { 'currentAssignment.vehicleModel': regex },
          ]),
    ];
  }

  const slots = await ParkingSlot.find(query).sort({ slotNumber: 1 });
  const includeAssignment = req.user.role !== 'resident';
  return res.json({
    slots: slots.map((slot) => serializeSlot(slot, includeAssignment)),
  });
});

router.get('/history', async (req, res) => {
  const { status, search, from, to } = req.query;
  if (status && status !== 'all' && !historyStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid assignment status.' });
  }
  if (search !== undefined && (typeof search !== 'string' || search.length > 100)) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  const assignedAt = {};
  if (from !== undefined) {
    const start = typeof from === 'string' ? new Date(from) : null;
    if (!start || Number.isNaN(start.getTime())) {
      return res.status(400).json({ message: 'Choose a valid start date.' });
    }
    assignedAt.$gte = start;
  }
  if (to !== undefined) {
    const end = typeof to === 'string' ? new Date(to) : null;
    if (!end || Number.isNaN(end.getTime())) {
      return res.status(400).json({ message: 'Choose a valid end date.' });
    }
    assignedAt.$lte = end;
  }
  if (assignedAt.$gte && assignedAt.$lte && assignedAt.$gte > assignedAt.$lte) {
    return res.status(400).json({ message: 'The start date must not be after the end date.' });
  }

  const assignmentMatch = {};
  if (req.user.role === 'resident') assignmentMatch.resident = req.user._id;
  if (status && status !== 'all') assignmentMatch.status = status;
  if (Object.keys(assignedAt).length) assignmentMatch.assignedAt = assignedAt;
  if (typeof search === 'string' && search.trim()) {
    const regex = new RegExp(escapeRegex(search.trim()), 'i');
    assignmentMatch.$or = [
      { slotNumber: regex },
      { visitorName: regex },
      { residentName: regex },
      { unit: regex },
      { vehicleRegistration: regex },
      { vehicleModel: regex },
    ];
  }
  const slots = await ParkingSlot.find({
    assignmentHistory: { $elemMatch: assignmentMatch },
  }).select('slotNumber assignmentHistory');
  const records = slots.flatMap((slot) =>
    slot.assignmentHistory
      .filter((assignment) =>
        (req.user.role !== 'resident' ||
          assignment.resident.toString() === req.user._id.toString()) &&
        (!status || status === 'all' || assignment.status === status) &&
        (!Object.keys(assignedAt).length ||
          ((!assignedAt.$gte || assignment.assignedAt >= assignedAt.$gte) &&
            (!assignedAt.$lte || assignment.assignedAt <= assignedAt.$lte))) &&
        (typeof search !== 'string' ||
          !search.trim() ||
          [
            assignment.slotNumber,
            assignment.visitorName,
            assignment.residentName,
            assignment.unit,
            assignment.vehicleRegistration,
            assignment.vehicleModel,
          ].some((value) => value?.toLowerCase().includes(search.trim().toLowerCase()))),
      )
      .map((assignment) => ({
        id: assignment._id.toString(),
        visitorId: assignment.visitor.toString(),
        slotNumber: assignment.slotNumber,
        visitorName: assignment.visitorName,
        residentName: assignment.residentName,
        unit: assignment.unit,
        vehicleRegistration: assignment.vehicleRegistration,
        vehicleType: assignment.vehicleType,
        vehicleModel: assignment.vehicleModel,
        assignedAt: assignment.assignedAt,
        checkedInAt: assignment.checkedInAt,
        releasedAt: assignment.releasedAt,
        status: assignment.status,
      })),
  );
  records.sort((left, right) => new Date(right.assignedAt) - new Date(left.assignedAt));
  return res.json({ records });
});

router.get('/assignable-visitors', allowRoles('admin', 'security'), async (_req, res) => {
  const visitors = await Visitor.find({ status: 'approved', parkingSlot: null })
    .populate('resident', 'name unit')
    .sort({ scheduledAt: 1 });
  return res.json({
    visitors: visitors.map((visitor) => ({
      id: visitor._id.toString(),
      name: visitor.name,
      residentName: visitor.resident?.name || 'Resident',
      unit: visitor.unit,
      scheduledAt: visitor.scheduledAt,
      vehicleRegistration: visitor.vehicle || '',
      vehicleType: visitor.vehicleType || '',
      vehicleModel: visitor.vehicleModel || '',
    })),
  });
});

router.post('/slots', allowRoles('admin'), async (req, res) => {
  const slotNumber = req.body?.slotNumber;
  if (!validSlotNumber(slotNumber)) {
    return res.status(400).json({ message: 'Enter a slot number of up to 20 letters, numbers, spaces or hyphens.' });
  }
  try {
    const slot = await ParkingSlot.create({ slotNumber: slotNumber.trim().toUpperCase() });
    return res.status(201).json({ slot: serializeSlot(slot, true) });
  } catch (error) {
    if (error.code === 11000) {
      return res.status(409).json({ message: 'That parking slot number already exists.' });
    }
    throw error;
  }
});

router.patch('/slots/:id', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid parking slot.' });
  }
  const updates = {};
  if (req.body?.slotNumber !== undefined) {
    if (!validSlotNumber(req.body.slotNumber)) {
      return res.status(400).json({ message: 'Enter a valid parking slot number.' });
    }
    updates.slotNumber = req.body.slotNumber.trim().toUpperCase();
  }
  if (req.body?.active !== undefined) {
    if (typeof req.body.active !== 'boolean') {
      return res.status(400).json({ message: 'Slot active status must be true or false.' });
    }
    updates.active = req.body.active;
  }
  if (Object.keys(updates).length === 0) {
    return res.status(400).json({ message: 'Provide a slot number or active status to update.' });
  }

  try {
    const slot = await ParkingSlot.findOneAndUpdate(
      { _id: req.params.id, currentAssignment: null },
      { $set: updates },
      { new: true, runValidators: true },
    );
    if (!slot) {
      const exists = await ParkingSlot.exists({ _id: req.params.id });
      return exists
        ? res.status(409).json({ message: 'A reserved or occupied slot cannot be changed.' })
        : res.status(404).json({ message: 'Parking slot not found.' });
    }
    return res.json({ slot: serializeSlot(slot, true) });
  } catch (error) {
    if (error.code === 11000) {
      return res.status(409).json({ message: 'That parking slot number already exists.' });
    }
    throw error;
  }
});

router.post('/slots/:id/assign', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id) ||
      !mongoose.isValidObjectId(req.body?.visitorId)) {
    return res.status(400).json({ message: 'Choose a valid parking slot and visitor.' });
  }
  const registration = req.body?.vehicleRegistration;
  const vehicleType = req.body?.vehicleType;
  const vehicleModel = req.body?.vehicleModel ?? '';
  if (
    typeof registration !== 'string' ||
    !/^[A-Za-z0-9][A-Za-z0-9 -]{1,19}$/.test(registration.trim()) ||
    typeof vehicleType !== 'string' ||
    !vehicleTypes.includes(vehicleType) ||
    typeof vehicleModel !== 'string' ||
    vehicleModel.trim().length > 60
  ) {
    return res.status(400).json({ message: 'Enter a valid vehicle registration, type and model.' });
  }

  const visitor = await Visitor.findById(req.body.visitorId)
    .populate('resident', 'name unit');
  if (!visitor) return res.status(404).json({ message: 'Visitor record not found.' });
  if (visitor.status !== 'approved') {
    return res.status(409).json({ message: 'Only approved visitors can be assigned a parking slot.' });
  }
  const targetSlot = await ParkingSlot.findOne({
    _id: req.params.id,
    active: true,
    currentAssignment: null,
  }).select('slotNumber');
  if (!targetSlot) {
    return res.status(409).json({ message: 'This parking slot is no longer available.' });
  }
  const updatedVisitor = await Visitor.findOneAndUpdate(
    { _id: visitor._id, status: 'approved', parkingSlot: null },
    {
      $set: {
        parkingSlot: req.params.id,
        vehicle: registration.trim().toUpperCase(),
        vehicleType,
        vehicleModel: vehicleModel.trim(),
      },
    },
    { new: true, runValidators: true },
  ).populate('resident', 'name unit');
  if (!updatedVisitor) {
    return res.status(409).json({ message: 'This visitor already has a parking assignment or is no longer approved.' });
  }

  const now = new Date();
  const assignmentId = new mongoose.Types.ObjectId();
  const assignment = {
    _id: assignmentId,
    visitor: updatedVisitor._id,
    resident: updatedVisitor.resident._id,
    visitorName: updatedVisitor.name,
    residentName: updatedVisitor.resident.name,
    unit: updatedVisitor.unit,
    slotNumber: targetSlot.slotNumber,
    vehicleRegistration: updatedVisitor.vehicle,
    vehicleType: updatedVisitor.vehicleType,
    vehicleModel: updatedVisitor.vehicleModel,
    assignedBy: req.user._id,
    assignedAt: now,
    status: 'reserved',
  };
  let slot;
  try {
    slot = await ParkingSlot.findOneAndUpdate(
      {
        _id: req.params.id,
        active: true,
        slotNumber: targetSlot.slotNumber,
        currentAssignment: null,
      },
      {
        $set: { currentAssignment: assignment },
        $push: { assignmentHistory: assignment },
      },
      { new: true, runValidators: true },
    );
  } catch (error) {
    await Visitor.updateOne(
      { _id: updatedVisitor._id, parkingSlot: req.params.id },
      { $set: { parkingSlot: null } },
    );
    if (error.code === 11000) {
      return res.status(409).json({ message: 'This visitor or parking slot already has an active assignment.' });
    }
    throw error;
  }
  if (!slot) {
    await Visitor.updateOne(
      { _id: updatedVisitor._id, parkingSlot: req.params.id },
      { $set: { parkingSlot: null } },
    );
    return res.status(409).json({ message: 'This parking slot is no longer available.' });
  }
  await syncParkingForVisitor(updatedVisitor._id);
  const currentSlot = await ParkingSlot.findById(slot._id);
  if (!currentSlot?.currentAssignment) {
    return res.status(409).json({
      message: 'The visitor record changed before the parking assignment completed.',
    });
  }
  return res.status(201).json({
    slot: serializeSlot(currentSlot, true),
  });
});

export default router;
