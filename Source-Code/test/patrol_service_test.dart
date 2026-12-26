import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/models/auth_user.dart';
import 'package:visora/models/patrol.dart';
import 'package:visora/screens/patrol_management_screen.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/patrol_service.dart';
import 'package:visora/services/visora_api_client.dart';

class _MemoryTokenStorage implements AuthTokenStorage {
  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;

  @override
  Future<void> deleteToken() async => _token = null;
}

Map<String, dynamic> _sampleCheckpoint({
  String id = 'cp-1',
  String code = 'CP-NORTH-01',
}) =>
    <String, dynamic>{
      'id': id,
      'name': 'North Gate',
      'code': code,
      'location': 'North Entry Gate',
      'zone': 'Perimeter',
      'description': 'Check barrier lock and visitor register.',
      'order': 1,
      'qrToken': 'VISORA-CP-ABCDEF1234567890ABCDEF',
      'active': true,
      'createdByName': 'Admin User',
      'createdAt': '2026-12-26T00:00:00.000Z',
    };

Map<String, dynamic> _samplePatrol({
  String id = 'ptl-1',
  String status = 'in_progress',
  bool overdue = false,
}) =>
    <String, dynamic>{
      'id': id,
      'reference': 'PTL-20261226-AA11BB22',
      'title': 'Morning Perimeter Round',
      'description': 'Inspect all perimeter gates.',
      'assignedGuardId': 'sec-1',
      'assignedGuardName': 'Guard One',
      'scheduledStart': '2026-12-26T02:00:00.000Z',
      'scheduledEnd': '2026-12-26T04:00:00.000Z',
      'recurrence': 'daily',
      'status': status,
      'overdue': overdue,
      'startedAt': '2026-12-26T02:05:00.000Z',
      'totalCheckpoints': 2,
      'verifiedCount': 1,
      'skippedCount': 0,
      'pendingCount': 1,
      'progressPercent': 50,
      'checkpoints': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'v-1',
          'checkpointId': 'cp-1',
          'name': 'North Gate',
          'code': 'CP-NORTH-01',
          'location': 'North Entry Gate',
          'zone': 'Perimeter',
          'order': 1,
          'status': 'verified',
          'scannedAt': '2026-12-26T02:10:00.000Z',
          'scannedByName': 'Guard One',
          'verifiedVia': 'qr',
        },
        <String, dynamic>{
          'id': 'v-2',
          'checkpointId': 'cp-2',
          'name': 'East Tower',
          'code': 'CP-EAST-02',
          'location': 'East Lobby',
          'zone': 'Towers',
          'order': 2,
          'status': 'pending',
        },
      ],
      'activity': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'a-1',
          'action': 'checkpoint_verified',
          'actorName': 'Guard One',
          'actorRole': 'security',
          'summary': 'Verified North Gate (CP-NORTH-01) via QR.',
          'createdAt': '2026-12-26T02:10:00.000Z',
        },
      ],
    };

Map<String, dynamic> _sampleDashboard() => <String, dynamic>{
      'totalPatrols': 4,
      'scheduled': 1,
      'inProgress': 2,
      'completed': 1,
      'missed': 0,
      'cancelled': 0,
      'overdue': 1,
      'totalCheckpoints': 6,
      'activeCheckpoints': 5,
      'totalVisits': 10,
      'verifiedVisits': 6,
      'completionRate': 60,
      'incidentsLinked': 1,
      'guardWorkload': <Map<String, dynamic>>[
        <String, dynamic>{
          'guardId': 'sec-1',
          'guardName': 'Guard One',
          'total': 4,
          'active': 3,
          'completed': 1,
          'overdue': 1,
          'verifiedVisits': 6,
          'totalVisits': 10,
        },
      ],
    };

