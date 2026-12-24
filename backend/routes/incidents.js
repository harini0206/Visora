import { Router } from 'express';
import { randomBytes } from 'node:crypto';
import mongoose from 'mongoose';
import Incident, {
  incidentCategories,
  incidentStatuses,
} from '../models/Incident.js';
import { allowRoles } from '../middleware/auth.js';
import {
  buildIncidentReportedNotification,
  buildIncidentUpdatedNotification,
} from '../services/visitor_notifications.js';

const router = Router();
const transitions = {
  reported: ['under_review', 'in_progress'],
  under_review: ['in_progress', 'resolved'],
  in_progress: ['resolved'],
  resolved: ['closed'],
  closed: [],
};
const attachmentPattern =
  /^data:image\/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})$/;

const parseDateBoundary = (value, endOfDay = false) => {
  if (typeof value !== 'string') return null;
  const dateOnly = /^\d{4}-\d{2}-\d{2}$/.test(value);
  const parsed = dateOnly
    ? new Date(`${value}T${endOfDay ? '23:59:59.999' : '00:00:00.000'}`)
    : new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
};

const makeReference = (date) =>
  `INC-${date.toISOString().slice(0, 10).replaceAll('-', '')}-${randomBytes(4)
    .toString('hex')
    .toUpperCase()}`;

function parsePositiveInteger(value, fallback, maximum) {
  if (value === undefined) return fallback;
  if (typeof value !== 'string' || !/^[1-9]\d*$/.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed <= maximum ? parsed : null;
}

const serializeIncident = (incident, includeAttachment = false) => ({
  id: incident._id.toString(),
  reference: incident.reference,
  title: incident.title,
  description: incident.description,
  category: incident.category,
  location: incident.location,
  reportedAt: incident.reportedAt,
  status: incident.status,
  reportedBy: {
    id: incident.reportedBy?._id?.toString() ?? incident.reportedBy?.toString(),
    name: incident.reportedBy?.name || 'User',
    role: incident.reportedBy?.role || '',
  },
  history: incident.history.map((entry) => ({
    id: entry._id.toString(),
    status: entry.status,
    note: entry.note,
    changedByName: entry.changedByName,
    changedByRole: entry.changedByRole,
    createdAt: entry.createdAt,
  })),
  ...(includeAttachment && incident.attachment
    ? { attachment: incident.attachment }
    : {}),
});

function buildListQuery(req, res) {
  const { category, status, search, from, to } = req.query;
  const page = parsePositiveInteger(req.query.page, 1, 1000000);
  const limit = parsePositiveInteger(req.query.limit, 20, 100);
  if (page === null || limit === null) {
    res.status(400).json({
      message: 'Page must be a positive integer and limit must be between 1 and 100.',
    });
    return null;
  }
  if (category && category !== 'all' && !incidentCategories.includes(category)) {
    res.status(400).json({ message: 'Choose a valid incident category.' });
    return null;
  }
  if (status && status !== 'all' && !incidentStatuses.includes(status)) {
    res.status(400).json({ message: 'Choose a valid incident status.' });
    return null;
  }
  if (search !== undefined && (typeof search !== 'string' || search.length > 100)) {
    res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
    return null;
  }

  const query = req.user.role === 'resident'
    ? { reportedBy: req.user._id }
    : {};
  if (category && category !== 'all') query.category = category;
  if (status && status !== 'all') query.status = status;
  if (from !== undefined || to !== undefined) {
    query.reportedAt = {};
    if (from !== undefined) {
      const start = parseDateBoundary(from);
      if (!start) {
        res.status(400).json({ message: 'Choose a valid start date.' });
        return null;
      }
      query.reportedAt.$gte = start;
    }
    if (to !== undefined) {
      const end = parseDateBoundary(to, true);
      if (!end) {
        res.status(400).json({ message: 'Choose a valid end date.' });
        return null;
      }
      query.reportedAt.$lte = end;
    }
    if (
      query.reportedAt.$gte &&
      query.reportedAt.$lte &&
      query.reportedAt.$gte > query.reportedAt.$lte
    ) {
      res.status(400).json({ message: 'The start date must not be after the end date.' });
      return null;
    }
  }
  if (typeof search === 'string' && search.trim()) {
    const escaped = search.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const expression = new RegExp(escaped, 'i');
    query.$or = [{ reference: expression }, { title: expression }];
  }
  return { query, page, limit };
}

router.get('/', async (req, res) => {
  const filters = buildListQuery(req, res);
  if (!filters) return undefined;
  const { query, page, limit } = filters;
  const [incidents, total] = await Promise.all([
    Incident.find(query)
      .select('-attachment')
      .populate('reportedBy', 'name role')
      .sort({ reportedAt: -1, _id: -1 })
      .skip((page - 1) * limit)
      .limit(limit),
    Incident.countDocuments(query),
  ]);
  return res.json({
    incidents: incidents.map((incident) => serializeIncident(incident)),
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.ceil(total / limit),
    },
  });
});

