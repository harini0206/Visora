import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/models/auth_user.dart';
import 'package:visora/models/fire_equipment.dart';
import 'package:visora/screens/fire_safety_screen.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/fire_safety_service.dart';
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

Map<String, dynamic> _sampleEquipmentJson({
  String id = 'fe-1',
  bool inspectionDueSoon = true,
  bool expired = false,
}) =>
    <String, dynamic>{
      'id': id,
      'assetCode': 'FE-A-101',
      'name': 'Lobby ABC Extinguisher',
      'type': 'extinguisher_abc',
      'capacity': '6 kg',
      'manufacturer': 'Safex',
      'building': 'Block A',
      'floor': 'Ground',
      'zone': 'Lobby',
      'location': 'Block A Ground Lobby',
      'status': 'operational',
      'effectiveStatus': expired ? 'expired' : 'operational',
      'installedAt': '2026-01-10T00:00:00.000Z',
      'expiryDate': '2027-01-10T00:00:00.000Z',
      'inspectionFrequencyDays': 90,
      'nextInspectionDue': '2027-01-05T00:00:00.000Z',
      'expired': expired,
      'expiringSoon': true,
      'inspectionOverdue': false,
      'inspectionDueSoon': inspectionDueSoon,
      'hasAlert': true,
      'inspectionCount': 1,
      'inspections': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'ins-1',
          'result': 'passed',
          'pressureStatus': 'normal',
          'sealIntact': true,
          'accessible': true,
          'notes': 'All checks passed.',
          'nextInspectionDue': '2027-01-05T00:00:00.000Z',
          'inspectorName': 'Guard One',
          'inspectorRole': 'security',
          'inspectedAt': '2026-10-07T00:00:00.000Z',
        },
      ],
    };

Map<String, dynamic> _sampleSummaryJson() => <String, dynamic>{
      'total': 12,
      'operational': 9,
      'needsMaintenance': 1,
      'outOfService': 0,
      'expired': 2,
      'expiringSoon': 1,
      'inspectionOverdue': 1,
      'inspectionDueSoon': 3,
      'alertsTotal': 4,
    };

void main() {
  test('loadEquipment passes search, status, type, zone and alertsOnly',
      () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/fire-safety');
      expect(request.url.queryParameters['search'], 'Lobby');
      expect(request.url.queryParameters['status'], 'operational');
      expect(request.url.queryParameters['type'], 'extinguisher_abc');
      expect(request.url.queryParameters['zone'], 'Lobby');
      expect(request.url.queryParameters['alertsOnly'], 'true');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'equipment': <Map<String, dynamic>>[_sampleEquipmentJson()],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final FireSafetyService service = FireSafetyService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final List<FireEquipment> list = await service.loadEquipment(
      search: 'Lobby',
      status: 'operational',
      type: 'extinguisher_abc',
      zone: 'Lobby',
      alertsOnly: true,
    );

    expect(list, hasLength(1));
    expect(list.first.assetCode, 'FE-A-101');
    expect(list.first.alertLabels, contains('Expiring soon'));
    expect(list.first.alertLabels, contains('Inspection due soon'));
    client.close();
  });

  test('recordInspection posts inspection details', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/fire-safety/fe-1/inspections');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['result'], 'needs_attention');
      expect(body['pressureStatus'], 'low');
      expect(body['sealIntact'], isFalse);
      return http.Response(
        jsonEncode(<String, dynamic>{'equipment': _sampleEquipmentJson()}),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final FireSafetyService service = FireSafetyService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'sec-token',
      ),
    );

    await service.recordInspection(
      'fe-1',
      result: InspectionResult.needsAttention,
      pressureStatus: 'low',
      sealIntact: false,
      accessible: true,
      notes: 'Schedule refill.',
    );
    client.close();
  });

  test('sendReminders returns notification count', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/fire-safety/send-reminders');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'remindersSent': 6,
          'flaggedEquipment': 3,
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final FireSafetyService service = FireSafetyService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    final int count = await service.sendReminders();
    expect(count, 6);
    client.close();
  });

  testWidgets('resident role sees access restricted view',
      (WidgetTester tester) async {
    final MockClient client = MockClient((http.Request request) async {
      fail('Resident must not access fire-safety API.');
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
          body: FireSafetyScreen(
            authService: authService,
            user: resident,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Access restricted'), findsOneWidget);
    expect(find.text('Add equipment'), findsNothing);
    client.close();
  });

  testWidgets('admin role sees KPI cards, reminders and equipment item',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/summary')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleSummaryJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'equipment': <Map<String, dynamic>>[_sampleEquipmentJson()],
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
          body: FireSafetyScreen(
            authService: authService,
            user: admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Fire safety & equipment'), findsOneWidget);
    expect(find.text('Add equipment'), findsOneWidget);
    expect(find.text('Send reminders'), findsOneWidget);
    expect(find.text('Lobby ABC Extinguisher (FE-A-101)'), findsOneWidget);
    client.close();
  });

  testWidgets('security role sees equipment without admin buttons',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/summary')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleSummaryJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'equipment': <Map<String, dynamic>>[_sampleEquipmentJson()],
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
        accessTokenProvider: () async => 'sec-token',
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
          body: FireSafetyScreen(
            authService: authService,
            user: guard,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lobby ABC Extinguisher (FE-A-101)'), findsOneWidget);
    expect(find.text('Add equipment'), findsNothing);
    expect(find.text('Send reminders'), findsNothing);
    client.close();
  });
}
