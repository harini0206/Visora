import { Router } from 'express';
import { randomBytes } from 'node:crypto';
import mongoose from 'mongoose';
import Complaint, {
  complaintCategories,
  complaintPriorities,
  complaintStatuses,
} from '../models/Complaint.js';
import Notification from '../models/Notification.js';
import User from '../models/User.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
const imagePattern = /^data:image\/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})$/;

const escapeRegex = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const ensureObjectBody = (body) =>
  body && typeof body === 'object' && !Array.isArray(body) ? body : {};

const makeReference = (date) =>
  `CMP-${date.toISOString().slice(0, 10).replaceAll('-', '')}-${randomBytes(4)
    .toString('hex')
    .toUpperCase()}`;

const isAdmin = (user) => user.role === 'admin';
const isSecurity = (user) => user.role === 'security';
const isStaff = (user) => isAdmin(user) || isSecurity(user);

const canAccessComplaint = (user, complaint) => {
  if (isAdmin(user)) return true;
  if (isSecurity(user)) {
    return (
      complaint.assignedTo?.toString() === user._id.toString() ||
      complaint.submittedBy.toString() === user._id.toString()
    );
  }
  return complaint.submittedBy.toString() === user._id.toString();
};

const isValidAttachment = (attachment) => {
  if (attachment === null || attachment === undefined) return true;
  if (
    typeof attachment !== 'string' ||
    attachment.length > 3000000 ||
    !imagePattern.test(attachment)
  ) {
    return false;
  }
  const match = attachment.match(imagePattern);
  const mimeSubtype = match?.[1];
  const encoded = match?.[2];
  const image = encoded ? Buffer.from(encoded, 'base64') : null;
  if (
    !image ||
    image.length === 0 ||
    image.length > 2200000 ||
    image.toString('base64') !== encoded
  ) {
    return false;
  }
  if (mimeSubtype === 'jpeg') {
    return (
      image.length >= 3 &&
      image[0] === 0xff &&
      image[1] === 0xd8 &&
      image[2] === 0xff
    );
  }
  if (mimeSubtype === 'png') {
    return (
      image.length >= 8 &&
      image
        .subarray(0, 8)
        .equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
    );
  }
  if (mimeSubtype === 'webp') {
    return (
      image.length >= 12 &&
      image.toString('ascii', 0, 4) === 'RIFF' &&
      image.toString('ascii', 8, 12) === 'WEBP'
    );
  }
  return false;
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

const buildHistory = (req, action, status, note = '') => ({
  action,
  status,
  note: note.slice(0, 600),
  actorId: req.user._id,
  actorName: req.user.name,
  actorRole: req.user.role,
  createdAt: new Date(),
});

const serializeComplaint = (complaint, user, includeAttachment = false) => {
  const visibleResponses = (complaint.responses || []).filter(
    (item) => !item.isInternal || isStaff(user),
  );
  return {
    id: complaint._id.toString(),
    reference: complaint.reference,
    title: complaint.title,
    description: complaint.description,
    category: complaint.category,
    priority: complaint.priority,
    status: complaint.status,
    location: complaint.location || '',
    hasAttachment: Boolean(complaint.hasAttachment || complaint.attachment),
    ...(includeAttachment && complaint.attachment
      ? { attachment: complaint.attachment }
      : {}),
    submittedById: complaint.submittedBy.toString(),
    submittedByName: complaint.submittedByName,
    submittedByRole: complaint.submittedByRole,
    submittedByUnit: complaint.submittedByUnit || '',
    assignedToId: complaint.assignedTo ? complaint.assignedTo.toString() : null,
    assignedToName: complaint.assignedToName || null,
    assignedToRole: complaint.assignedToRole || null,
    assignedAt: complaint.assignedAt || null,
    resolvedAt: complaint.resolvedAt || null,
    closedAt: complaint.closedAt || null,
    responseCount: visibleResponses.length,
    responses: visibleResponses.map((item) => ({
      id: item._id ? item._id.toString() : '',
      message: item.message,
      isInternal: Boolean(item.isInternal),
      authorId: item.authorId.toString(),
      authorName: item.authorName,
      authorRole: item.authorRole,
      createdAt: item.createdAt,
    })),
    feedback: complaint.feedback
      ? {
          rating: complaint.feedback.rating,
          comment: complaint.feedback.comment || '',
          submittedByName: complaint.feedback.submittedByName,
          submittedAt: complaint.feedback.submittedAt,
        }
      : null,
    history: (complaint.history || []).map((entry) => ({
      id: entry._id ? entry._id.toString() : '',
      action: entry.action,
      status: entry.status,
      note: entry.note || '',
      actorName: entry.actorName,
      actorRole: entry.actorRole,
      createdAt: entry.createdAt,
    })),
    createdAt: complaint.createdAt,
    updatedAt: complaint.updatedAt,
  };
};

// ---------------------------------------------------------------------------
// Summary, Assignable Staff & Filtered Listing
// ---------------------------------------------------------------------------

router.get('/summary', async (req, res) => {
  const scope = isAdmin(req.user)
    ? {}
    : isSecurity(req.user)
      ? { $or: [{ assignedTo: req.user._id }, { submittedBy: req.user._id }] }
      : { submittedBy: req.user._id };

  const rows = await Complaint.find(scope)
    .select('status priority feedback.rating')
    .lean();

  const summary = {
    total: rows.length,
    submitted: 0,
    assigned: 0,
    inProgress: 0,
    resolved: 0,
    closed: 0,
    reopened: 0,
    urgentOpen: 0,
    averageRating: 0,
    feedbackCount: 0,
  };
  let ratingTotal = 0;
  for (const row of rows) {
    if (row.status === 'submitted') summary.submitted += 1;
    if (row.status === 'assigned') summary.assigned += 1;
    if (row.status === 'in_progress') summary.inProgress += 1;
    if (row.status === 'resolved') summary.resolved += 1;
    if (row.status === 'closed') summary.closed += 1;
    if (row.status === 'reopened') summary.reopened += 1;
    if (
      row.priority === 'urgent' &&
      ['submitted', 'assigned', 'in_progress', 'reopened'].includes(row.status)
    ) {
      summary.urgentOpen += 1;
    }
    if (row.feedback?.rating) {
      ratingTotal += row.feedback.rating;
      summary.feedbackCount += 1;
    }
  }
  if (summary.feedbackCount > 0) {
    summary.averageRating = Number((ratingTotal / summary.feedbackCount).toFixed(1));
  }
  return res.json({ summary });
});

router.get('/staff', allowRoles('admin'), async (_req, res) => {
  const staff = await User.find({ role: { $in: ['admin', 'security'] } })
    .select('name email role phone')
    .sort({ role: -1, name: 1 });
  return res.json({
    staff: staff.map((user) => ({
      id: user._id.toString(),
      name: user.name,
      email: user.email,
      role: user.role,
      phone: user.phone || '',
    })),
  });
});

router.get('/', async (req, res) => {
  const {
    search = '',
    category = 'all',
    priority = 'all',
    status = 'all',
    scope = 'all',
  } = req.query;

  if (typeof search !== 'string' || search.length > 100) {
    return res.status(400).json({ message: 'Search text must be 100 characters or fewer.' });
  }
  if (category !== 'all' && !complaintCategories.includes(category)) {
    return res.status(400).json({ message: 'Choose a valid complaint category.' });
  }
  if (priority !== 'all' && !complaintPriorities.includes(priority)) {
    return res.status(400).json({ message: 'Choose a valid priority level.' });
  }
  if (status !== 'all' && !complaintStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid complaint status.' });
  }
  if (!['all', 'open', 'history', 'mine', 'assigned'].includes(scope)) {
    return res.status(400).json({ message: 'Choose a valid complaint view scope.' });
  }

  const andClauses = [];
  if (isAdmin(req.user)) {
    if (scope === 'mine') andClauses.push({ submittedBy: req.user._id });
    if (scope === 'assigned') andClauses.push({ assignedTo: req.user._id });
  } else if (isSecurity(req.user)) {
    if (scope === 'mine') {
      andClauses.push({ submittedBy: req.user._id });
    } else if (scope === 'assigned') {
      andClauses.push({ assignedTo: req.user._id });
    } else {
      andClauses.push({
        $or: [{ assignedTo: req.user._id }, { submittedBy: req.user._id }],
      });
    }
  } else {
    andClauses.push({ submittedBy: req.user._id });
  }

  if (category !== 'all') andClauses.push({ category });
  if (priority !== 'all') andClauses.push({ priority });
  if (status !== 'all') {
    andClauses.push({ status });
  } else if (scope === 'open') {
    andClauses.push({ status: { $in: ['submitted', 'assigned', 'in_progress', 'reopened'] } });
  } else if (scope === 'history') {
    andClauses.push({ status: { $in: ['resolved', 'closed'] } });
  }

  if (search.trim()) {
    const pattern = new RegExp(escapeRegex(search.trim()), 'i');
    andClauses.push({
      $or: [
        { reference: pattern },
        { title: pattern },
        { description: pattern },
        { location: pattern },
        { submittedByName: pattern },
        { submittedByUnit: pattern },
        { assignedToName: pattern },
      ],
    });
  }

  const query = andClauses.length > 0 ? { $and: andClauses } : {};
  const complaints = await Complaint.find(query)
    .sort({ createdAt: -1, _id: -1 })
    .limit(200);

  return res.json({
    complaints: complaints.map((item) => serializeComplaint(item, req.user)),
  });
});

// ---------------------------------------------------------------------------
// Submit & Read Complaint Details
// ---------------------------------------------------------------------------

router.post('/', async (req, res) => {
  const body = ensureObjectBody(req.body);
  const {
    title,
    description,
    category,
    priority = 'medium',
    location = '',
    attachment = null,
  } = body;

  if (
    typeof title !== 'string' || title.trim().length < 5 || title.trim().length > 120 ||
    typeof description !== 'string' || description.trim().length < 10 || description.trim().length > 3000 ||
    !complaintCategories.includes(category) ||
    !complaintPriorities.includes(priority) ||
    typeof location !== 'string' || location.trim().length > 160
  ) {
    return res.status(400).json({
      message: 'Enter a valid title, description, category, priority and location.',
    });
  }
  if (!isValidAttachment(attachment)) {
    return res.status(400).json({
      message: 'Attach a valid JPEG, PNG or WebP image no larger than 2.2 MB.',
    });
  }

  const now = new Date();
  let complaint;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const candidate = new Complaint({
      reference: makeReference(now),
      title: title.trim(),
      description: description.trim(),
      category,
      priority,
      status: 'submitted',
      location: location.trim(),
      attachment: attachment || null,
      hasAttachment: Boolean(attachment),
      submittedBy: req.user._id,
      submittedByName: req.user.name,
      submittedByRole: req.user.role,
      submittedByUnit: req.user.unit || '',
      history: [
        buildHistory(
          req,
          'submitted',
          'submitted',
          `Complaint submitted (${category.replaceAll('_', ' ')}, ${priority} priority).`,
        ),
      ],
    });
    try {
      await candidate.save();
      complaint = candidate;
      break;
    } catch (error) {
      if (error.code !== 11000 || attempt === 2) throw error;
    }
  }

  const admins = await User.find({ role: 'admin' }).select('_id').lean();
  const recipientIds = admins
    .map((u) => u._id.toString())
    .filter((id) => id !== req.user._id.toString());
  await notifyUsers(recipientIds, {
    eventKey: `complaint:${complaint._id}:submitted`,
    type: 'incident_reported',
    title: `New complaint: ${complaint.reference}`,
    message: `${req.user.name} submitted a ${priority} priority ${category.replaceAll('_', ' ')} complaint: ${complaint.title}.`,
  });

  return res
    .status(201)
    .json({ complaint: serializeComplaint(complaint, req.user, true) });
});

