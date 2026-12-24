import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:visora/models/visitor_history_report.dart';
import 'package:visora/models/visitor_pre_registration.dart';
import 'package:visora/services/visora_api_client.dart';
import 'package:visora/services/visitor_history_service.dart';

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
  test('loads filtered visitor history from the authenticated API', () async {
    final DateTime from = DateTime(2026, 12, 1);
    final DateTime to = DateTime(2026, 12, 31, 23, 59, 59, 999);
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/visitors');
      expect(
        request.url.queryParameters['from'],
        from.toUtc().toIso8601String(),
      );
      expect(request.url.queryParameters['to'], to.toUtc().toIso8601String());
      expect(request.url.queryParameters['status'], 'checked-out');
      expect(request.url.queryParameters['search'], 'Alex & Co');
      expect(request.headers['Authorization'], 'Bearer resident-token');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'visitors': <Map<String, dynamic>>[
            <String, dynamic>{
              '_id': 'visitor-1',
              'name': 'Alex Morgan',
              'phone': '+1 555 000 1234',
              'resident': <String, dynamic>{'name': 'Maya Patel'},
              'unit': 'A-204',
              'purpose': 'Family visit',
              'vehicle': 'AB123CD',
              'scheduledAt': '2026-12-12T15:00:00.000Z',
              'checkedInAt': '2026-12-12T15:04:00.000Z',
              'checkedOutAt': '2026-12-12T16:10:00.000Z',
              'status': 'checked-out',
            },
          ],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorHistoryService service = VisitorHistoryService(
      VisoraApiClient(
        client: httpClient,
        baseUrl: 'http://localhost:5000/api',
        accessTokenProvider: () async => 'resident-token',
      ),
    );

    final List<VisitorRecord> records = await service.loadVisitors(
      from: from,
      to: to,
      status: VisitorRequestStatus.checkedOut,
      search: 'Alex & Co',
    );

    expect(records.single.name, 'Alex Morgan');
    expect(records.single.phone, '+1 555 000 1234');
    expect(records.single.residentName, 'Maya Patel');
    expect(records.single.checkedInAt, DateTime.utc(2026, 12, 12, 15, 4));
    expect(records.single.status, VisitorRequestStatus.checkedOut);
    httpClient.close();
  });

  test(
    'parses report metrics and daily statistics from backend data',
    () async {
      final _FakeHttpClient httpClient = _FakeHttpClient((
        http.BaseRequest request,
      ) async {
        expect(request.url.path, '/api/dashboard/reports');
        expect(request.url.queryParameters['period'], 'week');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'summary': <String, int>{
              'pending': 2,
              'approved': 3,
              'rejected': 1,
              'checked-in': 4,
              'checked-out': 5,
            },
            'metrics': <String, int>{
              'totalVisitors': 15,
              'approvedVisits': 12,
              'rejectedRequests': 1,
              'currentlyCheckedIn': 4,
              'completedVisits': 5,
            },
            'daily': <Map<String, dynamic>>[
              <String, dynamic>{'day': 'Mon', 'visitors': 2},
              <String, dynamic>{'day': 'Tue', 'visitors': 0},
            ],
            'visitors': <dynamic>[],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final VisitorHistoryService service = VisitorHistoryService(
        VisoraApiClient(
          client: httpClient,
          baseUrl: 'http://localhost:5000/api',
          accessTokenProvider: () async => 'admin-token',
        ),
      );

      final VisitorReport report = await service.loadReport('week');

      expect(report.metrics.totalVisitors, 15);
      expect(report.metrics.approvedVisits, 12);
      expect(report.statusCounts[VisitorRequestStatus.checkedIn], 4);
      expect(report.daily.map((VisitorDayCount item) => item.visitors), <int>[
        2,
        0,
      ]);
      httpClient.close();
    },
  );
}
