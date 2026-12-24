import mongoose from 'mongoose';

const assignmentSchema = new mongoose.Schema({
  visitor: { type: mongoose.Schema.Types.ObjectId, ref: 'Visitor', required: true },
  resident: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  visitorName: { type: String, required: true, maxlength: 80 },
  residentName: { type: String, required: true, maxlength: 80 },
  unit: { type: String, required: true, maxlength: 30 },
  slotNumber: { type: String, required: true, maxlength: 20 },
  vehicleRegistration: { type: String, required: true, uppercase: true, maxlength: 20 },
  vehicleType: { type: String, required: true, maxlength: 24 },
  vehicleModel: { type: String, default: '', maxlength: 60 },
  assignedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  assignedAt: { type: Date, required: true },
  checkedInAt: { type: Date, default: null },
  releasedAt: { type: Date, default: null },
  status: { type: String, enum: ['reserved', 'occupied', 'released'], required: true },
});

const parkingSlotSchema = new mongoose.Schema(
  {
    slotNumber: { type: String, required: true, trim: true, uppercase: true, maxlength: 20 },
    active: { type: Boolean, default: true },
    currentAssignment: { type: assignmentSchema, default: null },
    assignmentHistory: { type: [assignmentSchema], default: [] },
  },
  { timestamps: true },
);

parkingSlotSchema.index({ slotNumber: 1 }, { unique: true });
parkingSlotSchema.index(
  { 'currentAssignment.visitor': 1 },
  {
    unique: true,
    partialFilterExpression: { 'currentAssignment.visitor': { $exists: true } },
  },
);

export default mongoose.model('ParkingSlot', parkingSlotSchema);
