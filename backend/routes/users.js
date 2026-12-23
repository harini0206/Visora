import { Router } from 'express';
import User from '../models/User.js';
import { allowRoles } from '../middleware/auth.js';

const router = Router();
router.get('/', allowRoles('admin', 'security'), async (req, res) => {
  const query = req.user.role === 'security' ? { role: 'resident' } : {};
  const users = await User.find(query).select('-password').sort({ role: 1, name: 1 });
  return res.json({ users });
});

router.patch('/:id/role', allowRoles('admin'), async (req, res) => {
  if (req.params.id === req.user.id) return res.status(400).json({ message: 'You cannot change your own role.' });
  const { role } = req.body;
  if (!['admin', 'resident', 'security'].includes(role)) return res.status(400).json({ message: 'Select a valid role.' });
  const user = await User.findByIdAndUpdate(req.params.id, { role }, { new: true, runValidators: true }).select('-password');
  if (!user) return res.status(404).json({ message: 'User not found.' });
  return res.json({ user });
});

router.delete('/:id', allowRoles('admin'), async (req, res) => {
  if (req.params.id === req.user.id) return res.status(400).json({ message: 'You cannot remove your own account.' });
  const user = await User.findByIdAndDelete(req.params.id);
  if (!user) return res.status(404).json({ message: 'User not found.' });
  return res.json({ message: 'User account removed.' });
});

export default router;
