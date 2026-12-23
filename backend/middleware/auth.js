import jwt from 'jsonwebtoken';
import User from '../models/User.js';

export async function requireAuth(req, res, next) {
  const token = req.headers.authorization?.replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ message: 'Please sign in to continue.' });
  let payload;
  try {
    payload = jwt.verify(token, process.env.JWT_SECRET);
  } catch {
    return res.status(401).json({ message: 'Your session has expired. Please sign in again.' });
  }
  if (typeof payload === 'string' || !payload.sub) {
    return res.status(401).json({ message: 'Your session is invalid. Please sign in again.' });
  }
  const user = await User.findById(payload.sub).select('-password');
  if (!user) return res.status(401).json({ message: 'Your account is no longer available.' });
  req.user = user;
  return next();
}

export function allowRoles(...roles) {
  return (req, res, next) => {
    if (!roles.includes(req.user.role)) return res.status(403).json({ message: 'You do not have permission to do that.' });
    return next();
  };
}
