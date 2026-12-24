import Notification from '../models/Notification.js';
import Incident from '../models/Incident.js';
import User from '../models/User.js';
import Visitor from '../models/Visitor.js';

const INCIDENT_NOTIFICATION_RETRY_INTERVAL_MS = 10000;
const INCIDENT_NOTIFICATION_BATCH_SIZE = 50;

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
          visitor: event.visitorId ?? null,
          incident: event.incidentId ?? null,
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

export function buildIncidentReportedNotification(incident) {
  const reporterId = incident.reportedBy?._id ?? incident.reportedBy;
  return {
    eventKey: `incident:${incident._id}:reported`,
    type: 'incident_reported',
    title: `Incident reported · ${incident.reference}`,
    message: `${incident.category.replaceAll('_', ' ')} reported at ${incident.location}.`,
    recipientRoles: ['admin', 'security'],
    excludedRecipientId: reporterId,
  };
}

export function buildIncidentUpdatedNotification(incident, update) {
  const status = incident.status.replaceAll('_', ' ');
  const note = update.note ? ` ${update.note.slice(0, 350)}` : '';
  return {
    eventKey: `incident:${incident._id}:update:${update._id}`,
    type: 'incident_updated',
    title: `Incident updated · ${incident.reference}`,
    message: `Status: ${status}.${note}`,
    recipientIds: [incident.reportedBy?._id ?? incident.reportedBy],
    recipientRoles: ['admin', 'security'],
  };
}

async function deliverIncidentNotification(incidentId, event) {
  const roleUsers = event.recipientRoles?.length
    ? await User.find({ role: { $in: event.recipientRoles } })
        .select('_id')
        .lean()
    : [];
  const excludedRecipientId = event.excludedRecipientId?.toString();
  const recipients = [
    ...(event.recipientIds ?? []),
    ...roleUsers.map((user) => user._id),
  ].filter((recipient) => recipient?.toString() !== excludedRecipientId);
  await notifyUsers(recipients, {
    eventKey: event.eventKey,
    type: event.type,
    title: event.title,
    message: event.message,
    incidentId,
  });
  await Incident.updateOne(
    { _id: incidentId, 'notificationOutbox._id': event._id },
    { $pull: { notificationOutbox: { _id: event._id } } },
  );
}

let incidentNotificationRetryRunning = false;

async function retryPendingIncidentNotifications() {
  if (incidentNotificationRetryRunning) return;
  incidentNotificationRetryRunning = true;
  try {
    const now = new Date();
    const incidents = await Incident.find({
      notificationOutbox: { $elemMatch: { nextAttemptAt: { $lte: now } } },
    })
      .select('_id notificationOutbox')
      .sort({ updatedAt: 1 })
      .limit(INCIDENT_NOTIFICATION_BATCH_SIZE)
      .lean();
    for (const incident of incidents) {
      for (const event of incident.notificationOutbox) {
        if (event.nextAttemptAt > now) continue;
        try {
          await deliverIncidentNotification(incident._id, event);
        } catch (error) {
          const attempts = event.attempts ?? 0;
          const retryDelay = Math.min(5000 * 2 ** Math.min(attempts, 9), 3600000);
          await Incident.updateOne(
            { _id: incident._id, 'notificationOutbox._id': event._id },
            {
              $inc: { 'notificationOutbox.$.attempts': 1 },
              $set: {
                'notificationOutbox.$.nextAttemptAt': new Date(
                  Date.now() + retryDelay,
                ),
              },
            },
          );
          console.error(
            `Incident notification ${event.eventKey} failed; retry scheduled.`,
            error,
          );
        }
      }
    }
  } finally {
    incidentNotificationRetryRunning = false;
  }
}

export function startIncidentNotificationRetryJob() {
  const run = () => {
    retryPendingIncidentNotifications().catch((error) => {
      console.error('Incident notification retry job failed.', error);
    });
  };
  run();
  const timer = setInterval(run, INCIDENT_NOTIFICATION_RETRY_INTERVAL_MS);
  timer.unref();
  return timer;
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
