enum FireEquipmentType {
  extinguisherAbc('extinguisher_abc', 'ABC Extinguisher'),
  extinguisherCo2('extinguisher_co2', 'CO2 Extinguisher'),
  extinguisherFoam('extinguisher_foam', 'Foam Extinguisher'),
  extinguisherWater('extinguisher_water', 'Water Extinguisher'),
  hydrant('hydrant', 'Fire Hydrant'),
  hoseReel('hose_reel', 'Hose Reel'),
  smokeDetector('smoke_detector', 'Smoke Detector'),
  alarmPanel('alarm_panel', 'Alarm Panel'),
  sprinkler('sprinkler', 'Sprinkler'),
  emergencyExitLight('emergency_exit_light', 'Exit Light'),
  other('other', 'Other Equipment');

  const FireEquipmentType(this.value, this.label);

  final String value;
  final String label;

  static FireEquipmentType parse(Object? value) {
    return FireEquipmentType.values.firstWhere(
      (FireEquipmentType item) => item.value == value,
      orElse: () => FireEquipmentType.other,
    );
  }
}

enum FireSafetyStatus {
  operational('operational', 'Operational'),
  needsMaintenance('needs_maintenance', 'Needs maintenance'),
  outOfService('out_of_service', 'Out of service'),
  expired('expired', 'Expired');

  const FireSafetyStatus(this.value, this.label);

  final String value;
  final String label;

  static FireSafetyStatus parse(Object? value) {
    return FireSafetyStatus.values.firstWhere(
      (FireSafetyStatus item) => item.value == value,
      orElse: () => FireSafetyStatus.operational,
    );
  }
}

enum InspectionResult {
  passed('passed', 'Passed'),
  needsAttention('needs_attention', 'Needs attention'),
  failed('failed', 'Failed');

  const InspectionResult(this.value, this.label);

  final String value;
  final String label;

  static InspectionResult parse(Object? value) {
    return InspectionResult.values.firstWhere(
      (InspectionResult item) => item.value == value,
      orElse: () => InspectionResult.passed,
    );
  }
}

class FireInspectionRecord {
  const FireInspectionRecord({
    required this.id,
    required this.result,
    required this.pressureStatus,
    required this.sealIntact,
    required this.accessible,
    required this.notes,
    required this.nextInspectionDue,
    required this.inspectorName,
    required this.inspectorRole,
    required this.inspectedAt,
    this.equipmentId = '',
    this.assetCode = '',
    this.equipmentName = '',
    this.location = '',
  });

  final String id;
  final String equipmentId;
  final String assetCode;
  final String equipmentName;
  final String location;
  final InspectionResult result;
  final String pressureStatus;
  final bool sealIntact;
  final bool accessible;
  final String notes;
  final DateTime nextInspectionDue;
  final String inspectorName;
  final String inspectorRole;
  final DateTime inspectedAt;

