enum NotificationFilter {
  all('all', 'All'),
  unread('unread', 'Unread'),
  read('read', 'Read');

  const NotificationFilter(this.value, this.label);

  final String value;
  final String label;
}

enum VisoraNotificationType {
  visitorRequest('visitor_request'),
  visitorApproved('visitor_approved'),
  visitorRejected('visitor_rejected'),
  visitorCheckIn('visitor_check_in'),
  visitorCheckOut('visitor_check_out'),
  visitorArrival('visitor_arrival'),
  incidentReported('incident_reported'),
  incidentUpdated('incident_updated');

  const VisoraNotificationType(this.value);

  final String value;

  static VisoraNotificationType parse(Object? value) {
    return VisoraNotificationType.values.firstWhere(
      (VisoraNotificationType type) => type.value == value,
      orElse: () => throw FormatException(
        'The server returned an unsupported notification type: $value',
      ),
    );
  }
}

class VisoraNotification {
  const VisoraNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.readAt,
    this.incidentId,
  });

  final String id;
  final VisoraNotificationType type;
  final String title;
  final String message;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? incidentId;

  bool get isRead => readAt != null;

  VisoraNotification markReadAt(DateTime value) {
    return VisoraNotification(
      id: id,
      type: type,
      title: title,
      message: message,
      createdAt: createdAt,
      readAt: value,
      incidentId: incidentId,
    );
  }

  factory VisoraNotification.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException(
        'The server returned an invalid notification.',
      );
    }
    final Object? id = value['id'] ?? value['_id'];
    final Object? title = value['title'];
    final Object? message = value['message'];
    final Object? rawCreatedAt = value['createdAt'];
    final Object? rawReadAt = value['readAt'];
    final Object? rawIncidentId = value['incidentId'];
    if (id is! String ||
        title is! String ||
        message is! String ||
        rawCreatedAt is! String ||
        (rawIncidentId != null && rawIncidentId is! String) ||
        (rawReadAt != null && rawReadAt is! String)) {
      throw const FormatException(
        'The server returned incomplete notification details.',
      );
    }
    final DateTime? createdAt = DateTime.tryParse(rawCreatedAt);
    final DateTime? readAt = rawReadAt is String
        ? DateTime.tryParse(rawReadAt)
        : null;
    if (createdAt == null || (rawReadAt != null && readAt == null)) {
      throw const FormatException(
        'The server returned invalid notification dates.',
      );
    }
    return VisoraNotification(
      id: id,
      type: VisoraNotificationType.parse(value['type']),
      title: title,
      message: message,
      createdAt: createdAt,
      readAt: readAt,
      incidentId: rawIncidentId as String?,
    );
  }
}
