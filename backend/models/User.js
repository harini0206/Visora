import mongoose from 'mongoose';
import bcrypt from 'bcryptjs';

const userSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 80 },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    password: { type: String, required: true, minlength: 8, select: false },
    role: { type: String, enum: ['admin', 'resident', 'security'], default: 'resident' },
    phone: { type: String, trim: true, default: '' },
    unit: { type: String, trim: true, default: '' },
    avatar: { type: String, default: '' },
  },
  {
    timestamps: true,
    toJSON: { transform: (_doc, ret) => { delete ret.password; delete ret.__v; return ret; } },
  },
);

userSchema.pre('save', async function hashPassword() {
  if (this.isModified('password')) this.password = await bcrypt.hash(this.password, 12);
});

userSchema.methods.comparePassword = function comparePassword(password) {
  return bcrypt.compare(password, this.password);
};

export default mongoose.model('User', userSchema);
