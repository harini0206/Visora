import mongoose from 'mongoose';

export const patrolStatuses = [
  'scheduled',
  'in_progress',
  'completed',
  'missed',
  'cancelled',
];
export const patrolRecurrences = ['once', 'daily', 'weekly'];
export const checkpointVisitStatuses = ['pending', 'verified', 'skipped'];
export const patrolActivityActions = [
  'scheduled',
  'assigned',
  'started',
  'checkpoint_verified',
  'checkpoint_skipped',
  'incident_reported',
  'completed',
  'updated',
  'missed',
  'cancelled',
];

const checkpointVisitSchema = new mongoose.Schema({
  checkpoint: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'PatrolCheckpoint',
    required: true,
  },
  name: { type: String, required: true, trim: true, maxlength: 100 },
  code: { type: String, required: true, uppercase: true, trim: true, maxlength: 32 },
  location: { type: String, required: true, trim: true, maxlength: 160 },
  zone: { type: String, trim: true, maxlength: 80, default: 'General' },
  order: { type: Number, default: 0, min: 0 },
  status: {
    type: String,
    enum: checkpointVisitStatuses,
    default: 'pending',
    required: true,
  },
  scannedAt: { type: Date, default: null },
  scannedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  scannedByName: { type: String, maxlength: 80, default: null },
  verifiedVia: { type: String, enum: ['qr', 'manual', null], default: null },
  notes: { type: String, trim: true, maxlength: 500, default: '' },
  incidentId: { type: mongoose.Schema.Types.ObjectId, ref: 'Incident', default: null },
  incidentReference: { type: String, maxlength: 32, default: null },
});

const activitySchema = new mongoose.Schema({
  action: { type: String, enum: patrolActivityActions, required: true },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  actorName: { type: String, required: true, maxlength: 80 },
  actorRole: { type: String, enum: ['admin', 'security'], required: true },
  summary: { type: String, required: true, maxlength: 500 },
  createdAt: { type: Date, default: Date.now, required: true },
});

const patrolScheduleSchema = new mongoose.Schema(
  {
    reference: { type: String, required: true, unique: true, maxlength: 32 },
    title: { type: String, required: true, trim: true, minlength: 3, maxlength: 120 },
    description: { type: String, trim: true, maxlength: 1000, default: '' },
    assignedGuard: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    assignedGuardName: { type: String, required: true, maxlength: 80 },
    scheduledStart: { type: Date, required: true },
    scheduledEnd: { type: Date, required: true },
    recurrence: { type: String, enum: patrolRecurrences, default: 'once' },
    status: {
      type: String,
      enum: patrolStatuses,
      default: 'scheduled',
      required: true,
    },
    startedAt: { type: Date, default: null },
    completedAt: { type: Date, default: null },
    checkpoints: { type: [checkpointVisitSchema], default: [] },
    activity: { type: [activitySchema], default: [] },
    createdBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    createdByName: { type: String, required: true, maxlength: 80 },
  },
  { timestamps: true },
);

patrolScheduleSchema.index({ assignedGuard: 1, scheduledStart: -1 });
patrolScheduleSchema.index({ status: 1, scheduledStart: -1 });
patrolScheduleSchema.index({ scheduledStart: -1, _id: -1 });

export default mongoose.model('PatrolSchedule', patrolScheduleSchema);
