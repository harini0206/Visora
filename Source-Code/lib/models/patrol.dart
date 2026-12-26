class PatrolGuardOption {
  const PatrolGuardOption({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone = '',
    this.unit = '',
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String phone;
  final String unit;

  factory PatrolGuardOption.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid guard option.');
    }
    final Object? id = value['id'] ?? value['_id'];
    if (id is! String || value['name'] is! String) {
      throw const FormatException('Guard option data is incomplete.');
    }
    return PatrolGuardOption(
      id: id,
      name: value['name'] as String,
      email: value['email'] as String? ?? '',
      role: value['role'] as String? ?? 'security',
      phone: value['phone'] as String? ?? '',
      unit: value['unit'] as String? ?? '',
    );
  }
}

class PatrolCheckpoint {
  const PatrolCheckpoint({
    required this.id,
    required this.name,
    required this.code,
    required this.location,
    required this.zone,
    required this.qrToken,
    required this.active,
    this.description = '',
    this.order = 0,
    this.createdByName = '',
    this.createdAt,
  });

  final String id;
  final String name;
  final String code;
  final String location;
  final String zone;
  final String description;
  final int order;
  final String qrToken;
  final bool active;
  final String createdByName;
  final DateTime? createdAt;

  factory PatrolCheckpoint.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid patrol checkpoint.');
    }
    final Object? id = value['id'] ?? value['_id'];
    if (id is! String ||
        value['name'] is! String ||
        value['code'] is! String ||
        value['location'] is! String ||
        value['qrToken'] is! String) {
      throw const FormatException('Patrol checkpoint data is incomplete.');
    }
    return PatrolCheckpoint(
      id: id,
      name: value['name'] as String,
      code: value['code'] as String,
      location: value['location'] as String,
      zone: value['zone'] as String? ?? 'General',
      description: value['description'] as String? ?? '',
      order: (value['order'] as num?)?.toInt() ?? 0,
      qrToken: value['qrToken'] as String,
      active: value['active'] as bool? ?? true,
      createdByName: value['createdByName'] as String? ?? '',
      createdAt: DateTime.tryParse(value['createdAt'] as String? ?? ''),
    );
  }
}

class PatrolCheckpointVisit {
  const PatrolCheckpointVisit({
    required this.id,
    required this.checkpointId,
    required this.name,
    required this.code,
    required this.location,
    required this.zone,
    required this.order,
    required this.status,
    this.scannedAt,
    this.scannedByName,
    this.verifiedVia,
    this.notes = '',
    this.incidentId,
    this.incidentReference,
  });

  final String id;
  final String checkpointId;
  final String name;
  final String code;
  final String location;
  final String zone;
  final int order;
  final String status;
  final DateTime? scannedAt;
  final String? scannedByName;
  final String? verifiedVia;
  final String notes;
  final String? incidentId;
  final String? incidentReference;

  bool get isVerified => status == 'verified';
  bool get isSkipped => status == 'skipped';
  bool get isPending => status == 'pending';

  String get statusLabel => switch (status) {
        'verified' => 'Verified',
        'skipped' => 'Skipped',
        _ => 'Pending',
      };

  factory PatrolCheckpointVisit.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid checkpoint visit.');
    }
    final Object? id = value['id'] ?? value['_id'];
    final Object? checkpointId = value['checkpointId'] ?? value['checkpoint'];
    if (id is! String ||
        checkpointId is! String ||
        value['name'] is! String ||
        value['code'] is! String ||
        value['location'] is! String) {
      throw const FormatException('Checkpoint visit data is incomplete.');
    }
    return PatrolCheckpointVisit(
      id: id,
      checkpointId: checkpointId,
      name: value['name'] as String,
      code: value['code'] as String,
      location: value['location'] as String,
      zone: value['zone'] as String? ?? 'General',
      order: (value['order'] as num?)?.toInt() ?? 0,
      status: value['status'] as String? ?? 'pending',
      scannedAt: DateTime.tryParse(value['scannedAt'] as String? ?? ''),
      scannedByName: value['scannedByName'] as String?,
      verifiedVia: value['verifiedVia'] as String?,
      notes: value['notes'] as String? ?? '',
      incidentId: value['incidentId'] as String?,
      incidentReference: value['incidentReference'] as String?,
    );
  }
}

class PatrolActivityEntry {
  const PatrolActivityEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.actorRole,
    required this.summary,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String actorName;
  final String actorRole;
  final String summary;
  final DateTime createdAt;

