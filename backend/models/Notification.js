import mongoose from 'mongoose';

const notificationSchema = new mongoose.Schema(
  {
    recipient: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    eventKey: { type: String, required: true, maxlength: 180 },
    type: {
      type: String,
      enum: [
        'visitor_request',
        'visitor_approved',
        'visitor_rejected',
        'visitor_check_in',
        'visitor_check_out',
        'visitor_arrival',
        'incident_reported',
        'incident_updated',
      ],
      required: true,
    },
    title: { type: String, required: true, trim: true, maxlength: 120 },
    message: { type: String, required: true, trim: true, maxlength: 500 },
    visitor: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Visitor',
      default: null,
    },
    incident: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Incident',
      default: null,
    },
    readAt: { type: Date, default: null },
  },
  { timestamps: true },
);

notificationSchema.index({ recipient: 1, eventKey: 1 }, { unique: true });
notificationSchema.index({ recipient: 1, readAt: 1, createdAt: -1 });

export default mongoose.model('Notification', notificationSchema);