  factory FireInspectionRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid inspection record.');
    }
    return FireInspectionRecord(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      equipmentId: value['equipmentId'] as String? ?? '',
      assetCode: value['assetCode'] as String? ?? '',
      equipmentName: value['equipmentName'] as String? ?? '',
      location: value['location'] as String? ?? '',
      result: InspectionResult.parse(value['result']),
      pressureStatus: value['pressureStatus'] as String? ?? 'normal',
      sealIntact: value['sealIntact'] as bool? ?? true,
      accessible: value['accessible'] as bool? ?? true,
      notes: value['notes'] as String? ?? '',
      nextInspectionDue:
          DateTime.tryParse(value['nextInspectionDue'] as String? ?? '') ??
              DateTime.now(),
      inspectorName: value['inspectorName'] as String? ?? 'Staff',
      inspectorRole: value['inspectorRole'] as String? ?? '',
      inspectedAt: DateTime.tryParse(value['inspectedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class FireEquipment {
  const FireEquipment({
    required this.id,
    required this.assetCode,
    required this.name,
    required this.type,
    required this.location,
    required this.status,
    required this.effectiveStatus,
    required this.installedAt,
    required this.nextInspectionDue,
    this.capacity = '',
    this.manufacturer = '',
    this.modelNumber = '',
    this.serialNumber = '',
    this.building = '',
    this.floor = '',
    this.zone = 'General',
    this.expiryDate,
    this.inspectionFrequencyDays = 90,
    this.lastInspectedAt,
    this.notes = '',
    this.expired = false,
    this.expiringSoon = false,
    this.inspectionOverdue = false,
    this.inspectionDueSoon = false,
    this.hasAlert = false,
    this.inspectionCount = 0,
    this.inspections = const <FireInspectionRecord>[],
  });

  final String id;
  final String assetCode;
  final String name;
  final FireEquipmentType type;
  final String capacity;
  final String manufacturer;
  final String modelNumber;
  final String serialNumber;
  final String building;
  final String floor;
  final String zone;
  final String location;
  final FireSafetyStatus status;
  final FireSafetyStatus effectiveStatus;
  final DateTime installedAt;
  final DateTime? expiryDate;
  final int inspectionFrequencyDays;
  final DateTime? lastInspectedAt;
  final DateTime nextInspectionDue;
  final String notes;
  final bool expired;
  final bool expiringSoon;
  final bool inspectionOverdue;
  final bool inspectionDueSoon;
  final bool hasAlert;
  final int inspectionCount;
  final List<FireInspectionRecord> inspections;

  List<String> get alertLabels => <String>[
        if (expired) 'Expired',
        if (!expired && expiringSoon) 'Expiring soon',
        if (inspectionOverdue) 'Inspection overdue',
        if (!inspectionOverdue && inspectionDueSoon) 'Inspection due soon',
      ];

  factory FireEquipment.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid fire equipment.');
    }
    final Object? id = value['id'] ?? value['_id'];
    final DateTime? installedAt =
        DateTime.tryParse(value['installedAt'] as String? ?? '');
    final DateTime? nextDue =
        DateTime.tryParse(value['nextInspectionDue'] as String? ?? '');
    if (id is! String ||
        value['assetCode'] is! String ||
        value['name'] is! String ||
        value['location'] is! String ||
        installedAt == null ||
        nextDue == null) {
      throw const FormatException('Fire equipment data is incomplete.');
    }
    final Object? rawInspections = value['inspections'];
    final List<FireInspectionRecord> inspections =
        rawInspections is List<dynamic>
            ? rawInspections
                .map(FireInspectionRecord.fromJson)
                .toList(growable: false)
            : const <FireInspectionRecord>[];

    return FireEquipment(
      id: id,
      assetCode: value['assetCode'] as String,
      name: value['name'] as String,
      type: FireEquipmentType.parse(value['type']),
      capacity: value['capacity'] as String? ?? '',
      manufacturer: value['manufacturer'] as String? ?? '',
      modelNumber: value['modelNumber'] as String? ?? '',
      serialNumber: value['serialNumber'] as String? ?? '',
      building: value['building'] as String? ?? '',
      floor: value['floor'] as String? ?? '',
      zone: value['zone'] as String? ?? 'General',
      location: value['location'] as String,
      status: FireSafetyStatus.parse(value['status']),
      effectiveStatus:
          FireSafetyStatus.parse(value['effectiveStatus'] ?? value['status']),
      installedAt: installedAt,
      expiryDate: DateTime.tryParse(value['expiryDate'] as String? ?? ''),
      inspectionFrequencyDays:
          (value['inspectionFrequencyDays'] as num?)?.toInt() ?? 90,
      lastInspectedAt:
          DateTime.tryParse(value['lastInspectedAt'] as String? ?? ''),
      nextInspectionDue: nextDue,
      notes: value['notes'] as String? ?? '',
      expired: value['expired'] as bool? ?? false,
      expiringSoon: value['expiringSoon'] as bool? ?? false,
      inspectionOverdue: value['inspectionOverdue'] as bool? ?? false,
      inspectionDueSoon: value['inspectionDueSoon'] as bool? ?? false,
      hasAlert: value['hasAlert'] as bool? ?? false,
      inspectionCount:
          (value['inspectionCount'] as num?)?.toInt() ?? inspections.length,
      inspections: inspections,
    );
  }
}

class FireSafetySummary {
  const FireSafetySummary({
    required this.total,
    required this.operational,
    required this.needsMaintenance,
    required this.outOfService,
    required this.expired,
    required this.expiringSoon,
    required this.inspectionOverdue,
    required this.inspectionDueSoon,
    required this.alertsTotal,
  });

  final int total;
  final int operational;
  final int needsMaintenance;
  final int outOfService;
  final int expired;
  final int expiringSoon;
  final int inspectionOverdue;
  final int inspectionDueSoon;
  final int alertsTotal;

  static const FireSafetySummary empty = FireSafetySummary(
    total: 0,
    operational: 0,
    needsMaintenance: 0,
    outOfService: 0,
    expired: 0,
    expiringSoon: 0,
    inspectionOverdue: 0,
    inspectionDueSoon: 0,
    alertsTotal: 0,
  );

  factory FireSafetySummary.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid fire safety summary.');
    }
    return FireSafetySummary(
      total: (value['total'] as num?)?.toInt() ?? 0,
      operational: (value['operational'] as num?)?.toInt() ?? 0,
      needsMaintenance: (value['needsMaintenance'] as num?)?.toInt() ?? 0,
      outOfService: (value['outOfService'] as num?)?.toInt() ?? 0,
      expired: (value['expired'] as num?)?.toInt() ?? 0,
      expiringSoon: (value['expiringSoon'] as num?)?.toInt() ?? 0,
      inspectionOverdue: (value['inspectionOverdue'] as num?)?.toInt() ?? 0,
      inspectionDueSoon: (value['inspectionDueSoon'] as num?)?.toInt() ?? 0,
      alertsTotal: (value['alertsTotal'] as num?)?.toInt() ?? 0,
    );
  }
}