  factory PatrolActivityEntry.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid patrol activity entry.');
    }
    return PatrolActivityEntry(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      action: value['action'] as String? ?? 'updated',
      actorName: value['actorName'] as String? ?? 'Staff',
      actorRole: value['actorRole'] as String? ?? '',
      summary: value['summary'] as String? ?? '',
      createdAt: DateTime.tryParse(value['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class PatrolSchedule {
  const PatrolSchedule({
    required this.id,
    required this.reference,
    required this.title,
    required this.description,
    required this.assignedGuardId,
    required this.assignedGuardName,
    required this.scheduledStart,
    required this.scheduledEnd,
    required this.recurrence,
    required this.status,
    required this.overdue,
    required this.totalCheckpoints,
    required this.verifiedCount,
    required this.skippedCount,
    required this.pendingCount,
    required this.progressPercent,
    this.startedAt,
    this.completedAt,
    this.createdByName = '',
    this.checkpoints = const <PatrolCheckpointVisit>[],
    this.activity = const <PatrolActivityEntry>[],
  });

  final String id;
  final String reference;
  final String title;
  final String description;
  final String assignedGuardId;
  final String assignedGuardName;
  final DateTime scheduledStart;
  final DateTime scheduledEnd;
  final String recurrence;
  final String status;
  final bool overdue;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final int totalCheckpoints;
  final int verifiedCount;
  final int skippedCount;
  final int pendingCount;
  final int progressPercent;
  final String createdByName;
  final List<PatrolCheckpointVisit> checkpoints;
  final List<PatrolActivityEntry> activity;

  double get progressRatio =>
      totalCheckpoints > 0 ? (progressPercent.clamp(0, 100)) / 100.0 : 0.0;

  bool get isClosed => status == 'completed' || status == 'cancelled';

  String get statusLabel => switch (status) {
        'in_progress' => 'In progress',
        'completed' => 'Completed',
        'missed' => 'Missed',
        'cancelled' => 'Cancelled',
        _ => 'Scheduled',
      };

  String get recurrenceLabel => switch (recurrence) {
        'daily' => 'Daily',
        'weekly' => 'Weekly',
        _ => 'One-time',
      };

  factory PatrolSchedule.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid patrol schedule.');
    }
    final Object? id = value['id'] ?? value['_id'];
    final DateTime? start =
        DateTime.tryParse(value['scheduledStart'] as String? ?? '');
    final DateTime? end =
        DateTime.tryParse(value['scheduledEnd'] as String? ?? '');
    if (id is! String ||
        value['reference'] is! String ||
        value['title'] is! String ||
        start == null ||
        end == null) {
      throw const FormatException('Patrol schedule data is incomplete.');
    }
    final Object? rawCheckpoints = value['checkpoints'];
    final Object? rawActivity = value['activity'];
    final List<PatrolCheckpointVisit> visits = rawCheckpoints is List<dynamic>
        ? rawCheckpoints
            .map(PatrolCheckpointVisit.fromJson)
            .toList(growable: false)
        : const <PatrolCheckpointVisit>[];
    final int total = (value['totalCheckpoints'] as num?)?.toInt() ?? visits.length;
    final int verified = (value['verifiedCount'] as num?)?.toInt() ??
        visits.where((v) => v.isVerified).length;
    final int skipped = (value['skippedCount'] as num?)?.toInt() ??
        visits.where((v) => v.isSkipped).length;
    final int pending = (value['pendingCount'] as num?)?.toInt() ??
        (total - verified - skipped).clamp(0, total);
    final int percent = (value['progressPercent'] as num?)?.toInt() ??
        (total > 0 ? ((verified + skipped) / total * 100).round() : 0);

    return PatrolSchedule(
      id: id,
      reference: value['reference'] as String,
      title: value['title'] as String,
      description: value['description'] as String? ?? '',
      assignedGuardId: value['assignedGuardId'] as String? ?? '',
      assignedGuardName: value['assignedGuardName'] as String? ?? 'Guard',
      scheduledStart: start,
      scheduledEnd: end,
      recurrence: value['recurrence'] as String? ?? 'once',
      status: value['status'] as String? ?? 'scheduled',
      overdue: value['overdue'] as bool? ?? false,
      startedAt: DateTime.tryParse(value['startedAt'] as String? ?? ''),
      completedAt: DateTime.tryParse(value['completedAt'] as String? ?? ''),
      totalCheckpoints: total,
      verifiedCount: verified,
      skippedCount: skipped,
      pendingCount: pending,
      progressPercent: percent,
      createdByName: value['createdByName'] as String? ?? '',
      checkpoints: visits,
      activity: rawActivity is List<dynamic>
          ? rawActivity
              .map(PatrolActivityEntry.fromJson)
              .toList(growable: false)
          : const <PatrolActivityEntry>[],
    );
  }
}

