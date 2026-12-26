enum EmergencyType {
  medical('medical', 'Medical emergency'),
  fire('fire', 'Fire emergency'),
  securityThreat('security_threat', 'Security threat'),
  suspiciousActivity('suspicious_activity', 'Suspicious activity'),
  accident('accident', 'Accident'),
  powerHazard('power_hazard', 'Power / utility hazard'),
  other('other', 'Other emergency');

  const EmergencyType(this.value, this.label);

  final String value;
  final String label;

  static EmergencyType parse(Object? value) {
    return EmergencyType.values.firstWhere(
      (EmergencyType item) => item.value == value,
      orElse: () => EmergencyType.other,
    );
  }
}

enum EmergencyStatus {
  active('active', 'Active SOS'),
  acknowledged('acknowledged', 'Acknowledged'),
  responding('responding', 'Responding'),
  resolved('resolved', 'Resolved'),
  falseAlarm('false_alarm', 'False alarm');

  const EmergencyStatus(this.value, this.label);

  final String value;
  final String label;

  bool get isOpen =>
      this == EmergencyStatus.active ||
      this == EmergencyStatus.acknowledged ||
      this == EmergencyStatus.responding;

  static EmergencyStatus parse(Object? value) {
    return EmergencyStatus.values.firstWhere(
      (EmergencyStatus item) => item.value == value,
      orElse: () => EmergencyStatus.active,
    );
  }
}

class EmergencyLocationPing {
  const EmergencyLocationPing({
    required this.id,
    required this.label,
    required this.recordedAt,
    required this.recordedByName,
    this.latitude,
    this.longitude,
    this.accuracyMeters,
  });

  final String id;
  final String label;
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final DateTime recordedAt;
  final String recordedByName;

  bool get hasCoordinates => latitude != null && longitude != null;

  String get coordinatesLabel => hasCoordinates
      ? '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}'
      : '';

  factory EmergencyLocationPing.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid emergency location.');
    }
    return EmergencyLocationPing(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      label: value['label'] as String? ?? 'Unknown location',
      latitude: (value['latitude'] as num?)?.toDouble(),
      longitude: (value['longitude'] as num?)?.toDouble(),
      accuracyMeters: (value['accuracyMeters'] as num?)?.toDouble(),
      recordedAt: DateTime.tryParse(value['recordedAt'] as String? ?? '') ??
          DateTime.now(),
      recordedByName: value['recordedByName'] as String? ?? 'User',
    );
  }
}

class EmergencyAlertHistoryEntry {
  const EmergencyAlertHistoryEntry({
    required this.id,
    required this.action,
    required this.status,
    required this.note,
    required this.actorName,
    required this.actorRole,
    required this.createdAt,
  });

  final String id;
  final String action;
  final EmergencyStatus status;
  final String note;
  final String actorName;
  final String actorRole;
  final DateTime createdAt;