router.get('/:id', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid complaint.' });
  }
  const complaint = await Complaint.findById(req.params.id).select('+attachment');
  if (!complaint) {
    return res.status(404).json({ message: 'Complaint not found.' });
  }
  if (!canAccessComplaint(req.user, complaint)) {
    return res.status(403).json({ message: 'You do not have access to this complaint.' });
  }
  return res.json({ complaint: serializeComplaint(complaint, req.user, true) });
});

// ---------------------------------------------------------------------------
// Admin Assignment, Status Updates, Staff Responses & Resident Feedback
// ---------------------------------------------------------------------------

router.patch('/:id/assign', allowRoles('admin'), async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid complaint.' });
  }
  const body = ensureObjectBody(req.body);
  const { assigneeId, note = '' } = body;
  if (!mongoose.isValidObjectId(assigneeId)) {
    return res.status(400).json({ message: 'Choose a valid staff member to assign.' });
  }
  if (typeof note !== 'string' || note.trim().length > 500) {
    return res.status(400).json({ message: 'Note must be 500 characters or fewer.' });
  }

  const [complaint, assignee] = await Promise.all([
    Complaint.findById(req.params.id).select('+attachment'),
    User.findById(assigneeId).select('name role'),
  ]);
  if (!complaint) return res.status(404).json({ message: 'Complaint not found.' });
  if (!assignee || !['admin', 'security'].includes(assignee.role)) {
    return res.status(400).json({ message: 'Assign the complaint to an Admin or Security staff member.' });
  }

  const now = new Date();
  complaint.assignedTo = assignee._id;
  complaint.assignedToName = assignee.name;
  complaint.assignedToRole = assignee.role;
  complaint.assignedAt = now;
  if (complaint.status === 'submitted' || complaint.status === 'reopened') {
    complaint.status = 'assigned';
  }
  const summary = `Assigned to ${assignee.name} (${assignee.role}).${note.trim() ? ` ${note.trim()}` : ''}`;
  complaint.history.push(buildHistory(req, 'assigned', complaint.status, summary));
  await complaint.save();

  const recipients = [assignee._id.toString()];
  if (complaint.submittedBy.toString() !== req.user._id.toString()) {
    recipients.push(complaint.submittedBy.toString());
  }
  await notifyUsers(
    recipients.filter((id) => id !== req.user._id.toString()),
    {
      eventKey: `complaint:${complaint._id}:assign:${now.getTime()}`,
      type: 'incident_updated',
      title: `Complaint assigned: ${complaint.reference}`,
      message: `${complaint.title} was assigned to ${assignee.name}.`,
    },
  );

  return res.json({ complaint: serializeComplaint(complaint, req.user, true) });
});

