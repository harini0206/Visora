import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/models/auth_user.dart';
import 'package:visora/models/emergency_alert.dart';
import 'package:visora/screens/emergency_sos_screen.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/emergency_alert_service.dart';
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

Map<String, dynamic> _sampleAlertJson({
  String id = 'sos-1',
  String status = 'active',
  String triggeredById = 'res-1',
}) =>
    <String, dynamic>{
      'id': id,
      'reference': 'SOS-20261226-AA11BB22',
      'type': 'medical',
      'severity': 'critical',
      'status': status,
      'message': 'Need urgent medical assistance.',
      'triggeredById': triggeredById,
      'triggeredByName': 'Resident One',
      'triggeredByRole': 'resident',
      'triggeredByUnit': 'A-101',
      'triggeredByPhone': '9876543210',
      'notificationsSentCount': 3,
      'currentLocation': <String, dynamic>{
        'id': 'loc-1',
        'label': 'Unit A-101',
        'latitude': 12.9716,
        'longitude': 77.5946,
        'recordedAt': '2026-12-26T02:30:00.000Z',
        'recordedByName': 'Resident One',
      },
      'locationHistory': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'loc-1',
          'label': 'Unit A-101',
          'latitude': 12.9716,
          'longitude': 77.5946,
          'recordedAt': '2026-12-26T02:30:00.000Z',
          'recordedByName': 'Resident One',
        },
      ],
      'createdAt': '2026-12-26T02:30:00.000Z',
      'history': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'h-1',
          'action': 'triggered',
          'status': 'active',
          'note': 'SOS triggered (Medical emergency) at Unit A-101.',
          'actorName': 'Resident One',
          'actorRole': 'resident',
          'createdAt': '2026-12-26T02:30:00.000Z',
        },
      ],
    };

Map<String, dynamic> _sampleSummaryJson() => <String, dynamic>{
      'active': 1,
      'acknowledged': 1,
      'responding': 0,
      'resolved': 4,
      'falseAlarm': 1,
      'criticalActive': 1,
      'total': 7,
    };

void main() {
  test('triggerSos posts type, location and GPS coordinates', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/emergency-alerts');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['type'], 'medical');
      expect(body['locationLabel'], 'Unit A-101');
      expect(body['latitude'], 12.9716);
      expect(body['longitude'], 77.5946);
      return http.Response(
        jsonEncode(<String, dynamic>{'alert': _sampleAlertJson()}),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final EmergencyAlertService service = EmergencyAlertService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'res-token',
      ),
    );

    final EmergencyAlert alert = await service.triggerSos(
      type: EmergencyType.medical,
      locationLabel: 'Unit A-101',
      message: 'Need urgent help.',
      latitude: 12.9716,
      longitude: 77.5946,
    );

    expect(alert.reference, 'SOS-20261226-AA11BB22');
    expect(alert.notificationsSentCount, 3);
    expect(alert.currentLocation.hasCoordinates, isTrue);
    client.close();
  });

  test('updateLocation posts live location ping', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/emergency-alerts/sos-1/location');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['label'], 'Block A Lobby');
      expect(body['latitude'], 12.972);
      expect(body['longitude'], 77.595);
      return http.Response(
        jsonEncode(<String, dynamic>{'alert': _sampleAlertJson()}),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final EmergencyAlertService service = EmergencyAlertService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'res-token',
      ),
    );

    await service.updateLocation(
      'sos-1',
      label: 'Block A Lobby',
      latitude: 12.972,
      longitude: 77.595,
    );
    client.close();
  });

  test('updateStatus patches alert status with note', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'PATCH');
      expect(request.url.path, '/api/emergency-alerts/sos-1/status');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['status'], 'responding');
      expect(body['note'], 'Guard dispatched.');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'alert': _sampleAlertJson(status: 'responding'),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final EmergencyAlertService service = EmergencyAlertService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'sec-token',
      ),
    );

    final EmergencyAlert updated = await service.updateStatus(
      'sos-1',
      status: EmergencyStatus.responding,
      note: 'Guard dispatched.',
    );
    expect(updated.status, EmergencyStatus.responding);
    client.close();
  });

  testWidgets('resident sees SOS trigger and own active alert',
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
          'alerts': <Map<String, dynamic>>[_sampleAlertJson()],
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
        accessTokenProvider: () async => 'res-token',
      ),
    );
    const AuthUser resident = AuthUser(
      id: 'res-1',
      name: 'Resident One',
      email: 'resident@visora.app',
      role: UserRole.resident,
      unit: 'A-101',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmergencySosScreen(
            authService: authService,
            user: resident,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Emergency & SOS'), findsOneWidget);
    expect(find.text('Trigger SOS'), findsOneWidget);
    expect(find.textContaining('SOS-20261226-AA11BB22'), findsOneWidget);
    expect(find.textContaining('GPS: 12.97160, 77.59460'), findsOneWidget);
    client.close();
  });

  testWidgets('admin can open alert detail and see response controls',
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
      if (request.url.path.endsWith('/sos-1')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'alert': _sampleAlertJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'alerts': <Map<String, dynamic>>[_sampleAlertJson()],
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
          body: EmergencySosScreen(
            authService: authService,
            user: admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('SOS-20261226-AA11BB22'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(OutlinedButton, 'Acknowledge'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Responding'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Resolve'), findsOneWidget);
    expect(find.text('Response history'), findsWidgets);
    client.close();
  });
}
