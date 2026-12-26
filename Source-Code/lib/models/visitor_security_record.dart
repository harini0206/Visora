class VisitorSecurityRecord {
  const VisitorSecurityRecord({
    required this.id,
    required this.visitorName,
    required this.phone,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.photo,
    this.hasPhoto = false,
    this.createdByName = '',
    this.lastReviewedAt,
    this.lastReviewedByName,
    this.audit = const <VisitorSecurityAudit>[],
  });

  final String id;
  final String visitorName;
  final String phone;
  final String reason;
  final String status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? photo;
  final bool hasPhoto;
  final String createdByName;
  final DateTime? lastReviewedAt;
  final String? lastReviewedByName;
  final List<VisitorSecurityAudit> audit;

  String get statusLabel => switch (status) {
        'blacklisted' => 'Blacklisted',
        'flagged' => 'Flagged',
        'cleared' => 'Cleared',
        _ => status,
      };

  factory VisitorSecurityRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid visitor security record.');
    }
    final DateTime? createdAt =
        DateTime.tryParse(value['createdAt'] as String? ?? '');
    final Object? rawId = value['id'] ?? value['_id'];
    if (rawId is! String ||
        value['visitorName'] is! String ||
        value['phone'] is! String ||
        value['reason'] is! String ||
        value['status'] is! String ||
        createdAt == null) {
      throw const FormatException('Visitor security record data is incomplete.');
    }
    final Object? rawAudit = value['audit'];
    final String? photo = value['photo'] as String?;
    return VisitorSecurityRecord(
      id: rawId,
      visitorName: value['visitorName'] as String,
      phone: value['phone'] as String,
      reason: value['reason'] as String,
      status: value['status'] as String,
      createdAt: createdAt,
      updatedAt: DateTime.tryParse(value['updatedAt'] as String? ?? ''),
      photo: photo,
      hasPhoto: (value['hasPhoto'] as bool?) ?? (photo != null && photo.isNotEmpty),
      createdByName: value['createdByName'] as String? ?? '',
      lastReviewedAt:
          DateTime.tryParse(value['lastReviewedAt'] as String? ?? ''),
      lastReviewedByName: value['lastReviewedByName'] as String?,
      audit: rawAudit is List<dynamic>
          ? rawAudit.map(VisitorSecurityAudit.fromJson).toList(growable: false)
          : const <VisitorSecurityAudit>[],
    );
  }
}

class VisitorSecuritySummary {
  const VisitorSecuritySummary({
    required this.flagged,
    required this.blacklisted,
    required this.cleared,
    required this.total,
  });

  final int flagged;
  final int blacklisted;
  final int cleared;
  final int total;

  static const VisitorSecuritySummary empty = VisitorSecuritySummary(
    flagged: 0,
    blacklisted: 0,
    cleared: 0,
    total: 0,
  );

  factory VisitorSecuritySummary.fromJson(
    Object? value, {
    List<VisitorSecurityRecord> fallbackRecords =
        const <VisitorSecurityRecord>[],
  }) {
    if (value is Map<String, dynamic>) {
      final int flagged = (value['flagged'] as num?)?.toInt() ?? 0;
      final int blacklisted = (value['blacklisted'] as num?)?.toInt() ?? 0;
      final int cleared = (value['cleared'] as num?)?.toInt() ?? 0;
      final int total =
          (value['total'] as num?)?.toInt() ?? (flagged + blacklisted + cleared);
      return VisitorSecuritySummary(
        flagged: flagged,
        blacklisted: blacklisted,
        cleared: cleared,
        total: total,
      );
    }
    int flagged = 0;
    int blacklisted = 0;
    int cleared = 0;
    for (final VisitorSecurityRecord record in fallbackRecords) {
      if (record.status == 'flagged') flagged++;
      if (record.status == 'blacklisted') blacklisted++;
      if (record.status == 'cleared') cleared++;
    }
    return VisitorSecuritySummary(
      flagged: flagged,
      blacklisted: blacklisted,
      cleared: cleared,
      total: fallbackRecords.length,
    );
  }
}

class VisitorSecurityListResult {
  const VisitorSecurityListResult({
    required this.records,
    required this.summary,
  });

  final List<VisitorSecurityRecord> records;
  final VisitorSecuritySummary summary;
}

class VisitorSecurityAudit {
  const VisitorSecurityAudit(
    this.action,
    this.actorName,
    this.actorRole,
    this.summary,
    this.createdAt, {
    this.id = '',
    this.recordId = '',
    this.visitorName = '',
    this.phone = '',
    this.previousStatus,
    this.nextStatus,
  });

  final String id;
  final String action;
  final String actorName;
  final String actorRole;
  final String summary;
  final String recordId;
  final String visitorName;
  final String phone;
  final String? previousStatus;
  final String? nextStatus;
  final DateTime createdAt;

  factory VisitorSecurityAudit.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid audit entry.');
    }
    return VisitorSecurityAudit(
      value['action'] as String? ?? 'updated',
      value['actorName'] as String? ?? 'Staff',
      value['actorRole'] as String? ?? '',
      value['summary'] as String? ?? '',
      DateTime.tryParse(value['createdAt'] as String? ?? '') ?? DateTime.now(),
      id: (value['id'] ?? value['_id']) as String? ?? '',
      recordId: value['recordId'] as String? ?? '',
      visitorName: value['visitorName'] as String? ?? '',
      phone: value['phone'] as String? ?? '',
      previousStatus: value['previousStatus'] as String?,
      nextStatus: value['nextStatus'] as String?,
    );
  }
}
