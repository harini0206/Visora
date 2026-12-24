enum IncidentCategory {
  securityConcern('security_concern', 'Security concern'),
  unauthorizedVisitor('unauthorized_visitor', 'Unauthorized visitor'),
  medicalEmergency('medical_emergency', 'Medical emergency'),
  fireEmergency('fire_emergency', 'Fire emergency'),
  parkingIssue('parking_issue', 'Parking issue'),
  propertyDamage('property_damage', 'Property damage'),
  other('other', 'Other');

  const IncidentCategory(this.value, this.label);

  final String value;
  final String label;

  static IncidentCategory parse(Object? value) {
    return IncidentCategory.values.firstWhere(
      (IncidentCategory item) => item.value == value,
      orElse: () => throw FormatException('Unknown incident category: $value'),
    );
  }
}

enum IncidentStatus {
  reported('reported', 'Reported'),
  underReview('under_review', 'Under review'),
  inProgress('in_progress', 'In progress'),
  resolved('resolved', 'Resolved'),
  closed('closed', 'Closed');

  const IncidentStatus(this.value, this.label);

  final String value;
  final String label;

  static IncidentStatus parse(Object? value) {
    return IncidentStatus.values.firstWhere(
      (IncidentStatus item) => item.value == value,
      orElse: () => throw FormatException('Unknown incident status: $value'),
    );
  }

  List<IncidentStatus> get nextStatuses => switch (this) {
    IncidentStatus.reported => <IncidentStatus>[
      IncidentStatus.underReview,
      IncidentStatus.inProgress,
    ],
    IncidentStatus.underReview => <IncidentStatus>[
      IncidentStatus.inProgress,
      IncidentStatus.resolved,
    ],
    IncidentStatus.inProgress => <IncidentStatus>[IncidentStatus.resolved],
    IncidentStatus.resolved => <IncidentStatus>[IncidentStatus.closed],
    IncidentStatus.closed => <IncidentStatus>[],
  };
}

class IncidentReporter {
  const IncidentReporter({
    required this.id,
    required this.name,
    required this.role,
  });

  final String id;
  final String name;
  final String role;

  factory IncidentReporter.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['name'] is! String ||
        value['role'] is! String) {
      throw const FormatException('The incident reporter details are missing.');
    }
    return IncidentReporter(
      id: value['id'] as String,
      name: value['name'] as String,
      role: value['role'] as String,
    );
  }
}

class IncidentHistoryEntry {
  const IncidentHistoryEntry({
    required this.id,
    required this.status,
    required this.note,
    required this.changedByName,
    required this.changedByRole,
    required this.createdAt,
  });

  final String id;
  final IncidentStatus status;
  final String note;
  final String changedByName;
  final String changedByRole;
  final DateTime createdAt;

  factory IncidentHistoryEntry.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['note'] is! String ||
        value['changedByName'] is! String ||
        value['changedByRole'] is! String ||
        value['createdAt'] is! String) {
      throw const FormatException('The incident history is incomplete.');
    }
    final DateTime? createdAt = DateTime.tryParse(value['createdAt'] as String);
    if (createdAt == null) {
      throw const FormatException('The incident history date is invalid.');
    }
    return IncidentHistoryEntry(
      id: value['id'] as String,
      status: IncidentStatus.parse(value['status']),
      note: value['note'] as String,
      changedByName: value['changedByName'] as String,
      changedByRole: value['changedByRole'] as String,
      createdAt: createdAt,
    );
  }
}

class IncidentRecord {
  const IncidentRecord({
    required this.id,
    required this.reference,
    required this.title,
    required this.description,
    required this.category,
    required this.location,
    required this.reportedAt,
    required this.status,
    required this.reportedBy,
    required this.history,
    this.attachment,
  });

  final String id;
  final String reference;
  final String title;
  final String description;
  final IncidentCategory category;
  final String location;
  final DateTime reportedAt;
  final IncidentStatus status;
  final IncidentReporter reportedBy;
  final List<IncidentHistoryEntry> history;
  final String? attachment;

  factory IncidentRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['reference'] is! String ||
        value['title'] is! String ||
        value['description'] is! String ||
        value['location'] is! String ||
        value['reportedAt'] is! String ||
        value['history'] is! List<dynamic> ||
        (value['attachment'] != null && value['attachment'] is! String)) {
      throw const FormatException('The incident record is incomplete.');
    }
    final DateTime? reportedAt = DateTime.tryParse(value['reportedAt'] as String);
    if (reportedAt == null) {
      throw const FormatException('The incident report date is invalid.');
    }
    return IncidentRecord(
      id: value['id'] as String,
      reference: value['reference'] as String,
      title: value['title'] as String,
      description: value['description'] as String,
      category: IncidentCategory.parse(value['category']),
      location: value['location'] as String,
      reportedAt: reportedAt,
      status: IncidentStatus.parse(value['status']),
      reportedBy: IncidentReporter.fromJson(value['reportedBy']),
      history: (value['history'] as List<dynamic>)
          .map(IncidentHistoryEntry.fromJson)
          .toList(growable: false),
      attachment: value['attachment'] as String?,
    );
  }
}

class IncidentPage {
  const IncidentPage({
    required this.incidents,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });

  final List<IncidentRecord> incidents;
  final int page;
  final int limit;
  final int total;
  final int totalPages;

  factory IncidentPage.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['incidents'] is! List<dynamic> ||
        value['pagination'] is! Map<String, dynamic>) {
      throw const FormatException('The incident page is incomplete.');
    }
    final Map<String, dynamic> pagination =
        value['pagination'] as Map<String, dynamic>;
    int readCount(String key, {bool allowZero = false}) {
      final Object? count = pagination[key];
      if (count is! int || count < (allowZero ? 0 : 1)) {
        throw FormatException('The incident page is missing "$key".');
      }
      return count;
    }

    final int page = readCount('page');
    final int limit = readCount('limit');
    final int total = readCount('total', allowZero: true);
    final int totalPages = readCount('totalPages', allowZero: true);
    final int expectedTotalPages = total == 0 ? 0 : (total + limit - 1) ~/ limit;
    if (totalPages != expectedTotalPages) {
      throw const FormatException('The incident page count is inconsistent.');
    }
    return IncidentPage(
      incidents: (value['incidents'] as List<dynamic>)
          .map(IncidentRecord.fromJson)
          .toList(growable: false),
      page: page,
      limit: limit,
      total: total,
      totalPages: totalPages,
    );
  }
}

class IncidentStats {
  const IncidentStats({
    required this.total,
    required this.reported,
    required this.underReview,
    required this.inProgress,
    required this.resolved,
    required this.closed,
  });

  final int total;
  final int reported;
  final int underReview;
  final int inProgress;
  final int resolved;
  final int closed;

  factory IncidentStats.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The incident dashboard summary is missing.');
    }
    int readCount(String key) {
      final Object? count = value[key];
      if (count is! num || count < 0) {
        throw FormatException('The incident summary is missing the "$key" count.');
      }
      return count.toInt();
    }

    return IncidentStats(
      total: readCount('total'),
      reported: readCount('reported'),
      underReview: readCount('under_review'),
      inProgress: readCount('in_progress'),
      resolved: readCount('resolved'),
      closed: readCount('closed'),
    );
  }
}