router.patch('/:id/status', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid complaint.' });
  }
  const body = ensureObjectBody(req.body);
  const { status, priority, note = '' } = body;

  if (status !== undefined && !complaintStatuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid complaint status.' });
  }
  if (priority !== undefined && !complaintPriorities.includes(priority)) {
    return res.status(400).json({ message: 'Choose a valid priority level.' });
  }
  if (status === undefined && priority === undefined) {
    return res.status(400).json({ message: 'Provide a status or priority update.' });
  }
  if (typeof note !== 'string' || note.trim().length > 500) {
    return res.status(400).json({ message: 'Note must be 500 characters or fewer.' });
  }

  const complaint = await Complaint.findById(req.params.id).select('+attachment');
  if (!complaint) return res.status(404).json({ message: 'Complaint not found.' });

  const owner = complaint.submittedBy.toString() === req.user._id.toString();
  const assignedStaff =
    isSecurity(req.user) &&
    complaint.assignedTo?.toString() === req.user._id.toString();

  if (!isAdmin(req.user) && !assignedStaff) {
    if (
      owner &&
      priority === undefined &&
      status === 'reopened' &&
      ['resolved', 'closed'].includes(complaint.status)
    ) {
      // Resident is allowed to reopen their own resolved/closed complaint.
    } else {
      return res.status(403).json({
        message: 'You do not have permission to update this complaint status.',
      });
    }
  }
  if (priority !== undefined && !isAdmin(req.user)) {
    return res.status(403).json({ message: 'Only administrators can change complaint priority.' });
  }

  const now = new Date();
  const changes = [];
  if (status !== undefined && complaint.status !== status) {
    const prev = complaint.status;
    complaint.status = status;
    if (status === 'resolved') complaint.resolvedAt = now;
    if (status === 'closed') complaint.closedAt = now;
    if (status === 'reopened') {
      complaint.resolvedAt = null;
      complaint.closedAt = null;
    }
    changes.push(`status (${prev.replaceAll('_', ' ')} -> ${status.replaceAll('_', ' ')})`);
  }
  if (priority !== undefined && complaint.priority !== priority) {
    const prevP = complaint.priority;
    complaint.priority = priority;
    changes.push(`priority (${prevP} -> ${priority})`);
  }

  const action = status === 'reopened' ? 'reopened' : 'status_updated';
  const summary =
    changes.length > 0
      ? `Updated ${changes.join(', ')}.${note.trim() ? ` ${note.trim()}` : ''}`
      : note.trim() || 'Reviewed complaint.';
  complaint.history.push(buildHistory(req, action, complaint.status, summary));
  await complaint.save();

  const recipients = [];
  if (!owner) recipients.push(complaint.submittedBy.toString());
  if (complaint.assignedTo && complaint.assignedTo.toString() !== req.user._id.toString()) {
    recipients.push(complaint.assignedTo.toString());
  }
  if (status === 'reopened') {
    const admins = await User.find({ role: 'admin' }).select('_id').lean();
    recipients.push(...admins.map((u) => u._id.toString()));
  }
  await notifyUsers(
    recipients.filter((id) => id !== req.user._id.toString()),
    {
      eventKey: `complaint:${complaint._id}:status:${complaint.status}:${now.getTime()}`,
      type: 'incident_updated',
      title: `Complaint ${complaint.status.replaceAll('_', ' ')}: ${complaint.reference}`,
      message: `${req.user.name} updated "${complaint.title}": ${summary}`,
    },
  );

  return res.json({ complaint: serializeComplaint(complaint, req.user, true) });
});

