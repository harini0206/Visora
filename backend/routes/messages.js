import { Router } from 'express';
import Message from '../models/Message.js';
import User from '../models/User.js';

const router = Router();
router.get('/', async (req, res) => {
  const messages = await Message.find({ $or: [{ sender: req.user._id }, { recipient: req.user._id }] })
    .populate('sender', 'name role').populate('recipient', 'name role').sort({ createdAt: 1 }).limit(300);
  await Message.updateMany({ recipient: req.user._id, readAt: null }, { readAt: new Date() });
  const contacts = await User.find({ _id: { $ne: req.user._id } }).select('name role unit avatar').sort({ name: 1 });
  return res.json({ messages, contacts });
});

router.post('/', async (req, res) => {
  const { recipient, body } = req.body;
  if (!recipient || !body?.trim()) return res.status(400).json({ message: 'Choose a recipient and enter a message.' });
  if (body.length > 1000) return res.status(400).json({ message: 'Messages cannot be longer than 1,000 characters.' });
  const target = await User.findById(recipient);
  if (!target) return res.status(404).json({ message: 'Recipient not found.' });
  const message = await Message.create({ sender: req.user._id, recipient: target._id, body });
  await message.populate('sender recipient', 'name role');
  return res.status(201).json({ message });
});

export default router;