  factory EmergencyAlertHistoryEntry.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid emergency history entry.');
    }
    return EmergencyAlertHistoryEntry(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      action: value['action'] as String? ?? 'updated',
      status: EmergencyStatus.parse(value['status']),
      note: value['note'] as String? ?? '',
      actorName: value['actorName'] as String? ?? 'User',
      actorRole: value['actorRole'] as String? ?? '',
      createdAt: DateTime.tryParse(value['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class EmergencyAlert {
  const EmergencyAlert({
    required this.id,
    required this.reference,
    required this.type,
    required this.severity,
    required this.status,
    required this.message,
    required this.triggeredById,
    required this.triggeredByName,
    required this.triggeredByRole,
    required this.currentLocation,
    required this.createdAt,
    this.triggeredByUnit = '',
    this.triggeredByPhone = '',
    this.locationHistory = const <EmergencyLocationPing>[],
    this.assignedResponderId,
    this.assignedResponderName,
    this.acknowledgedAt,
    this.resolvedAt,
    this.notificationsSentCount = 0,
    this.history = const <EmergencyAlertHistoryEntry>[],
  });

  final String id;
  final String reference;
  final EmergencyType type;
  final String severity;
  final EmergencyStatus status;
  final String message;
  final String triggeredById;
  final String triggeredByName;
  final String triggeredByRole;
  final String triggeredByUnit;
  final String triggeredByPhone;
  final EmergencyLocationPing currentLocation;
  final List<EmergencyLocationPing> locationHistory;
  final String? assignedResponderId;
  final String? assignedResponderName;
  final DateTime? acknowledgedAt;
  final DateTime? resolvedAt;
  final int notificationsSentCount;
  final DateTime createdAt;
  final List<EmergencyAlertHistoryEntry> history;

  bool get isOpen => status.isOpen;
  bool get isCritical => severity == 'critical';

  factory EmergencyAlert.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid emergency alert.');
    }
    final Object? id = value['id'] ?? value['_id'];
    final DateTime? createdAt =
        DateTime.tryParse(value['createdAt'] as String? ?? '');
    if (id is! String || value['reference'] is! String || createdAt == null) {
      throw const FormatException('Emergency alert data is incomplete.');
    }
    final Object? rawLocations = value['locationHistory'];
    final Object? rawHistory = value['history'];
    return EmergencyAlert(
      id: id,
      reference: value['reference'] as String,
      type: EmergencyType.parse(value['type']),
      severity: value['severity'] as String? ?? 'high',
      status: EmergencyStatus.parse(value['status']),
      message: value['message'] as String? ?? '',
      triggeredById: value['triggeredById'] as String? ?? '',
      triggeredByName: value['triggeredByName'] as String? ?? 'Resident',
      triggeredByRole: value['triggeredByRole'] as String? ?? '',
      triggeredByUnit: value['triggeredByUnit'] as String? ?? '',
      triggeredByPhone: value['triggeredByPhone'] as String? ?? '',
      currentLocation: EmergencyLocationPing.fromJson(value['currentLocation']),
      locationHistory: rawLocations is List<dynamic>
          ? rawLocations
              .map(EmergencyLocationPing.fromJson)
              .toList(growable: false)
          : const <EmergencyLocationPing>[],
      assignedResponderId: value['assignedResponderId'] as String?,
      assignedResponderName: value['assignedResponderName'] as String?,
      acknowledgedAt:
          DateTime.tryParse(value['acknowledgedAt'] as String? ?? ''),
      resolvedAt: DateTime.tryParse(value['resolvedAt'] as String? ?? ''),
      notificationsSentCount:
          (value['notificationsSentCount'] as num?)?.toInt() ?? 0,
      createdAt: createdAt,
      history: rawHistory is List<dynamic>
          ? rawHistory
              .map(EmergencyAlertHistoryEntry.fromJson)
              .toList(growable: false)
          : const <EmergencyAlertHistoryEntry>[],
    );
  }
}

class EmergencyAlertSummary {
  const EmergencyAlertSummary({
    required this.active,
    required this.acknowledged,
    required this.responding,
    required this.resolved,
    required this.falseAlarm,
    required this.criticalActive,
    required this.total,
  });

  final int active;
  final int acknowledged;
  final int responding;
  final int resolved;
  final int falseAlarm;
  final int criticalActive;
  final int total;

  int get openTotal => active + acknowledged + responding;

  static const EmergencyAlertSummary empty = EmergencyAlertSummary(
    active: 0,
    acknowledged: 0,
    responding: 0,
    resolved: 0,
    falseAlarm: 0,
    criticalActive: 0,
    total: 0,
  );

  factory EmergencyAlertSummary.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid emergency summary.');
    }
    return EmergencyAlertSummary(
      active: (value['active'] as num?)?.toInt() ?? 0,
      acknowledged: (value['acknowledged'] as num?)?.toInt() ?? 0,
      responding: (value['responding'] as num?)?.toInt() ?? 0,
      resolved: (value['resolved'] as num?)?.toInt() ?? 0,
      falseAlarm: (value['falseAlarm'] as num?)?.toInt() ?? 0,
      criticalActive: (value['criticalActive'] as num?)?.toInt() ?? 0,
      total: (value['total'] as num?)?.toInt() ?? 0,
    );
  }
}