class PatrolGuardWorkload {
  const PatrolGuardWorkload({
    required this.guardId,
    required this.guardName,
    required this.total,
    required this.active,
    required this.completed,
    required this.overdue,
    required this.verifiedVisits,
    required this.totalVisits,
  });

  final String guardId;
  final String guardName;
  final int total;
  final int active;
  final int completed;
  final int overdue;
  final int verifiedVisits;
  final int totalVisits;

  factory PatrolGuardWorkload.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid guard workload.');
    }
    return PatrolGuardWorkload(
      guardId: value['guardId'] as String? ?? '',
      guardName: value['guardName'] as String? ?? 'Guard',
      total: (value['total'] as num?)?.toInt() ?? 0,
      active: (value['active'] as num?)?.toInt() ?? 0,
      completed: (value['completed'] as num?)?.toInt() ?? 0,
      overdue: (value['overdue'] as num?)?.toInt() ?? 0,
      verifiedVisits: (value['verifiedVisits'] as num?)?.toInt() ?? 0,
      totalVisits: (value['totalVisits'] as num?)?.toInt() ?? 0,
    );
  }
}

class PatrolDashboardSummary {
  const PatrolDashboardSummary({
    required this.totalPatrols,
    required this.scheduled,
    required this.inProgress,
    required this.completed,
    required this.missed,
    required this.cancelled,
    required this.overdue,
    required this.totalCheckpoints,
    required this.activeCheckpoints,
    required this.totalVisits,
    required this.verifiedVisits,
    required this.completionRate,
    required this.incidentsLinked,
    this.guardWorkload = const <PatrolGuardWorkload>[],
  });

  final int totalPatrols;
  final int scheduled;
  final int inProgress;
  final int completed;
  final int missed;
  final int cancelled;
  final int overdue;
  final int totalCheckpoints;
  final int activeCheckpoints;
  final int totalVisits;
  final int verifiedVisits;
  final int completionRate;
  final int incidentsLinked;
  final List<PatrolGuardWorkload> guardWorkload;

  static const PatrolDashboardSummary empty = PatrolDashboardSummary(
    totalPatrols: 0,
    scheduled: 0,
    inProgress: 0,
    completed: 0,
    missed: 0,
    cancelled: 0,
    overdue: 0,
    totalCheckpoints: 0,
    activeCheckpoints: 0,
    totalVisits: 0,
    verifiedVisits: 0,
    completionRate: 0,
    incidentsLinked: 0,
  );

  factory PatrolDashboardSummary.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid patrol dashboard summary.');
    }
    final Object? rawWorkload = value['guardWorkload'];
    return PatrolDashboardSummary(
      totalPatrols: (value['totalPatrols'] as num?)?.toInt() ?? 0,
      scheduled: (value['scheduled'] as num?)?.toInt() ?? 0,
      inProgress: (value['inProgress'] as num?)?.toInt() ?? 0,
      completed: (value['completed'] as num?)?.toInt() ?? 0,
      missed: (value['missed'] as num?)?.toInt() ?? 0,
      cancelled: (value['cancelled'] as num?)?.toInt() ?? 0,
      overdue: (value['overdue'] as num?)?.toInt() ?? 0,
      totalCheckpoints: (value['totalCheckpoints'] as num?)?.toInt() ?? 0,
      activeCheckpoints: (value['activeCheckpoints'] as num?)?.toInt() ?? 0,
      totalVisits: (value['totalVisits'] as num?)?.toInt() ?? 0,
      verifiedVisits: (value['verifiedVisits'] as num?)?.toInt() ?? 0,
      completionRate: (value['completionRate'] as num?)?.toInt() ?? 0,
      incidentsLinked: (value['incidentsLinked'] as num?)?.toInt() ?? 0,
      guardWorkload: rawWorkload is List<dynamic>
          ? rawWorkload
              .map(PatrolGuardWorkload.fromJson)
              .toList(growable: false)
          : const <PatrolGuardWorkload>[],
    );
  }
}

class PatrolIncidentResult {
  const PatrolIncidentResult({
    required this.patrol,
    required this.incidentReference,
    required this.incidentTitle,
  });

  final PatrolSchedule patrol;
  final String incidentReference;
  final String incidentTitle;
}
