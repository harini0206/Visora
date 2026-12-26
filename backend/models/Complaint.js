import mongoose from 'mongoose';

export const complaintCategories = [
  'maintenance',
  'security',
  'cleanliness',
  'noise',
  'parking',
  'plumbing',
  'electrical',
  'amenities',
  'visitor_service',
  'other',
];

export const complaintPriorities = ['low', 'medium', 'high', 'urgent'];

export const complaintStatuses = [
  'submitted',
  'assigned',
  'in_progress',
  'resolved',
  'closed',
  'reopened',
];

export const complaintHistoryActions = [
  'submitted',
  'assigned',
  'status_updated',
  'response_added',
  'feedback_submitted',
  'reopened',
];

const responseSchema = new mongoose.Schema({
  message: {
    type: String,
    required: true,
    trim: true,
    minlength: 2,
    maxlength: 1500,
  },
  isInternal: { type: Boolean, default: false },
  authorId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true,
  },
  authorName: { type: String, required: true, maxlength: 80 },
  authorRole: {
    type: String,
    enum: ['admin', 'security', 'resident'],
    required: true,
  },
  createdAt: { type: Date, required: true, default: Date.now },
});

const historySchema = new mongoose.Schema({
  action: { type: String, enum: complaintHistoryActions, required: true },
  status: { type: String, enum: complaintStatuses, required: true },
  note: { type: String, trim: true, maxlength: 600, default: '' },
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

const feedbackSchema = new mongoose.Schema(
  {
    rating: { type: Number, required: true, min: 1, max: 5 },
    comment: { type: String, trim: true, maxlength: 1000, default: '' },
    submittedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    submittedByName: { type: String, required: true, maxlength: 80 },
    submittedAt: { type: Date, required: true, default: Date.now },
  },
  { _id: false },
);

const complaintSchema = new mongoose.Schema(
  {
    reference: { type: String, required: true, unique: true, maxlength: 32 },
    title: {
      type: String,
      required: true,
      trim: true,
      minlength: 5,
      maxlength: 120,
    },
    description: {
      type: String,
      required: true,
      trim: true,
      minlength: 10,
      maxlength: 3000,
    },
    category: { type: String, enum: complaintCategories, required: true },
    priority: {
      type: String,
      enum: complaintPriorities,
      required: true,
      default: 'medium',
    },
    status: {
      type: String,
      enum: complaintStatuses,
      required: true,
      default: 'submitted',
    },
    location: { type: String, trim: true, maxlength: 160, default: '' },
    attachment: { type: String, default: null, maxlength: 3000000, select: false },
    hasAttachment: { type: Boolean, default: false },
    submittedBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    submittedByName: { type: String, required: true, maxlength: 80 },
    submittedByRole: {
      type: String,
      enum: ['admin', 'security', 'resident'],
      required: true,
    },
    submittedByUnit: { type: String, trim: true, maxlength: 40, default: '' },
    assignedTo: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      default: null,
    },
    assignedToName: { type: String, maxlength: 80, default: null },
    assignedToRole: {
      type: String,
      enum: ['admin', 'security', null],
      default: null,
    },
    assignedAt: { type: Date, default: null },
    resolvedAt: { type: Date, default: null },
    closedAt: { type: Date, default: null },
    responses: { type: [responseSchema], default: [] },
    feedback: { type: feedbackSchema, default: null },
    history: { type: [historySchema], default: [] },
  },
  { timestamps: true },
);

complaintSchema.index({ submittedBy: 1, createdAt: -1 });
complaintSchema.index({ assignedTo: 1, status: 1, createdAt: -1 });
complaintSchema.index({ status: 1, priority: 1, createdAt: -1 });
complaintSchema.index({ category: 1, status: 1 });

export default mongoose.model('Complaint', complaintSchema);
