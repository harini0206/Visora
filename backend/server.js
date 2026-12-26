import 'express-async-errors';
import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import mongoose from 'mongoose';
import authRoutes from './routes/auth.js';
import visitorRoutes from './routes/visitors.js';
import dashboardRoutes from './routes/dashboard.js';
import userRoutes from './routes/users.js';
import messageRoutes from './routes/messages.js';
import supportRequestRoutes from './routes/supportRequests.js';
import notificationRoutes from './routes/notifications.js';
import parkingRoutes from './routes/parking.js';
import incidentRoutes from './routes/incidents.js';
import visitorSecurityRoutes from './routes/visitorSecurity.js';
import patrolRoutes from './routes/patrols.js';
import emergencyAlertRoutes from './routes/emergencyAlerts.js';
import fireSafetyRoutes from './routes/fireSafety.js';
import complaintRoutes from './routes/complaints.js';
import {
  startIncidentNotificationRetryJob,
  startVisitorArrivalReminderJob,
} from './services/visitor_notifications.js';
import { requireAuth } from './middleware/auth.js';

const app = express();
const port = Number(process.env.PORT) || 5000;

if (!process.env.JWT_SECRET) throw new Error('JWT_SECRET is required. Copy .env.example to .env and set a secret.');
const clientOrigins = (process.env.CLIENT_URL || 'http://localhost:5173')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean);
app.use(cors({ origin: clientOrigins }));
app.use(express.json({ limit: '5mb' }));
app.get('/api/health', (_req, res) => res.json({ status: 'ok', service: 'visora-api' }));
app.use('/api/auth', authRoutes);
app.use('/api/visitors', requireAuth, visitorRoutes);
app.use('/api/dashboard', requireAuth, dashboardRoutes);
app.use('/api/users', requireAuth, userRoutes);
app.use('/api/messages', requireAuth, messageRoutes);
app.use('/api/support-requests', requireAuth, supportRequestRoutes);
app.use('/api/notifications', requireAuth, notificationRoutes);
app.use('/api/parking', requireAuth, parkingRoutes);
app.use('/api/incidents', requireAuth, incidentRoutes);
app.use('/api/visitor-security', requireAuth, visitorSecurityRoutes);
app.use('/api/patrols', requireAuth, patrolRoutes);
app.use('/api/emergency-alerts', requireAuth, emergencyAlertRoutes);
app.use('/api/fire-safety', requireAuth, fireSafetyRoutes);
app.use('/api/complaints', requireAuth, complaintRoutes);
app.use((req, res) => res.status(404).json({ message: `Route ${req.method} ${req.path} was not found.` }));
app.use((error, _req, res, _next) => {
  console.error(error);
  if (error.name === 'ValidationError') return res.status(400).json({ message: error.message });
  if (error.name === 'CastError') return res.status(400).json({ message: 'Invalid record identifier.' });
  return res.status(500).json({ message: 'An unexpected server error occurred.' });
});

await mongoose.connect(process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017/visora');
startVisitorArrivalReminderJob();
startIncidentNotificationRetryJob();
app.listen(port, () => console.log(`Visora API listening on http://localhost:${port}`));
