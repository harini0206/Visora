import ParkingSlot from '../models/ParkingSlot.js';
import Visitor from '../models/Visitor.js';

export async function syncParkingForVisitor(visitorId, { forceRelease = false } = {}) {
  const visitor = await Visitor.findById(visitorId).select(
    'status parkingSlot checkedInAt checkedOutAt',
  );
  if (!visitor) {
    const orphanedSlot = await ParkingSlot.findOne({
      'currentAssignment.visitor': visitorId,
    }).select('currentAssignment');
    if (orphanedSlot?.currentAssignment) {
      const assignmentId = orphanedSlot.currentAssignment._id;
      await ParkingSlot.updateOne(
        {
          _id: orphanedSlot._id,
          'currentAssignment._id': assignmentId,
        },
        {
          $set: {
            currentAssignment: null,
            'assignmentHistory.$[assignment].status': 'released',
            'assignmentHistory.$[assignment].releasedAt': new Date(),
          },
        },
        { arrayFilters: [{ 'assignment._id': assignmentId }] },
      );
    }
    return;
  }
  if (!visitor.parkingSlot) return;

  const slot = await ParkingSlot.findOne({
    _id: visitor.parkingSlot,
    'currentAssignment.visitor': visitor._id,
  }).select('currentAssignment');
  if (!slot?.currentAssignment) return;

  const assignmentId = slot.currentAssignment._id;
  if (visitor.status === 'checked-in' && !forceRelease) {
    const checkedInAt = visitor.checkedInAt || new Date();
    await ParkingSlot.updateOne(
      { _id: slot._id, 'currentAssignment._id': assignmentId },
      {
        $set: {
          'currentAssignment.status': 'occupied',
          'currentAssignment.checkedInAt': checkedInAt,
          'assignmentHistory.$[assignment].status': 'occupied',
          'assignmentHistory.$[assignment].checkedInAt': checkedInAt,
        },
      },
      { arrayFilters: [{ 'assignment._id': assignmentId }] },
    );
    return;
  }

  if (forceRelease || ['checked-out', 'rejected'].includes(visitor.status)) {
    const releasedAt = visitor.checkedOutAt || new Date();
    await ParkingSlot.updateOne(
      {
        _id: slot._id,
        'currentAssignment._id': assignmentId,
        'currentAssignment.visitor': visitor._id,
      },
      {
        $set: {
          currentAssignment: null,
          'assignmentHistory.$[assignment].status': 'released',
          'assignmentHistory.$[assignment].releasedAt': releasedAt,
        },
      },
      { arrayFilters: [{ 'assignment._id': assignmentId }] },
    );
    await Visitor.updateOne(
      { _id: visitor._id, parkingSlot: slot._id },
      { $set: { parkingSlot: null } },
    );
  }
}
