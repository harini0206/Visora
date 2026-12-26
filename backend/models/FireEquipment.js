import mongoose from 'mongoose';

export const fireEquipmentTypes = [
  'extinguisher_abc',
  'extinguisher_co2',
  'extinguisher_foam',
  'extinguisher_water',
  'hydrant',
  'hose_reel',
  'smoke_detector',
  'alarm_panel',
  'sprinkler',
  'emergency_exit_light',
  'other',
];

export const fireSafetyStatuses = [
  'operational',
  'needs_maintenance',
  'out_of_service',
  'expired',
];

export const inspectionResults = ['passed', 'needs_attention', 'failed'];

const inspectionEntrySchema = new mongoose.Schema({
  result: { type: String, enum: inspectionResults, required: true },
  pressureStatus: {
    type: String,
    enum: ['normal', 'low', 'overcharged', 'not_applicable'],
    default: 'normal',
  },
  sealIntact: { type: Boolean, default: true },
  accessible: { type: Boolean, default: true },
  notes: { type: String, trim: true, maxlength: 1000, default: '' },
  nextInspectionDue: { type: Date, required: true },
  inspectorId: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true,
  },
  inspectorName: { type: String, required: true, maxlength: 80 },
  inspectorRole: {
    type: String,
    enum: ['admin', 'security'],
    required: true,
  },
  inspectedAt: { type: Date, required: true, default: Date.now },
});

const fireEquipmentSchema = new mongoose.Schema(
  {
    assetCode: {
      type: String,
      required: true,
      unique: true,
      uppercase: true,
      trim: true,
      minlength: 2,
      maxlength: 32,
    },
    name: {
      type: String,
      required: true,
      trim: true,
      minlength: 2,
      maxlength: 120,
    },
    type: { type: String, enum: fireEquipmentTypes, required: true },
    capacity: { type: String, trim: true, maxlength: 40, default: '' },
    manufacturer: { type: String, trim: true, maxlength: 80, default: '' },
    modelNumber: { type: String, trim: true, maxlength: 80, default: '' },
    serialNumber: { type: String, trim: true, maxlength: 80, default: '' },
    building: { type: String, trim: true, maxlength: 60, default: '' },
    floor: { type: String, trim: true, maxlength: 30, default: '' },
    zone: { type: String, trim: true, maxlength: 60, default: 'General' },
    location: {
      type: String,
      required: true,
      trim: true,
      minlength: 2,
      maxlength: 160,
    },
    status: {
      type: String,
      enum: fireSafetyStatuses,
      required: true,
      default: 'operational',
    },
    installedAt: { type: Date, required: true },
    expiryDate: { type: Date, default: null },
    inspectionFrequencyDays: {
      type: Number,
      default: 90,
      min: 7,
      max: 1095,
    },
    lastInspectedAt: { type: Date, default: null },
    nextInspectionDue: { type: Date, required: true },
    notes: { type: String, trim: true, maxlength: 1000, default: '' },
    inspections: { type: [inspectionEntrySchema], default: [] },
    createdBy: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    createdByName: { type: String, required: true, maxlength: 80 },
  },
  { timestamps: true },
);

fireEquipmentSchema.index({ status: 1, nextInspectionDue: 1 });
fireEquipmentSchema.index({ expiryDate: 1 });
fireEquipmentSchema.index({ zone: 1, type: 1 });

export default mongoose.model('FireEquipment', fireEquipmentSchema);
