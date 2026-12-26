import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/models/auth_user.dart';
import 'package:visora/models/visitor_security_record.dart';
import 'package:visora/screens/visitor_security_screen.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/visitor_security_service.dart';
import 'package:visora/services/visora_api_client.dart';

class _MemoryTokenStorage implements AuthTokenStorage {
  String? _token;

  @override
  Future<void> deleteToken() async => _token = null;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;
}

Map<String, dynamic> _sampleRecordJson({
  String id = 'sec-1',
  String status = 'flagged',
  bool hasPhoto = true,
}) =>
    <String, dynamic>{
      'id': id,
      'visitorName': 'Alex Mercer',
      'phone': '9876543210',
      'reason': 'Tailgated into Block B gate.',
      'status': status,
      'hasPhoto': hasPhoto,
      'createdByName': 'Guard One',
      'createdAt': '2026-12-26T01:30:00.000Z',
      'updatedAt': '2026-12-26T02:00:00.000Z',
      'audit': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'aud-1',
          'action': 'created',
          'actorName': 'Guard One',
          'actorRole': 'security',
          'summary': 'Record created with status $status.',
          'nextStatus': status,
          'createdAt': '2026-12-26T01:30:00.000Z',
        },
      ],
    };

void main() {
  test('loadWithSummary sends filters and parses server summary counts',
      () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/visitor-security');
      expect(request.url.queryParameters['search'], 'Alex');
      expect(request.url.queryParameters['status'], 'flagged');
      expect(request.headers['Authorization'], 'Bearer admin-token');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'records': <Map<String, dynamic>>[_sampleRecordJson()],
          'summary': <String, int>{
            'flagged': 3,
            'blacklisted': 2,
            'cleared': 1,
            'total': 6,
          },
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final VisitorSecurityListResult result =
        await service.loadWithSummary(search: 'Alex', status: 'flagged');

    expect(result.records, hasLength(1));
    expect(result.records.first.hasPhoto, isTrue);
    expect(result.records.first.statusLabel, 'Flagged');
    expect(result.summary.flagged, 3);
    expect(result.summary.blacklisted, 2);
    expect(result.summary.cleared, 1);
    expect(result.summary.total, 6);
    client.close();
  });

  test('save omits photo key when editing without changing photo', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/visitor-security/sec-1');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.containsKey('photo'), isFalse);
      expect(body['reviewNote'], 'Verified CCTV footage.');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'record': _sampleRecordJson(status: 'blacklisted'),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'security-token',
      ),
    );

    final VisitorSecurityRecord updated = await service.save(
      id: 'sec-1',
      visitorName: 'Alex Mercer',
      phone: '9876543210',
      reason: 'Tailgated into Block B gate.',
      status: 'blacklisted',
      includePhoto: false,
      reviewNote: 'Verified CCTV footage.',
    );

    expect(updated.status, 'blacklisted');
    client.close();
  });

  test('save sends explicit null photo when photo is removed', () async {
    final MockClient client = MockClient((http.Request request) async {
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.containsKey('photo'), isTrue);
      expect(body['photo'], isNull);
      return http.Response(
        jsonEncode(<String, dynamic>{
          'record': _sampleRecordJson(hasPhoto: false),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final VisitorSecurityRecord updated = await service.save(
      id: 'sec-1',
      visitorName: 'Alex Mercer',
      phone: '9876543210',
      reason: 'Tailgated into Block B gate.',
      status: 'flagged',
      photo: null,
      includePhoto: true,
    );

    expect(updated.hasPhoto, isFalse);
    client.close();
  });

  test('updateStatus and review send expected PATCH payloads', () async {
    final List<Map<String, dynamic>> sentBodies = <Map<String, dynamic>>[];
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'PATCH');
      sentBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode(<String, dynamic>{
          'record': _sampleRecordJson(status: 'cleared'),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    await service.updateStatus('sec-1', 'cleared', reviewNote: 'Issue resolved');
    await service.review('sec-1', reviewNote: 'Periodic check complete');

    expect(sentBodies[0]['status'], 'cleared');
    expect(sentBodies[0]['reviewNote'], 'Issue resolved');
    expect(sentBodies[1].containsKey('status'), isFalse);
    expect(sentBodies[1]['reviewNote'], 'Periodic check complete');
    client.close();
  });

  test('loadAudit passes search, action and recordId filters', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/visitor-security/audit');
      expect(request.url.queryParameters['search'], 'Mercer');
      expect(request.url.queryParameters['action'], 'updated');
      expect(request.url.queryParameters['recordId'], 'sec-1');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'audit': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'aud-2',
              'recordId': 'sec-1',
              'visitorName': 'Alex Mercer',
              'phone': '9876543210',
              'action': 'updated',
              'actorName': 'Admin User',
              'actorRole': 'admin',
              'summary': 'Updated status (flagged -> blacklisted).',
              'previousStatus': 'flagged',
              'nextStatus': 'blacklisted',
              'createdAt': '2026-12-26T02:00:00.000Z',
            },
          ],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final List<VisitorSecurityAudit> entries = await service.loadAudit(
      search: 'Mercer',
      action: 'updated',
      recordId: 'sec-1',
    );

    expect(entries, hasLength(1));
    expect(entries.first.previousStatus, 'flagged');
    expect(entries.first.nextStatus, 'blacklisted');
    expect(entries.first.actorRole, 'admin');
    client.close();
  });

  test('remove sends DELETE request', () async {
    bool deleted = false;
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/visitor-security/sec-1');
      deleted = true;
      return http.Response(
        jsonEncode(<String, dynamic>{'removed': true}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorSecurityService service = VisitorSecurityService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    await service.remove('sec-1');
    expect(deleted, isTrue);
    client.close();
  });

  testWidgets('resident role sees access restricted view',
      (WidgetTester tester) async {
    final MockClient client = MockClient((http.Request request) async {
      fail('Resident must not trigger visitor-security API requests.');
    });
    final AuthService authService = AuthService(
      tokenStorage: _MemoryTokenStorage(),
      apiClient: VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'resident-token',
      ),
    );
    const AuthUser resident = AuthUser(
      id: 'res-1',
      name: 'Resident User',
      email: 'resident@visora.app',
      role: UserRole.resident,
      unit: 'A-101',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VisitorSecurityScreen(
            authService: authService,
            user: resident,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Access restricted'), findsOneWidget);
    expect(find.text('Add record'), findsNothing);
    client.close();
  });

  testWidgets('security role loads records and server summary counts',
      (WidgetTester tester) async {
    final MockClient client = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'records': <Map<String, dynamic>>[_sampleRecordJson()],
          'summary': <String, int>{
            'flagged': 4,
            'blacklisted': 2,
            'cleared': 1,
            'total': 7,
          },
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final AuthService authService = AuthService(
      tokenStorage: _MemoryTokenStorage(),
      apiClient: VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'security-token',
      ),
    );
    const AuthUser securityUser = AuthUser(
      id: 'sec-u1',
      name: 'Guard One',
      email: 'security@visora.app',
      role: UserRole.security,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VisitorSecurityScreen(
            authService: authService,
            user: securityUser,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Visitor security'), findsOneWidget);
    expect(find.text('Add record'), findsOneWidget);
    expect(find.text('Alex Mercer'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    client.close();
  });
}
