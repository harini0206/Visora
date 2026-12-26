import mongoose from 'mongoose';

export const securityStatuses = ['flagged', 'blacklisted', 'cleared'];
export const securityAuditActions = ['created', 'reviewed', 'updated', 'removed'];

const auditSchema = new mongoose.Schema({
  action: { type: String, enum: securityAuditActions, required: true },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  actorName: { type: String, required: true, maxlength: 80 },
  actorRole: { type: String, enum: ['admin', 'security'], required: true },
  summary: { type: String, required: true, maxlength: 500 },
  previousStatus: { type: String, enum: [...securityStatuses, null], default: null },
  nextStatus: { type: String, enum: [...securityStatuses, null], default: null },
  createdAt: { type: Date, required: true, default: Date.now },
});

const recordSchema = new mongoose.Schema({
  visitorName: { type: String, required: true, trim: true, minlength: 2, maxlength: 100 },
  phone: { type: String, required: true, trim: true, maxlength: 30 },
  photo: { type: String, default: null, maxlength: 3000000, select: false },
  hasPhoto: { type: Boolean, default: false },
  reason: { type: String, required: true, trim: true, minlength: 5, maxlength: 1000 },
  status: { type: String, enum: securityStatuses, required: true, default: 'flagged' },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  createdByName: { type: String, required: true, maxlength: 80 },
  lastReviewedAt: { type: Date, default: null },
  lastReviewedByName: { type: String, default: null, maxlength: 80 },
  createdAt: { type: Date, required: true, default: Date.now },
  updatedAt: { type: Date, required: true, default: Date.now },
  audit: { type: [auditSchema], default: [] },
}, { timestamps: false });

recordSchema.index({ status: 1, updatedAt: -1 });
recordSchema.index({ phone: 1, status: 1 });
recordSchema.index({ visitorName: 1 });

export default mongoose.model('VisitorSecurityRecord', recordSchema);