router.get('/:id', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid incident.' });
  }
  const incident = await Incident.findById(req.params.id)
    .select('+attachment')
    .populate('reportedBy', 'name role');
  if (!incident) return res.status(404).json({ message: 'Incident not found.' });
  const reporterId =
    incident.reportedBy?._id?.toString() ?? incident.reportedBy?.toString();
  if (
    !['admin', 'security'].includes(req.user.role) &&
    reporterId !== req.user._id.toString()
  ) {
    return res.status(403).json({ message: 'You can only view incidents you reported.' });
  }
  return res.json({ incident: serializeIncident(incident, true) });
});

router.post('/', async (req, res) => {
  const body = req.body && typeof req.body === 'object' && !Array.isArray(req.body)
    ? req.body
    : {};
  const { title, description, category, location, attachment } = body;
  if (
    typeof title !== 'string' ||
    title.trim().length < 5 ||
    title.trim().length > 120 ||
    typeof description !== 'string' ||
    description.trim().length < 10 ||
    description.trim().length > 3000 ||
    typeof category !== 'string' ||
    !incidentCategories.includes(category) ||
    typeof location !== 'string' ||
    location.trim().length < 2 ||
    location.trim().length > 160
  ) {
    return res.status(400).json({
      message: 'Enter a valid title, description, category and location.',
    });
  }
  if (
    attachment !== undefined &&
    attachment !== null &&
    (typeof attachment !== 'string' ||
      attachment.length > 3000000 ||
      !attachmentPattern.test(attachment))
  ) {
    return res.status(400).json({
      message: 'Attach a JPEG, PNG or WebP image no larger than 2.2 MB.',
    });
  }
  if (typeof attachment === 'string') {
    const match = attachment.match(attachmentPattern);
    const mimeSubtype = match?.[1];
    const encoded = match?.[2];
    const image = encoded ? Buffer.from(encoded, 'base64') : null;
    const signatureMatches = image && (
      (mimeSubtype === 'jpeg' &&
        image.length >= 3 &&
        image[0] === 0xff &&
        image[1] === 0xd8 &&
        image[2] === 0xff) ||
      (mimeSubtype === 'png' &&
        image.length >= 8 &&
        image.subarray(0, 8).equals(
          Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        )) ||
      (mimeSubtype === 'webp' &&
        image.length >= 12 &&
        image.toString('ascii', 0, 4) === 'RIFF' &&
        image.toString('ascii', 8, 12) === 'WEBP')
    );
    if (
      !image ||
      image.length === 0 ||
      image.length > 2200000 ||
      image.toString('base64') !== encoded ||
      !signatureMatches
    ) {
      return res.status(400).json({
        message: 'Attach a JPEG, PNG or WebP image no larger than 2.2 MB.',
      });
    }
  }

  const now = new Date();
  const reporter = req.user;
  const incidentValues = {
    reportedBy: reporter._id,
    title: title.trim(),
    description: description.trim(),
    category,
    location: location.trim(),
    reportedAt: now,
    status: 'reported',
    history: [
      {
        status: 'reported',
        note: 'Incident reported.',
        changedBy: reporter._id,
        changedByName: reporter.name,
        changedByRole: reporter.role,
        createdAt: now,
      },
    ],
    ...(attachment ? { attachment } : {}),
  };
  let incident;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const candidate = new Incident({
      ...incidentValues,
      reference: makeReference(now),
    });
    candidate.notificationOutbox.push(
      buildIncidentReportedNotification(candidate),
    );
    try {
      await candidate.save();
      incident = candidate;
      break;
    } catch (error) {
      if (error.code !== 11000 || attempt === 2) throw error;
    }
  }
  await incident.populate('reportedBy', 'name role');
  return res.status(201).json({ incident: serializeIncident(incident) });
});

router.patch('/:id', allowRoles('admin', 'security'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid incident.' });
  }
  const body = req.body && typeof req.body === 'object' && !Array.isArray(req.body)
    ? req.body
    : {};
  const { status, note = '' } = body;
  if (typeof status !== 'string' || !incidentStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid incident status.' });
  }
  if (typeof note !== 'string' || note.trim().length > 1000) {
    return res.status(400).json({ message: 'Update notes must be 1,000 characters or fewer.' });
  }

  const existing = await Incident.findById(req.params.id);
  if (!existing) return res.status(404).json({ message: 'Incident not found.' });
  if (!transitions[existing.status].includes(status)) {
    return res.status(409).json({
      message: `An incident in ${existing.status.replaceAll('_', ' ')} cannot move to ${status.replaceAll('_', ' ')}.`,
    });
  }
  const update = {
    _id: new mongoose.Types.ObjectId(),
    status,
    note: note.trim(),
    changedBy: req.user._id,
    changedByName: req.user.name,
    changedByRole: req.user.role,
    createdAt: new Date(),
  };
  const notification = buildIncidentUpdatedNotification(
    { ...existing.toObject(), status },
    update,
  );
  const incident = await Incident.findOneAndUpdate(
    { _id: existing._id, status: existing.status },
    {
      $set: { status },
      $push: {
        history: update,
        notificationOutbox: notification,
      },
    },
    { new: true, runValidators: true },
  ).populate('reportedBy', 'name role');
  if (!incident) {
    return res.status(409).json({ message: 'The incident was updated by another staff member. Refresh and try again.' });
  }
  return res.json({ incident: serializeIncident(incident) });
});

export default router;
