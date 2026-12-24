import 'visitor_pre_registration.dart';

class VisitorRecord {
  const VisitorRecord({
    required this.id,
    required this.name,
    required this.phone,
    required this.residentName,
    required this.unit,
    required this.purpose,
    required this.vehicle,
    required this.scheduledAt,
    required this.checkedInAt,
    required this.checkedOutAt,
    required this.status,
  });

  final String id;
  final String name;
  final String? phone;
  final String residentName;
  final String unit;
  final String purpose;
  final String vehicle;
  final DateTime scheduledAt;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final VisitorRequestStatus status;

  factory VisitorRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The server returned an invalid visitor.');
    }
    final Object? id = value['_id'] ?? value['id'];
    final Object? name = value['name'];
    final Object? phone = value['phone'];
    final Object? unit = value['unit'];
    final Object? purpose = value['purpose'];
    final Object? vehicle = value['vehicle'];
    final Object? resident = value['resident'];
    final Object? residentName = resident is Map<String, dynamic>
        ? resident['name']
        : null;
    final Object? scheduled = value['scheduledAt'];
    final Object? checkedIn = value['checkedInAt'];
    final Object? checkedOut = value['checkedOutAt'];
    if (id is! String ||
        name is! String ||
        (phone != null && phone is! String) ||
        unit is! String ||
        purpose is! String ||
        (vehicle != null && vehicle is! String) ||
        (residentName != null && residentName is! String) ||
        scheduled is! String ||
        (checkedIn != null && checkedIn is! String) ||
        (checkedOut != null && checkedOut is! String)) {
      throw const FormatException(
        'The server returned incomplete visitor details.',
      );
    }
    final DateTime? scheduledAt = DateTime.tryParse(scheduled);
    final DateTime? checkedInAt = checkedIn is String
        ? DateTime.tryParse(checkedIn)
        : null;
    final DateTime? checkedOutAt = checkedOut is String
        ? DateTime.tryParse(checkedOut)
        : null;
    if (scheduledAt == null ||
        (checkedIn != null && checkedInAt == null) ||
        (checkedOut != null && checkedOutAt == null)) {
      throw const FormatException('The server returned invalid visitor dates.');
    }
    return VisitorRecord(
      id: id,
      name: name,
      phone: phone as String?,
      residentName: residentName as String? ?? 'Unavailable resident',
      unit: unit,
      purpose: purpose,
      vehicle: vehicle as String? ?? '',
      scheduledAt: scheduledAt,
      checkedInAt: checkedInAt,
      checkedOutAt: checkedOutAt,
      status: VisitorRequestStatus.parse(value['status']),
    );
  }
}

class VisitorReportMetrics {
  const VisitorReportMetrics({
    required this.totalVisitors,
    required this.approvedVisits,
    required this.rejectedRequests,
    required this.currentlyCheckedIn,
    required this.completedVisits,
  });

  final int totalVisitors;
  final int approvedVisits;
  final int rejectedRequests;
  final int currentlyCheckedIn;
  final int completedVisits;

  factory VisitorReportMetrics.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('The visitor report metrics are missing.');
    }
    int readCount(String key) {
      final Object? count = value[key];
      if (count is! num || count < 0) {
        throw FormatException('The report is missing the "$key" count.');
      }
      return count.toInt();
    }

    return VisitorReportMetrics(
      totalVisitors: readCount('totalVisitors'),
      approvedVisits: readCount('approvedVisits'),
      rejectedRequests: readCount('rejectedRequests'),
      currentlyCheckedIn: readCount('currentlyCheckedIn'),
      completedVisits: readCount('completedVisits'),
    );
  }
}

class VisitorDayCount {
  const VisitorDayCount({required this.day, required this.visitors});

  final String day;
  final int visitors;

  factory VisitorDayCount.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['day'] is! String ||
        value['visitors'] is! num ||
        (value['visitors'] as num) < 0) {
      throw const FormatException('The report contains invalid daily data.');
    }
    return VisitorDayCount(
      day: value['day'] as String,
      visitors: (value['visitors'] as num).toInt(),
    );
  }
}

class VisitorReport {
  const VisitorReport({
    required this.metrics,
    required this.statusCounts,
    required this.daily,
  });

  final VisitorReportMetrics metrics;
  final Map<VisitorRequestStatus, int> statusCounts;
  final List<VisitorDayCount> daily;

  factory VisitorReport.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['summary'] is! Map<String, dynamic> ||
        value['daily'] is! List<dynamic>) {
      throw const FormatException('The visitor report response is incomplete.');
    }
    final Map<String, dynamic> rawSummary =
        value['summary'] as Map<String, dynamic>;
    final Map<VisitorRequestStatus, int> counts = <VisitorRequestStatus, int>{};
    for (final VisitorRequestStatus status in VisitorRequestStatus.values) {
      final Object? count = rawSummary[status.value];
      if (count is! num || count < 0) {
        throw FormatException(
          'The report is missing the "${status.value}" status count.',
        );
      }
      counts[status] = count.toInt();
    }
    try {
      return VisitorReport(
        metrics: VisitorReportMetrics.fromJson(value['metrics']),
        statusCounts: counts,
        daily: (value['daily'] as List<dynamic>)
            .map(VisitorDayCount.fromJson)
            .toList(growable: false),
      );
    } on FormatException {
      rethrow;
    }
  }
}
