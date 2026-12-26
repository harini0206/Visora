import mongoose from 'mongoose';

const patrolCheckpointSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: true,
      trim: true,
      minlength: 2,
      maxlength: 100,
    },
    code: {
      type: String,
      required: true,
      unique: true,
      uppercase: true,
      trim: true,
      minlength: 2,
      maxlength: 32,
    },
    location: {
      type: String,
      required: true,
      trim: true,
      minlength: 2,
      maxlength: 160,
    },
    zone: {
      type: String,
      trim: true,
      maxlength: 80,
      default: 'General',
    },
    description: {
      type: String,
      trim: true,
      maxlength: 500,
      default: '',
    },
    order: {
      type: Number,
      default: 0,
      min: 0,
    },
    qrToken: {
      type: String,
      required: true,
      unique: true,
      maxlength: 120,
    },
    active: {
      type: Boolean,
      default: true,
    },
    createdBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    createdByName: {
      type: String,
      required: true,
      maxlength: 80,
    },
  },
  { timestamps: true },
);

patrolCheckpointSchema.index({ active: 1, order: 1, name: 1 });
patrolCheckpointSchema.index({ zone: 1, active: 1 });

export default mongoose.model('PatrolCheckpoint', patrolCheckpointSchema);
