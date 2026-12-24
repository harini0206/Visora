enum ParkingSlotStatus {
  available,
  reserved,
  occupied,
  inactive;

  static ParkingSlotStatus parse(Object? value) {
    return switch (value) {
      'available' => ParkingSlotStatus.available,
      'reserved' => ParkingSlotStatus.reserved,
      'occupied' => ParkingSlotStatus.occupied,
      'inactive' => ParkingSlotStatus.inactive,
      _ => throw FormatException('Unknown parking slot status: $value'),
    };
  }

  String get label => switch (this) {
    ParkingSlotStatus.available => 'Available',
    ParkingSlotStatus.reserved => 'Reserved',
    ParkingSlotStatus.occupied => 'Occupied',
    ParkingSlotStatus.inactive => 'Inactive',
  };
}

class ParkingAssignmentSummary {
  const ParkingAssignmentSummary({
    required this.visitorId,
    required this.visitorName,
    required this.residentName,
    required this.unit,
    required this.vehicleRegistration,
    required this.vehicleType,
    required this.vehicleModel,
    required this.assignedAt,
    required this.checkedInAt,
  });

  final String visitorId;
  final String visitorName;
  final String residentName;
  final String unit;
  final String vehicleRegistration;
  final String vehicleType;
  final String vehicleModel;
  final DateTime assignedAt;
  final DateTime? checkedInAt;

  factory ParkingAssignmentSummary.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The parking assignment is invalid.');
    }
    final DateTime? assignedAt = _readDate(value['assignedAt']);
    final DateTime? checkedInAt = _readDate(value['checkedInAt']);
    if (value['visitorId'] is! String ||
        value['visitorName'] is! String ||
        value['residentName'] is! String ||
        value['unit'] is! String ||
        value['vehicleRegistration'] is! String ||
        value['vehicleType'] is! String ||
        value['vehicleModel'] is! String ||
        assignedAt == null ||
        (value['checkedInAt'] != null && checkedInAt == null)) {
      throw const FormatException('The parking assignment is incomplete.');
    }
    return ParkingAssignmentSummary(
      visitorId: value['visitorId'] as String,
      visitorName: value['visitorName'] as String,
      residentName: value['residentName'] as String,
      unit: value['unit'] as String,
      vehicleRegistration: value['vehicleRegistration'] as String,
      vehicleType: value['vehicleType'] as String,
      vehicleModel: value['vehicleModel'] as String,
      assignedAt: assignedAt,
      checkedInAt: checkedInAt,
    );
  }
}

class ParkingSlot {
  const ParkingSlot({
    required this.id,
    required this.slotNumber,
    required this.active,
    required this.status,
    required this.assignment,
  });

  final String id;
  final String slotNumber;
  final bool active;
  final ParkingSlotStatus status;
  final ParkingAssignmentSummary? assignment;

  factory ParkingSlot.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['slotNumber'] is! String ||
        value['active'] is! bool) {
      throw const FormatException('The server returned an invalid parking slot.');
    }
    return ParkingSlot(
      id: value['id'] as String,
      slotNumber: value['slotNumber'] as String,
      active: value['active'] as bool,
      status: ParkingSlotStatus.parse(value['status']),
      assignment: value['assignment'] == null
          ? null
          : ParkingAssignmentSummary.fromJson(value['assignment']),
    );
  }
}

class ParkingAssignmentRecord {
  const ParkingAssignmentRecord({
    required this.id,
    required this.visitorId,
    required this.slotNumber,
    required this.visitorName,
    required this.residentName,
    required this.unit,
    required this.vehicleRegistration,
    required this.vehicleType,
    required this.vehicleModel,
    required this.assignedAt,
    required this.checkedInAt,
    required this.releasedAt,
    required this.status,
  });

  final String id;
  final String visitorId;
  final String slotNumber;
  final String visitorName;
  final String residentName;
  final String unit;
  final String vehicleRegistration;
  final String vehicleType;
  final String vehicleModel;
  final DateTime assignedAt;
  final DateTime? checkedInAt;
  final DateTime? releasedAt;
  final String status;

  factory ParkingAssignmentRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The parking history record is invalid.');
    }
    final DateTime? assignedAt = _readDate(value['assignedAt']);
    final DateTime? checkedInAt = _readDate(value['checkedInAt']);
    final DateTime? releasedAt = _readDate(value['releasedAt']);
    if (value['id'] is! String ||
        value['visitorId'] is! String ||
        value['slotNumber'] is! String ||
        value['visitorName'] is! String ||
        value['residentName'] is! String ||
        value['unit'] is! String ||
        value['vehicleRegistration'] is! String ||
        value['vehicleType'] is! String ||
        value['vehicleModel'] is! String ||
        value['status'] is! String ||
        !<String>{'reserved', 'occupied', 'released'}.contains(value['status']) ||
        assignedAt == null ||
        (value['checkedInAt'] != null && checkedInAt == null) ||
        (value['releasedAt'] != null && releasedAt == null)) {
      throw const FormatException('The parking history record is incomplete.');
    }
    return ParkingAssignmentRecord(
      id: value['id'] as String,
      visitorId: value['visitorId'] as String,
      slotNumber: value['slotNumber'] as String,
      visitorName: value['visitorName'] as String,
      residentName: value['residentName'] as String,
      unit: value['unit'] as String,
      vehicleRegistration: value['vehicleRegistration'] as String,
      vehicleType: value['vehicleType'] as String,
      vehicleModel: value['vehicleModel'] as String,
      assignedAt: assignedAt,
      checkedInAt: checkedInAt,
      releasedAt: releasedAt,
      status: value['status'] as String,
    );
  }
}

class AssignableVisitor {
  const AssignableVisitor({
    required this.id,
    required this.name,
    required this.residentName,
    required this.unit,
    required this.scheduledAt,
    required this.vehicleRegistration,
    required this.vehicleType,
    required this.vehicleModel,
  });

  final String id;
  final String name;
  final String residentName;
  final String unit;
  final DateTime scheduledAt;
  final String vehicleRegistration;
  final String vehicleType;
  final String vehicleModel;

  factory AssignableVisitor.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['name'] is! String ||
        value['residentName'] is! String ||
        value['unit'] is! String ||
        value['vehicleRegistration'] is! String ||
        value['vehicleType'] is! String ||
        value['vehicleModel'] is! String) {
      throw const FormatException('The approved visitor list is incomplete.');
    }
    final DateTime? scheduledAt = _readDate(value['scheduledAt']);
    if (scheduledAt == null) {
      throw const FormatException('The approved visitor date is invalid.');
    }
    return AssignableVisitor(
      id: value['id'] as String,
      name: value['name'] as String,
      residentName: value['residentName'] as String,
      unit: value['unit'] as String,
      scheduledAt: scheduledAt,
      vehicleRegistration: value['vehicleRegistration'] as String,
      vehicleType: value['vehicleType'] as String,
      vehicleModel: value['vehicleModel'] as String,
    );
  }
}

DateTime? _readDate(Object? value) {
  if (value == null) return null;
  if (value is! String) return null;
  return DateTime.tryParse(value);
}
