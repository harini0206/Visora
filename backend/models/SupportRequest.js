import mongoose from 'mongoose';

const supportRequestSchema = new mongoose.Schema(
  {
    submittedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    subject: { type: String, required: true, trim: true, maxlength: 120 },
    category: {
      type: String,
      required: true,
      enum: ['Account access', 'Visitor management', 'Security', 'Other'],
    },
    description: { type: String, required: true, trim: true, maxlength: 3000 },
    status: {
      type: String,
      enum: ['submitted', 'acknowledged', 'in-progress', 'resolved', 'closed'],
      default: 'submitted',
      index: true,
    },
    assignedTo: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
    adminResponse: { type: String, trim: true, maxlength: 3000, default: '' },
  },
  { timestamps: true },
);

export default mongoose.model('SupportRequest', supportRequestSchema);