router.post('/:id/responses', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid complaint.' });
  }
  const body = ensureObjectBody(req.body);
  const { message, isInternal = false } = body;
  if (
    typeof message !== 'string' ||
    message.trim().length < 2 ||
    message.trim().length > 1500
  ) {
    return res.status(400).json({ message: 'Enter a response between 2 and 1500 characters.' });
  }
  if (typeof isInternal !== 'boolean') {
    return res.status(400).json({ message: 'Internal flag must be true or false.' });
  }

  const complaint = await Complaint.findById(req.params.id).select('+attachment');
  if (!complaint) return res.status(404).json({ message: 'Complaint not found.' });
  if (!canAccessComplaint(req.user, complaint)) {
    return res.status(403).json({ message: 'You do not have access to this complaint.' });
  }
  if (isInternal && !isStaff(req.user)) {
    return res.status(403).json({ message: 'Only Admin and Security staff can add internal notes.' });
  }

  const now = new Date();
  complaint.responses.push({
    message: message.trim(),
    isInternal,
    authorId: req.user._id,
    authorName: req.user.name,
    authorRole: req.user.role,
    createdAt: now,
  });
  if (isStaff(req.user) && complaint.status === 'submitted' && !isInternal) {
    complaint.status = 'in_progress';
  }
  complaint.history.push(
    buildHistory(
      req,
      'response_added',
      complaint.status,
      isInternal ? 'Added an internal staff note.' : `Response added by ${req.user.name}.`,
    ),
  );
  await complaint.save();

  if (!isInternal) {
    const recipients = [];
    if (complaint.submittedBy.toString() !== req.user._id.toString()) {
      recipients.push(complaint.submittedBy.toString());
    }
    if (complaint.assignedTo && complaint.assignedTo.toString() !== req.user._id.toString()) {
      recipients.push(complaint.assignedTo.toString());
    }
    await notifyUsers(recipients, {
      eventKey: `complaint:${complaint._id}:resp:${now.getTime()}`,
      type: 'incident_updated',
      title: `New response on ${complaint.reference}`,
      message: `${req.user.name} replied to "${complaint.title}".`,
    });
  }

  return res
    .status(201)
    .json({ complaint: serializeComplaint(complaint, req.user, true) });
});

