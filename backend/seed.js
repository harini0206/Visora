import 'dotenv/config';
import mongoose from 'mongoose';
import User from './models/User.js';
import Visitor from './models/Visitor.js';

await mongoose.connect(process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017/visora');
const demoUsers = [
  { name: 'Olivia Bennett', email: 'admin@visora.app', password: 'Visora123!', role: 'admin', phone: '555 010 1010' },
  { name: 'Maya Patel', email: 'resident@visora.app', password: 'Visora123!', role: 'resident', phone: '555 010 2034', unit: 'A-204' },
  { name: 'Jordan Lee', email: 'security@visora.app', password: 'Visora123!', role: 'security', phone: '555 010 3091' },
  { name: 'Ethan Carter', email: 'resident2@visora.app', password: 'Visora123!', role: 'resident', phone: '555 010 4090', unit: 'B-108' },
];
for (const data of demoUsers) {
  const found = await User.findOne({ email: data.email });
  if (!found) await User.create(data);
}
const residents = await User.find({ role: 'resident' });
const security = await User.findOne({ role: 'security' });
if (await Visitor.countDocuments() === 0) {
  const now = new Date();
  const sample = [
    ['Marcus Johnson', '555 101 2201', 'Package delivery', 'A-204', 'approved', 8, 'BXR 4821'],
    ['Sofia Williams', '555 101 2202', 'Family visit', 'A-204', 'checked-in', 1, ''],
    ['Noah Thompson', '555 101 2203', 'Home maintenance', 'B-108', 'pending', 3, ''],
    ['Ava Martinez', '555 101 2204', 'Food delivery', 'A-204', 'checked-out', 5, 'JKT 1904'],
    ['Liam Anderson', '555 101 2205', 'Guest visit', 'B-108', 'approved', 0, ''],
    ['Isabella Davis', '555 101 2206', 'Courier', 'A-204', 'rejected', 2, ''],
    ['Lucas Brown', '555 101 2207', 'Plumbing service', 'B-108', 'checked-out', 6, 'PQR 7810'],
    ['Amelia Wilson', '555 101 2208', 'Family visit', 'A-204', 'approved', 0, ''],
  ];
  await Visitor.insertMany(sample.map(([name, phone, purpose, unit, status, daysAgo, vehicle], index) => {
    const resident = residents.find((person) => person.unit === unit) || residents[0];
    const scheduledAt = new Date(now);
    scheduledAt.setDate(now.getDate() - daysAgo);
    scheduledAt.setHours(9 + index, 15, 0, 0);
    return {
      name, phone, purpose, unit, status, vehicle, resident: resident._id, createdBy: security._id, scheduledAt,
      checkedInAt: status === 'checked-in' || status === 'checked-out' ? scheduledAt : null,
      checkedOutAt: status === 'checked-out' ? new Date(scheduledAt.getTime() + 60 * 60 * 1000) : null,
    };
  }));
}
console.log('Demo data is ready.');
console.log('Admin: admin@visora.app / Visora123!');
console.log('Resident: resident@visora.app / Visora123!');
console.log('Security: security@visora.app / Visora123!');
await mongoose.disconnect();
