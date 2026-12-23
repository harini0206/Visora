class DashboardSnapshot {
  const DashboardSnapshot({
    required this.stats,
    required this.daily,
    required this.recentVisitors,
  });

  final VisitorStats stats;
  final List<DailyVisitorCount> daily;
  final List<RecentVisitor> recentVisitors;

  factory DashboardSnapshot.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['stats'] is! Map<String, dynamic> ||
        value['daily'] is! List<dynamic> ||
        value['recent'] is! List<dynamic>) {
      throw const FormatException('The dashboard response is incomplete.');
    }
    final Map<String, dynamic> statsJson =
        value['stats'] as Map<String, dynamic>;
    return DashboardSnapshot(
      stats: VisitorStats.fromJson(statsJson),
      daily: (value['daily'] as List<dynamic>)
          .map(DailyVisitorCount.fromJson)
          .toList(growable: false),
      recentVisitors: (value['recent'] as List<dynamic>)
          .map(RecentVisitor.fromJson)
          .toList(growable: false),
    );
  }
}

class VisitorStats {
  const VisitorStats({
    required this.total,
    required this.today,
    required this.checkedIn,
    required this.checkedOut,
    required this.pending,
  });

  final int total;
  final int today;
  final int checkedIn;
  final int checkedOut;
  final int pending;

  factory VisitorStats.fromJson(Map<String, dynamic> json) {
    int readCount(String key) {
      final Object? value = json[key];
      if (value is! num) {
        throw FormatException('The dashboard is missing the "$key" count.');
      }
      return value.toInt();
    }

    return VisitorStats(
      total: readCount('total'),
      today: readCount('today'),
      checkedIn: readCount('checkedIn'),
      checkedOut: readCount('checkedOut'),
      pending: readCount('pending'),
    );
  }
}

class DailyVisitorCount {
  const DailyVisitorCount({required this.day, required this.count});

  final String day;
  final int count;

  factory DailyVisitorCount.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['day'] is! String ||
        value['visitors'] is! num) {
      throw const FormatException('The dashboard contains invalid daily data.');
    }
    return DailyVisitorCount(
      day: value['day'] as String,
      count: (value['visitors'] as num).toInt(),
    );
  }
}

class RecentVisitor {
  const RecentVisitor({
    required this.id,
    required this.name,
    required this.status,
    required this.scheduledAt,
  });

  final String id;
  final String name;
  final String status;
  final DateTime scheduledAt;

  factory RecentVisitor.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['_id'] is! String ||
        value['name'] is! String ||
        value['status'] is! String ||
        value['scheduledAt'] is! String) {
      throw const FormatException(
        'The dashboard contains an invalid visitor record.',
      );
    }
    final DateTime? scheduledAt =
        DateTime.tryParse(value['scheduledAt'] as String);
    if (scheduledAt == null) {
      throw const FormatException(
        'The dashboard contains an invalid visitor date.',
      );
    }
    return RecentVisitor(
      id: value['_id'] as String,
      name: value['name'] as String,
      status: value['status'] as String,
      scheduledAt: scheduledAt,
    );
  }
}
