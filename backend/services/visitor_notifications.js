import Notification from '../models/Notification.js';
import User from '../models/User.js';
import Visitor from '../models/Visitor.js';

const formatVisitTime = (value) =>
  new Intl.DateTimeFormat('en-US', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(value);

async function notifyRecipient(recipient, event) {
  try {
    await Notification.updateOne(
      { recipient, eventKey: event.eventKey },
      {
        $setOnInsert: {
          recipient,
          eventKey: event.eventKey,
          type: event.type,
          title: event.title,
          message: event.message,
          visitor: event.visitorId,
          readAt: null,
        },
      },
      { upsert: true, runValidators: true },
    );
  } catch (error) {
    if (error?.code !== 11000) throw error;
  }
}

async function notifyUsers(users, event) {
  const recipientIds = [
    ...new Set(
      users.map((user) => {
        const id = user?._id ?? user;
        return id.toString();
      }),
    ),
  ];
  await Promise.all(recipientIds.map((recipient) => notifyRecipient(recipient, event)));
}

async function notifyRole(role, event) {
  const users = await User.find({ role }).select('_id').lean();
  await notifyUsers(users.map((user) => user._id), event);
}

function visitorEvent(visitor, type, title, message, eventSuffix = type) {
  return {
    eventKey: `visitor:${visitor._id}:${eventSuffix}`,
    type,
    title,
    message,
    visitorId: visitor._id,
  };
}

export async function notifyVisitorRequestCreated(visitor) {
  const event = visitorEvent(
    visitor,
    'visitor_request',
    'Visitor approval needed',
    `New request: ${visitor.name} is scheduled to visit unit ${visitor.unit} at ${formatVisitTime(visitor.scheduledAt)}.`,
  );
  await notifyRole('admin', event);
}

export async function notifyVisitorRegistered(visitor) {
  const event = visitorEvent(
    visitor,
    'visitor_request',
    'New visitor registration',
    `${visitor.name} was registered for unit ${visitor.unit} at ${formatVisitTime(visitor.scheduledAt)}.`,
    'registration',
  );
  await notifyRole('admin', event);
}

export async function notifyVisitorApproved(visitor) {
  const scheduled = formatVisitTime(visitor.scheduledAt);
  const residentEvent = visitorEvent(
    visitor,
    'visitor_approved',
    'Visitor request approved',
    `${visitor.name} was approved for ${scheduled}.`,
  );
  const securityEvent = visitorEvent(
    visitor,
    'visitor_approved',
    'Approved visitor scheduled',
    `${visitor.name} is approved for unit ${visitor.unit} at ${scheduled}.`,
  );
  await Promise.all([
    notifyUsers([visitor.resident], residentEvent),
    notifyRole('security', securityEvent),
  ]);
}

export async function notifyVisitorRejected(visitor) {
  await notifyUsers(
    [visitor.resident],
    visitorEvent(
      visitor,
      'visitor_rejected',
      'Visitor request rejected',
      `${visitor.name}’s visitor request for ${formatVisitTime(visitor.scheduledAt)} was rejected.`,
    ),
  );
}

export async function notifyVisitorActivity(visitor, activity) {
  const checkedIn = activity === 'check-in';
  const type = checkedIn ? 'visitor_check_in' : 'visitor_check_out';
  const label = checkedIn ? 'checked in' : 'checked out';
  const event = visitorEvent(
    visitor,
    type,
    checkedIn ? 'Visitor checked in' : 'Visitor checked out',
    `${visitor.name} ${label} at unit ${visitor.unit}.`,
  );
  await Promise.all([
    notifyUsers([visitor.resident], event),
    notifyRole('admin', event),
    notifyRole('security', event),
  ]);
}

export async function notifyUpcomingVisitorArrivals() {
  const now = new Date();
  const reminderDeadline = new Date(now.getTime() + 30 * 60 * 1000);
  const [visitors, securityUsers] = await Promise.all([
    Visitor.find({
      isPreRegistration: true,
      status: 'approved',
      scheduledAt: { $gt: now, $lte: reminderDeadline },
    })
      .select('_id name unit scheduledAt')
      .lean(),
    User.find({ role: 'security' }).select('_id').lean(),
  ]);
  if (securityUsers.length === 0) return;

  await Promise.all(
    visitors.map((visitor) => {
      const event = {
        eventKey: `visitor:${visitor._id}:arrival:${visitor.scheduledAt.getTime()}`,
        type: 'visitor_arrival',
        title: 'Upcoming visitor arrival',
        message: `${visitor.name} is expected at unit ${visitor.unit} at ${formatVisitTime(visitor.scheduledAt)}.`,
        visitorId: visitor._id,
      };
      return notifyUsers(
        securityUsers.map((user) => user._id),
        event,
      );
    }),
  );
}

export function startVisitorArrivalReminderJob() {
  const run = () => {
    notifyUpcomingVisitorArrivals().catch((error) => {
      console.error('Visitor arrival notification job failed.', error);
    });
  };
  run();
  const timer = setInterval(run, 60 * 1000);
  timer.unref();
  return timer;
}
