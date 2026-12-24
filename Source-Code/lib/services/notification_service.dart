import '../models/visora_notification.dart';
import 'visora_api_client.dart';

class NotificationPageData {
  const NotificationPageData({
    required this.notifications,
    required this.unreadCount,
  });

  final List<VisoraNotification> notifications;
  final int unreadCount;
}

class NotificationReadResult {
  const NotificationReadResult({
    required this.notification,
    required this.unreadCount,
  });

  final VisoraNotification notification;
  final int unreadCount;
}

class NotificationReadAllResult {
  const NotificationReadAllResult({
    required this.updatedCount,
    required this.unreadCount,
    required this.readAt,
  });

  final int updatedCount;
  final int unreadCount;
  final DateTime readAt;
}

class NotificationService {
  const NotificationService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<NotificationPageData> loadNotifications(
    NotificationFilter filter,
  ) async {
    final Map<String, dynamic> response = await _apiClient.get(
      'notifications?filter=${filter.value}',
      authenticated: true,
    );
    final Object? rawNotifications = response['notifications'];
    if (rawNotifications is! List<dynamic>) {
      throw const VisoraApiException(
        'The server returned an invalid notification list.',
      );
    }
    try {
      return NotificationPageData(
        notifications: rawNotifications
            .map(VisoraNotification.fromJson)
            .toList(growable: false),
        unreadCount: _readCount(response['unreadCount']),
      );
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<int> loadUnreadCount() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'notifications/unread-count',
      authenticated: true,
    );
    try {
      return _readCount(response['unreadCount']);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<NotificationReadResult> markAsRead(String notificationId) async {
    final Map<String, dynamic> response = await _apiClient.patch(
      'notifications/${Uri.encodeComponent(notificationId)}/read',
      authenticated: true,
    );
    try {
      return NotificationReadResult(
        notification: VisoraNotification.fromJson(response['notification']),
        unreadCount: _readCount(response['unreadCount']),
      );
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<NotificationReadAllResult> markAllAsRead() async {
    final Map<String, dynamic> response = await _apiClient.patch(
      'notifications/read-all',
      authenticated: true,
    );
    try {
      final Object? rawReadAt = response['readAt'];
      final DateTime? readAt = rawReadAt is String
          ? DateTime.tryParse(rawReadAt)
          : null;
      if (readAt == null) {
        throw const FormatException(
          'The server returned an invalid notification read time.',
        );
      }
      return NotificationReadAllResult(
        updatedCount: _readCount(response['updatedCount']),
        unreadCount: _readCount(response['unreadCount']),
        readAt: readAt,
      );
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  int _readCount(Object? value) {
    if (value is! int || value < 0) {
      throw const FormatException(
        'The server returned an invalid unread notification count.',
      );
    }
    return value;
  }
}
