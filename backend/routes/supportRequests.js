import { Router } from 'express';
import mongoose from 'mongoose';
import SupportRequest from '../models/SupportRequest.js';
import User from '../models/User.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
const statuses = ['submitted', 'acknowledged', 'in-progress', 'resolved', 'closed'];
const categories = ['Account access', 'Visitor management', 'Security', 'Other'];
const populatePeople = (query) => query
  .populate('submittedBy', 'name email role unit')
  .populate('assignedTo', 'name role');

function pagination(query) {
  const page = Math.max(1, Number.parseInt(query.page, 10) || 1);
  const limit = Math.min(100, Math.max(1, Number.parseInt(query.limit, 10) || 25));
  return { page, limit, skip: (page - 1) * limit };
}

function buildFilters(query) {
  const filter = {};
  if (query.status && query.status !== 'all') {
    if (!statuses.includes(query.status)) return { error: 'Choose a valid support request status.' };
    filter.status = query.status;
  }
  if (query.category && query.category !== 'all') {
    if (!categories.includes(query.category)) return { error: 'Choose a valid support request category.' };
    filter.category = query.category;
  }
  if (query.search !== undefined && typeof query.search !== 'string') {
    return { error: 'Search must be a string.' };
  }
  if (query.search?.trim()) {
    const escaped = query.search.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const expression = new RegExp(escaped, 'i');
    filter.$or = [{ subject: expression }, { description: expression }];
  }
  return { filter };
}

async function listRequests(filter, query, res) {
  const filters = buildFilters(query);
  if (filters.error) return res.status(400).json({ message: filters.error });
  const { page, limit, skip } = pagination(query);
  const combined = { ...filter, ...filters.filter };
  const [requests, total] = await Promise.all([
    populatePeople(SupportRequest.find(combined).sort({ updatedAt: -1 }).skip(skip).limit(limit)),
    SupportRequest.countDocuments(combined),
  ]);
  return res.json({ requests, page, limit, total });
}

router.get('/mine', async (req, res) => listRequests({ submittedBy: req.user._id }, req.query, res));

router.get('/admin', allowRoles('admin'), async (req, res) => listRequests({}, req.query, res));

router.post('/', async (req, res) => {
  const body = req.body && typeof req.body === 'object' && !Array.isArray(req.body)
    ? req.body
    : {};
  const { subject, category, description } = body;
  if (
    typeof subject !== 'string' ||
    !subject.trim() ||
    typeof category !== 'string' ||
    typeof description !== 'string' ||
    !description.trim()
  ) {
    return res.status(400).json({ message: 'Subject, category and description are required.' });
  }
  if (subject.trim().length < 5) return res.status(400).json({ message: 'Subject must be at least 5 characters.' });
  if (!categories.includes(category)) return res.status(400).json({ message: 'Choose a valid support category.' });
  if (description.trim().length < 10) return res.status(400).json({ message: 'Description must be at least 10 characters.' });
  const request = await SupportRequest.create({
    submittedBy: req.user._id,
    subject: subject.trim(),
    category,
    description: description.trim(),
  });
  await request.populate('submittedBy', 'name email role unit');
  return res.status(201).json({ request });
});

router.patch('/:id', allowRoles('admin'), async (req, res) => {
  const body = req.body && typeof req.body === 'object' && !Array.isArray(req.body)
    ? req.body
    : {};
  const { status, adminResponse, assignedTo } = body;
  if (status !== undefined && !statuses.includes(status)) {
    return res.status(400).json({ message: 'Choose a valid support request status.' });
  }
  if (adminResponse !== undefined && (typeof adminResponse !== 'string' || adminResponse.length > 3000)) {
    return res.status(400).json({ message: 'Admin response must be 3,000 characters or fewer.' });
  }
  if (assignedTo !== undefined && assignedTo !== null) {
    if (!mongoose.isValidObjectId(assignedTo)) return res.status(400).json({ message: 'Choose a valid staff member.' });
    const assignee = await User.findById(assignedTo).select('role');
    if (!assignee || !['admin', 'security'].includes(assignee.role)) {
      return res.status(400).json({ message: 'Support requests can only be assigned to an admin or security staff member.' });
    }
  }
  const update = {};
  if (status !== undefined) update.status = status;
  if (adminResponse !== undefined) update.adminResponse = adminResponse.trim();
  if (assignedTo !== undefined) update.assignedTo = assignedTo;
  if (Object.keys(update).length === 0) return res.status(400).json({ message: 'Provide a status, response or assignee update.' });

  const request = await populatePeople(
    SupportRequest.findByIdAndUpdate(req.params.id, update, { new: true, runValidators: true }),
  );
  if (!request) return res.status(404).json({ message: 'Support request not found.' });
  return res.json({ request });
});

export default router;