router.post('/:id/feedback', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid complaint.' });
  }
  const body = ensureObjectBody(req.body);
  const { rating, comment = '' } = body;
  if (typeof rating !== 'number' || !Number.isInteger(rating) || rating < 1 || rating > 5) {
    return res.status(400).json({ message: 'Choose a rating between 1 and 5 stars.' });
  }
  if (typeof comment !== 'string' || comment.trim().length > 1000) {
    return res.status(400).json({ message: 'Feedback comment must be 1000 characters or fewer.' });
  }

  const complaint = await Complaint.findById(req.params.id).select('+attachment');
  if (!complaint) return res.status(404).json({ message: 'Complaint not found.' });
  if (complaint.submittedBy.toString() !== req.user._id.toString()) {
    return res.status(403).json({ message: 'Only the resident who submitted this complaint can give feedback.' });
  }
  if (!['resolved', 'closed'].includes(complaint.status)) {
    return res.status(409).json({ message: 'Feedback can be submitted once the complaint is resolved or closed.' });
  }

  const now = new Date();
  complaint.feedback = {
    rating,
    comment: comment.trim(),
    submittedBy: req.user._id,
    submittedByName: req.user.name,
    submittedAt: now,
  };
  if (complaint.status === 'resolved') {
    complaint.status = 'closed';
    complaint.closedAt = now;
  }
  complaint.history.push(
    buildHistory(
      req,
      'feedback_submitted',
      complaint.status,
      `Resident submitted ${rating}/5 feedback.${comment.trim() ? ` "${comment.trim()}"` : ''}`,
    ),
  );
  await complaint.save();

  const admins = await User.find({ role: 'admin' }).select('_id').lean();
  const recipients = admins.map((u) => u._id.toString());
  if (complaint.assignedTo) recipients.push(complaint.assignedTo.toString());
  await notifyUsers(
    recipients.filter((id) => id !== req.user._id.toString()),
    {
      eventKey: `complaint:${complaint._id}:feedback:${now.getTime()}`,
      type: 'incident_updated',
      title: `Feedback received: ${complaint.reference}`,
      message: `${req.user.name} rated resolution ${rating}/5 stars for "${complaint.title}".`,
    },
  );

  return res.json({ complaint: serializeComplaint(complaint, req.user, true) });
});

export default router;
