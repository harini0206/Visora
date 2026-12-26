import mongoose from 'mongoose';

export const emergencyTypes = [
  'medical',
  'fire',
  'security_threat',
  'suspicious_activity',
  'accident',
  'power_hazard',
  'other',
];

export const emergencySeverities = ['critical', 'high', 'medium'];

export const emergencyStatuses = [
  'active',
  'acknowledged',
  'responding',
  'resolved',
  'false_alarm',
];

export const emergencyHistoryActions = [
  'triggered',
  'acknowledged',
  'responding',
  'location_updated',
  'note_added',
  'resolved',
  'false_alarm',
];

const locationPingSchema = new mongoose.Schema({
  label: { type: String, required: true, trim: true, maxlength: 160 },
  latitude: { type: Number, min: -90, max: 90, default: null },
  longitude: { type: Number, min: -180, max: 180, default: null },
  accuracyMeters: { type: Number, min: 0, max: 100000, default: null },
  recordedAt: { type: Date, required: true, default: Date.now },
  recordedBy: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true,
  },
  recordedByName: { type: String, required: true, maxlength: 80 },
});

const historySchema = new mongoose.Schema({
  action: { type: String, enum: emergencyHistoryActions, required: true },
  status: { type: String, enum: emergencyStatuses, required: true },
  note: { type: String, trim: true, maxlength: 500, default: '' },
  actorId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true,
  },
  actorName: { type: String, required: true, maxlength: 80 },
  actorRole: {
    type: String,
    enum: ['admin', 'security', 'resident'],
    required: true,
  },
  createdAt: { type: Date, required: true, default: Date.now },
});

const emergencyAlertSchema = new mongoose.Schema(
  {
    reference: { type: String, required: true, unique: true, maxlength: 32 },
    type: { type: String, enum: emergencyTypes, required: true },
    severity: {
      type: String,
      enum: emergencySeverities,
      required: true,
      default: 'high',
    },
    status: {
      type: String,
      enum: emergencyStatuses,
      required: true,
      default: 'active',
    },
    message: { type: String, trim: true, maxlength: 1000, default: '' },
    triggeredBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    triggeredByName: { type: String, required: true, maxlength: 80 },
    triggeredByRole: {
      type: String,
      enum: ['admin', 'security', 'resident'],
      required: true,
    },
    triggeredByUnit: { type: String, trim: true, maxlength: 40, default: '' },
    triggeredByPhone: { type: String, trim: true, maxlength: 30, default: '' },
    currentLocation: { type: locationPingSchema, required: true },
    locationHistory: { type: [locationPingSchema], default: [] },
    assignedResponder: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      default: null,
    },
    assignedResponderName: { type: String, maxlength: 80, default: null },
    acknowledgedAt: { type: Date, default: null },
    resolvedAt: { type: Date, default: null },
    notificationsSentCount: { type: Number, default: 0, min: 0 },
    history: { type: [historySchema], default: [] },
  },
  { timestamps: true },
);

emergencyAlertSchema.index({ status: 1, createdAt: -1 });
emergencyAlertSchema.index({ triggeredBy: 1, createdAt: -1 });
emergencyAlertSchema.index({ type: 1, status: 1 });

export default mongoose.model('EmergencyAlert', emergencyAlertSchema);
