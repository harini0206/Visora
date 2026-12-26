import mongoose from 'mongoose';
import { securityAuditActions, securityStatuses } from './VisitorSecurityRecord.js';

const schema = new mongoose.Schema({
  recordId: { type: String, required: true, maxlength: 32 },
  visitorName: { type: String, required: true, maxlength: 100 },
  phone: { type: String, required: true, maxlength: 30 },
  action: { type: String, enum: securityAuditActions, required: true },
  actorId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  actorName: { type: String, required: true, maxlength: 80 },
  actorRole: { type: String, enum: ['admin', 'security'], required: true },
  summary: { type: String, required: true, maxlength: 500 },
  previousStatus: { type: String, enum: [...securityStatuses, null], default: null },
  nextStatus: { type: String, enum: [...securityStatuses, null], default: null },
  createdAt: { type: Date, required: true, default: Date.now },
});

schema.index({ recordId: 1, createdAt: -1 });
schema.index({ action: 1, createdAt: -1 });
schema.index({ createdAt: -1 });

export default mongoose.model('VisitorSecurityAudit', schema);
