import mongoose from 'mongoose';

const categories = [
  'security_concern',
  'unauthorized_visitor',
  'medical_emergency',
  'fire_emergency',
  'parking_issue',
  'property_damage',
  'other',
];
const statuses = ['reported', 'under_review', 'in_progress', 'resolved', 'closed'];

const incidentUpdateSchema = new mongoose.Schema({
  status: { type: String, enum: statuses, required: true },
  note: { type: String, trim: true, maxlength: 1000, default: '' },
  changedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  changedByName: { type: String, required: true, maxlength: 80 },
  changedByRole: { type: String, enum: ['admin', 'resident', 'security'], required: true },
  createdAt: { type: Date, default: Date.now, required: true },
});

const incidentNotificationSchema = new mongoose.Schema({
  eventKey: { type: String, required: true, maxlength: 180 },
  type: {
    type: String,
    enum: ['incident_reported', 'incident_updated'],
    required: true,
  },
  title: { type: String, required: true, trim: true, maxlength: 120 },
  message: { type: String, required: true, trim: true, maxlength: 500 },
  recipientIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
  recipientRoles: [{ type: String, enum: ['admin', 'security'] }],
  excludedRecipientId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    default: null,
  },
  attempts: { type: Number, default: 0, min: 0 },
  nextAttemptAt: { type: Date, default: Date.now, required: true },
});

const incidentSchema = new mongoose.Schema(
  {
    reference: { type: String, required: true, unique: true, maxlength: 32 },
    reportedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    title: { type: String, required: true, trim: true, minlength: 5, maxlength: 120 },
    description: { type: String, required: true, trim: true, minlength: 10, maxlength: 3000 },
    category: { type: String, enum: categories, required: true },
    location: { type: String, required: true, trim: true, minlength: 2, maxlength: 160 },
    reportedAt: { type: Date, required: true, default: Date.now },
    status: { type: String, enum: statuses, required: true, default: 'reported' },
    history: { type: [incidentUpdateSchema], default: [] },
    notificationOutbox: { type: [incidentNotificationSchema], default: [] },
    attachment: { type: String, default: null, maxlength: 3000000, select: false },
  },
  { timestamps: true },
);

incidentSchema.index({ reportedBy: 1, reportedAt: -1 });
incidentSchema.index({ status: 1, category: 1, reportedAt: -1 });
incidentSchema.index({ reportedAt: -1, _id: -1 });
incidentSchema.index({ 'notificationOutbox.nextAttemptAt': 1 });

export { categories as incidentCategories, statuses as incidentStatuses };
export default mongoose.model('Incident', incidentSchema);
