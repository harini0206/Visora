import 'package:flutter_test/flutter_test.dart';
import 'package:visora/models/parking_management.dart';

void main() {
  group('ParkingSlot', () {
    test('parses an available slot without exposing an assignment', () {
      final ParkingSlot slot = ParkingSlot.fromJson(<String, dynamic>{
        'id': 'slot-1',
        'slotNumber': 'A-12',
        'active': true,
        'status': 'available',
      });

      expect(slot.status, ParkingSlotStatus.available);
      expect(slot.assignment, isNull);
    });

    test('parses an assigned slot and its vehicle details', () {
      final ParkingSlot slot = ParkingSlot.fromJson(<String, dynamic>{
        'id': 'slot-2',
        'slotNumber': 'B-03',
        'active': true,
        'status': 'occupied',
        'assignment': <String, dynamic>{
          'visitorId': 'visitor-1',
          'visitorName': 'Visitor One',
          'residentName': 'Resident One',
          'unit': '4B',
          'vehicleRegistration': 'AB12CD3456',
          'vehicleType': 'car',
          'vehicleModel': 'Hatchback',
          'assignedAt': '2026-12-24T09:00:00.000Z',
          'checkedInAt': '2026-12-24T09:15:00.000Z',
        },
      });

      expect(slot.status, ParkingSlotStatus.occupied);
      expect(slot.assignment?.vehicleRegistration, 'AB12CD3456');
      expect(slot.assignment?.checkedInAt, isNotNull);
    });

    test('rejects invalid slot statuses', () {
      expect(
        () => ParkingSlot.fromJson(<String, dynamic>{
          'id': 'slot-3',
          'slotNumber': 'C-01',
          'active': true,
          'status': 'unknown',
        }),
        throwsFormatException,
      );
    });
  });
}
