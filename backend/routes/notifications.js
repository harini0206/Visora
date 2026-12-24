import { Router } from 'express';
import mongoose from 'mongoose';
import Notification from '../models/Notification.js';

const router = Router();
const MAX_NOTIFICATIONS = 100;

const toResponse = (notification) => ({
  id: notification._id.toString(),
  type: notification.type,
  title: notification.title,
  message: notification.message,
  visitorId: notification.visitor?.toString() ?? null,
  incidentId: notification.incident?.toString() ?? null,
  createdAt: notification.createdAt,
  readAt: notification.readAt,
});

router.get('/unread-count', async (req, res) => {
  const unreadCount = await Notification.countDocuments({
    recipient: req.user._id,
    readAt: null,
  });
  return res.json({ unreadCount });
});

router.get('/', async (req, res) => {
  const filter = req.query.filter ?? 'all';
  if (!['all', 'unread', 'read'].includes(filter)) {
    return res.status(400).json({ message: 'Choose All, Unread or Read notifications.' });
  }
  const query = { recipient: req.user._id };
  if (filter === 'unread') query.readAt = null;
  if (filter === 'read') query.readAt = { $ne: null };

  const [notifications, unreadCount] = await Promise.all([
    Notification.find(query).sort({ createdAt: -1 }).limit(MAX_NOTIFICATIONS).lean(),
    Notification.countDocuments({ recipient: req.user._id, readAt: null }),
  ]);
  return res.json({
    notifications: notifications.map(toResponse),
    unreadCount,
  });
});

router.patch('/read-all', async (req, res) => {
  const readAt = new Date();
  const result = await Notification.updateMany(
    { recipient: req.user._id, readAt: null },
    { $set: { readAt } },
  );
  const unreadCount = await Notification.countDocuments({
    recipient: req.user._id,
    readAt: null,
  });
  return res.json({
    updatedCount: result.modifiedCount,
    unreadCount,
    readAt,
  });
});

router.patch('/:id/read', async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) {
    return res.status(400).json({ message: 'Choose a valid notification.' });
  }
  const filter = { _id: req.params.id, recipient: req.user._id };
  const existing = await Notification.findOne(filter);
  if (!existing) {
    return res.status(404).json({ message: 'Notification not found.' });
  }
  if (existing.readAt == null) {
    existing.readAt = new Date();
    await existing.save();
  }
  const unreadCount = await Notification.countDocuments({
    recipient: req.user._id,
    readAt: null,
  });
  return res.json({ notification: toResponse(existing), unreadCount });
});

export default router;
