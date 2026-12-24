import { Router } from 'express';
import Visitor from '../models/Visitor.js';
import ParkingSlot from '../models/ParkingSlot.js';
import Incident from '../models/Incident.js';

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
  const [
    total,
    today,
    checkedIn,
    checkedOut,
    pending,
    recent,
    daily,
    parkingAvailable,
    parkingReserved,
    parkingOccupied,
  ] = await Promise.all([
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
    ParkingSlot.countDocuments({ active: true, currentAssignment: null }),
    ParkingSlot.countDocuments({
      active: true,
      'currentAssignment.status': 'reserved',
    }),
    ParkingSlot.countDocuments({
      active: true,
      'currentAssignment.status': 'occupied',
    }),
  ]);
  const incidentRows = req.user.role === 'admin'
    ? await Incident.aggregate([
        { $group: { _id: '$status', count: { $sum: 1 } } },
      ])
    : null;
  const incidentCounts = incidentRows
    ? Object.fromEntries(
        ['reported', 'under_review', 'in_progress', 'resolved', 'closed'].map(
          (status) => [
            status,
            incidentRows.find((row) => row._id === status)?.count || 0,
          ],
        ),
      )
    : null;
  return res.json({
    stats: { total, today, checkedIn, checkedOut, pending },
    parking: {
      available: parkingAvailable,
      reserved: parkingReserved,
      occupied: parkingOccupied,
    },
    ...(incidentCounts
      ? {
          incidents: {
            total: Object.values(incidentCounts).reduce(
              (sum, count) => sum + count,
              0,
            ),
            ...incidentCounts,
          },
        }
      : {}),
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

router.get('/reports', async (req, res) => {
  const period = req.query.period ?? 'week';
  if (!['day', 'week', 'month'].includes(period)) {
    return res.status(400).json({ message: 'Choose a daily, weekly or monthly report.' });
  }

  const now = new Date();
  const today = new Date(Date.UTC(
    now.getUTCFullYear(),
    now.getUTCMonth(),
    now.getUTCDate(),
  ));
  const start = new Date(today);
  if (period === 'week') start.setUTCDate(start.getUTCDate() - 6);
  if (period === 'month') start.setUTCDate(1);
  const end = new Date(today);
  end.setUTCDate(end.getUTCDate() + 1);
  const scope = req.user.role === 'resident' ? { resident: req.user._id } : {};
  const match = { ...scope, scheduledAt: { $gte: start, $lt: end } };
  const [rows, dailyRows, visitors] = await Promise.all([
    Visitor.aggregate([
      { $match: match },
      { $group: { _id: '$status', count: { $sum: 1 } } },
    ]),
    Visitor.aggregate([
      { $match: match },
      {
        $group: {
          _id: {
            $dateToString: { format: '%Y-%m-%d', date: '$scheduledAt', timezone: 'UTC' },
          },
          count: { $sum: 1 },
        },
      },
      { $sort: { _id: 1 } },
    ]),
    Visitor.find(match)
      .populate('resident', 'name unit')
      .sort({ scheduledAt: -1 }),
  ]);
  const statuses = ['pending', 'approved', 'rejected', 'checked-in', 'checked-out'];
  const summary = Object.fromEntries(
    statuses.map((status) => [
      status,
      rows.find((row) => row._id === status)?.count || 0,
    ]),
  );
  const dailyCounts = new Map(dailyRows.map((row) => [row._id, row.count]));
  const days = [];
  for (const date = new Date(start); date < end; date.setUTCDate(date.getUTCDate() + 1)) {
    const key = date.toISOString().slice(0, 10);
    days.push({
      day: period === 'month'
        ? String(date.getUTCDate())
        : date.toLocaleDateString('en', { weekday: 'short', timeZone: 'UTC' }),
      visitors: dailyCounts.get(key) || 0,
    });
  }

  const totalVisitors = Object.values(summary).reduce((sum, count) => sum + count, 0);
  return res.json({
    summary,
    metrics: {
      totalVisitors,
      approvedVisits: summary.approved + summary['checked-in'] + summary['checked-out'],
      rejectedRequests: summary.rejected,
      currentlyCheckedIn: summary['checked-in'],
      completedVisits: summary['checked-out'],
    },
    daily: days,
    visitors,
  });
});

export default router;
