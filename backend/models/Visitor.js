import mongoose from 'mongoose';

const visitorSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 80 },
    phone: { type: String, required: true, trim: true, maxlength: 20 },
    photo: { type: String, default: '', maxlength: 4500000 },
    purpose: { type: String, required: true, trim: true, maxlength: 160 },
    resident: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    unit: { type: String, required: true, trim: true, maxlength: 30 },
    vehicle: { type: String, trim: true, uppercase: true, default: '' },
    vehicleType: { type: String, trim: true, lowercase: true, default: '', maxlength: 24 },
    vehicleModel: { type: String, trim: true, maxlength: 60, default: '' },
    parkingSlot: { type: mongoose.Schema.Types.ObjectId, ref: 'ParkingSlot', default: null },
    status: {
      type: String,
      enum: ['pending', 'approved', 'rejected', 'checked-in', 'checked-out'],
      default: 'pending',
    },
    isPreRegistration: { type: Boolean, default: false },
    scheduledAt: { type: Date, default: Date.now },
    expectedDepartureAt: { type: Date, default: null },
    qrTokenHash: { type: String, select: false },
    qrValidFrom: { type: Date, default: null },
    qrExpiresAt: { type: Date, default: null },
    qrCheckedInAt: { type: Date, default: null },
    qrUsedAt: { type: Date, default: null },
    checkedInAt: { type: Date, default: null },
    checkedOutAt: { type: Date, default: null },
    createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  },
  { timestamps: true },
);

visitorSchema.index({ name: 'text', phone: 'text', purpose: 'text', unit: 'text', vehicle: 'text' });
visitorSchema.index({ qrTokenHash: 1 }, { unique: true, sparse: true });
visitorSchema.index({ parkingSlot: 1 });

export default mongoose.model('Visitor', visitorSchema);
