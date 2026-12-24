import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:visora/services/parking_management_service.dart';
import 'package:visora/services/visora_api_client.dart';

void main() {
  test('loads authenticated parking slots from the backend', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.url.path, '/api/parking');
      expect(request.headers['Authorization'], 'Bearer session-token');
      return http.Response(
        jsonEncode(<String, Object>{
          'slots': <Object>[
            <String, Object>{
              'id': 'slot-1',
              'slotNumber': 'A-12',
              'active': true,
              'status': 'available',
            },
          ],
        }),
        200,
      );
    });
    final VisoraApiClient apiClient = VisoraApiClient(
      client: client,
      baseUrl: 'https://visora.test/api',
      accessTokenProvider: () async => 'session-token',
    );

    final slots = await ParkingManagementService(apiClient).loadSlots();

    expect(slots, hasLength(1));
    expect(slots.single.slotNumber, 'A-12');
    expect(slots.single.status.name, 'available');
    client.close();
  });
}