void main() {
  test('loadPatrols sends search, status, guardId and date range params',
      () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/patrols');
      expect(request.url.queryParameters['search'], 'Perimeter');
      expect(request.url.queryParameters['status'], 'in_progress');
      expect(request.url.queryParameters['guardId'], 'sec-1');
      expect(request.url.queryParameters['from'], isNotNull);
      expect(request.url.queryParameters['to'], isNotNull);
      expect(request.headers['Authorization'], 'Bearer admin-token');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'patrols': <Map<String, dynamic>>[_samplePatrol()],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final PatrolService service = PatrolService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final List<PatrolSchedule> patrols = await service.loadPatrols(
      search: 'Perimeter',
      status: 'in_progress',
      guardId: 'sec-1',
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 31),
    );

    expect(patrols, hasLength(1));
    expect(patrols.first.progressPercent, 50);
    expect(patrols.first.progressRatio, 0.5);
    expect(patrols.first.checkpoints.first.verifiedVia, 'qr');
    client.close();
  });

  test('verifyCheckpoint sends qrToken and notes', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/patrols/ptl-1/verify-checkpoint');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['qrToken'], 'VISORA-CP-TOKEN');
      expect(body['notes'], 'Gate locked.');
      return http.Response(
        jsonEncode(<String, dynamic>{'patrol': _samplePatrol()}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final PatrolService service = PatrolService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'sec-token',
      ),
    );

    final PatrolSchedule patrol = await service.verifyCheckpoint(
      'ptl-1',
      qrToken: 'VISORA-CP-TOKEN',
      notes: 'Gate locked.',
    );

    expect(patrol.verifiedCount, 1);
    client.close();
  });

  test('reportPatrolIncident posts to patrol incidents endpoint', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/patrols/ptl-1/incidents');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['checkpointId'], 'cp-1');
      expect(body['category'], 'property_damage');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'patrol': _samplePatrol(),
          'incident': <String, dynamic>{
            'id': 'inc-1',
            'reference': 'INC-20261226-11223344',
            'title': 'Broken gate latch',
          },
        }),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final PatrolService service = PatrolService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'sec-token',
      ),
    );

    final PatrolIncidentResult result = await service.reportPatrolIncident(
      'ptl-1',
      checkpointId: 'cp-1',
      title: 'Broken gate latch',
      description: 'The north gate latch appears broken and will not lock.',
      category: 'property_damage',
      location: 'North Entry Gate',
    );

    expect(result.incidentReference, 'INC-20261226-11223344');
    client.close();
  });

  test('updateCheckpoint supports regenerateQr flag', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/patrols/checkpoints/cp-1');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['regenerateQr'], isTrue);
      return http.Response(
        jsonEncode(<String, dynamic>{'checkpoint': _sampleCheckpoint()}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final PatrolService service = PatrolService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final PatrolCheckpoint cp =
        await service.updateCheckpoint('cp-1', regenerateQr: true);
    expect(cp.code, 'CP-NORTH-01');
    client.close();
  });

  testWidgets('resident role sees access restricted view',
      (WidgetTester tester) async {
    final MockClient client = MockClient((http.Request request) async {
      fail('Resident must not trigger patrol API requests.');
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
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatrolManagementScreen(
            authService: authService,
            user: resident,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Access restricted'), findsOneWidget);
    expect(find.text('Schedule patrol'), findsNothing);
    client.close();
  });

  testWidgets('admin role sees KPI cards, workload and Schedule patrol',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/dashboard')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleDashboard()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/checkpoints')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'checkpoints': <Map<String, dynamic>>[_sampleCheckpoint()],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/guards')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'guards': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'sec-1',
                'name': 'Guard One',
                'email': 'security@visora.app',
                'role': 'security',
              },
            ],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'patrols': <Map<String, dynamic>>[_samplePatrol()],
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
        accessTokenProvider: () async => 'admin-token',
      ),
    );
    const AuthUser admin = AuthUser(
      id: 'adm-1',
      name: 'Admin User',
      email: 'admin@visora.app',
      role: UserRole.admin,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatrolManagementScreen(
            authService: authService,
            user: admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Security patrols'), findsOneWidget);
    expect(find.text('Schedule patrol'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('Morning Perimeter Round'), findsOneWidget);
    expect(find.text('Guard progress overview'), findsOneWidget);
    client.close();
  });

  testWidgets('security role sees assigned patrol without admin buttons',
      (WidgetTester tester) async {
    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/dashboard')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleDashboard()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/checkpoints')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'checkpoints': <Map<String, dynamic>>[_sampleCheckpoint()],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'patrols': <Map<String, dynamic>>[_samplePatrol()],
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
    const AuthUser guard = AuthUser(
      id: 'sec-1',
      name: 'Guard One',
      email: 'security@visora.app',
      role: UserRole.security,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatrolManagementScreen(
            authService: authService,
            user: guard,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Morning Perimeter Round'), findsOneWidget);
    expect(find.text('Schedule patrol'), findsNothing);
    expect(find.text('Guard progress overview'), findsNothing);
    client.close();
  });
}
