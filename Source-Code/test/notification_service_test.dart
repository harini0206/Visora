import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:visora/models/visora_notification.dart';
import 'package:visora/services/notification_service.dart';
import 'package:visora/services/visora_api_client.dart';

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this.handler);

  final Future<http.Response> Function(http.BaseRequest request) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final http.Response response = await handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}

void main() {
  const Map<String, dynamic> notificationJson = <String, dynamic>{
    'id': 'notification-1',
    'type': 'visitor_approved',
    'title': 'Visitor request approved',
    'message': 'Alex Morgan was approved for 5 Jan 2027.',
    'createdAt': '2027-01-05T14:00:00.000Z',
    'readAt': null,
  };

  test(
    'loads authenticated notifications and unread count by filter',
    () async {
      final _FakeHttpClient httpClient = _FakeHttpClient((
        http.BaseRequest request,
      ) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/notifications');
        expect(request.url.queryParameters['filter'], 'unread');
        expect(request.headers['Authorization'], 'Bearer resident-token');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'notifications': <Map<String, dynamic>>[notificationJson],
            'unreadCount': 1,
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final NotificationService service = NotificationService(
        VisoraApiClient(
          client: httpClient,
          baseUrl: 'http://localhost:5000/api',
          accessTokenProvider: () async => 'resident-token',
        ),
      );

      final NotificationPageData page = await service.loadNotifications(
        NotificationFilter.unread,
      );

      expect(page.notifications.single.title, 'Visitor request approved');
      expect(page.notifications.single.isRead, isFalse);
      expect(page.unreadCount, 1);
      httpClient.close();
    },
  );

  test('loads the unread count for the navigation badge', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/notifications/unread-count');
      return http.Response(
        jsonEncode(<String, dynamic>{'unreadCount': 4}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final NotificationService service = NotificationService(
      VisoraApiClient(
        client: httpClient,
        baseUrl: 'http://localhost:5000/api',
        accessTokenProvider: () async => 'resident-token',
      ),
    );

    expect(await service.loadUnreadCount(), 4);
    httpClient.close();
  });

  test('parses incident notifications with their incident reference', () {
    final VisoraNotification notification = VisoraNotification.fromJson(
      <String, dynamic>{
        'id': 'incident-notification',
        'type': 'incident_reported',
        'title': 'Incident reported',
        'message': 'An incident requires review.',
        'incidentId': 'incident-1',
        'createdAt': '2027-01-05T14:00:00.000Z',
        'readAt': null,
      },
    );

    expect(notification.type, VisoraNotificationType.incidentReported);
    expect(notification.incidentId, 'incident-1');
  });

  test('marks one notification read using the scoped API', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/notifications/notification-1/read');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'notification': <String, dynamic>{
            ...notificationJson,
            'readAt': '2027-01-05T14:05:00.000Z',
          },
          'unreadCount': 0,
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final NotificationService service = NotificationService(
      VisoraApiClient(
        client: httpClient,
        baseUrl: 'http://localhost:5000/api',
        accessTokenProvider: () async => 'resident-token',
      ),
    );

    final NotificationReadResult result = await service.markAsRead(
      'notification-1',
    );

    expect(result.notification.isRead, isTrue);
    expect(result.unreadCount, 0);
    httpClient.close();
  });

  test(
    'marks every recipient notification read from the server response',
    () async {
      final _FakeHttpClient httpClient = _FakeHttpClient((
        http.BaseRequest request,
      ) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/notifications/read-all');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'updatedCount': 3,
            'unreadCount': 0,
            'readAt': '2027-01-05T14:05:00.000Z',
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final NotificationService service = NotificationService(
        VisoraApiClient(
          client: httpClient,
          baseUrl: 'http://localhost:5000/api',
          accessTokenProvider: () async => 'resident-token',
        ),
      );

      final NotificationReadAllResult result = await service.markAllAsRead();

      expect(result.updatedCount, 3);
      expect(result.unreadCount, 0);
      expect(result.readAt, DateTime.utc(2027, 1, 5, 14, 5));
      httpClient.close();
    },
  );
}
