import { Router } from 'express';
import Visitor from '../models/Visitor.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();

router.get('/', async (req, res) => {
  const scope = req.user.role === 'resident' ? { resident: req.user._id } : {};
  const now = new Date();
  const todayStart = new Date(Date.UTC(
    now.getUTCFullYear(),
    now.getUTCMonth(),
    now.getUTCDate(),
  ));
  const tomorrow = new Date(todayStart);
  tomorrow.setUTCDate(tomorrow.getUTCDate() + 1);
  const weekStart = new Date(todayStart);
  weekStart.setUTCDate(weekStart.getUTCDate() - 6);
  const [total, today, checkedIn, checkedOut, pending, recent, daily] = await Promise.all([
    Visitor.countDocuments(scope),
    Visitor.countDocuments({
      ...scope,
      scheduledAt: { $gte: todayStart, $lt: tomorrow },
    }),
    Visitor.countDocuments({ ...scope, status: 'checked-in' }),
    Visitor.countDocuments({ ...scope, status: 'checked-out' }),
    Visitor.countDocuments({ ...scope, status: 'pending' }),
    Visitor.find(scope).populate('resident', 'name unit').sort({ createdAt: -1 }).limit(6),
    Visitor.aggregate([
      {
        $match: {
          ...scope,
          scheduledAt: { $gte: weekStart, $lt: tomorrow },
        },
      },
      { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: '$scheduledAt' } }, count: { $sum: 1 } } },
      { $sort: { _id: 1 } },
    ]),
  ]);
  return res.json({
    stats: { total, today, checkedIn, checkedOut, pending },
    recent,
    daily: Array.from({ length: 7 }, (_, index) => {
      const date = new Date(weekStart);
      date.setUTCDate(date.getUTCDate() + index);
      const key = date.toISOString().slice(0, 10);
      return {
        day: date.toLocaleDateString('en', {
          weekday: 'short',
          timeZone: 'UTC',
        }),
        visitors: daily.find((entry) => entry._id === key)?.count || 0,
      };
    }),
  });
});

router.get('/reports', allowRoles('admin', 'security'), async (req, res) => {
  const { period = 'week' } = req.query;
  const start = new Date();
  start.setHours(0, 0, 0, 0);
  if (period === 'day') start.setDate(start.getDate());
  else if (period === 'month') start.setDate(1);
  else start.setDate(start.getDate() - 6);
  const rows = await Visitor.aggregate([
    { $match: { scheduledAt: { $gte: start } } },
    { $group: { _id: '$status', count: { $sum: 1 } } },
  ]);
  const visitors = await Visitor.find({ scheduledAt: { $gte: start } }).populate('resident', 'name unit').sort({ scheduledAt: -1 });
  return res.json({
    summary: Object.fromEntries(['pending', 'approved', 'rejected', 'checked-in', 'checked-out'].map((status) => [status, rows.find((row) => row._id === status)?.count || 0])),
    visitors,
  });
});

export default router;
