import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:visora/models/incident.dart';
import 'package:visora/services/incident_service.dart';
import 'package:visora/services/visora_api_client.dart';

void main() {
  test(
    'loads the requested incident page from the authenticated API',
    () async {
      final MockClient client = MockClient((http.Request request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/incidents');
        expect(request.url.queryParameters['page'], '2');
        expect(request.url.queryParameters['limit'], '10');
        expect(request.headers['Authorization'], 'Bearer resident-session');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'incidents': <Object>[],
            'pagination': <String, int>{
              'page': 2,
              'limit': 10,
              'total': 25,
              'totalPages': 3,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final IncidentService service = IncidentService(
        VisoraApiClient(
          client: client,
          baseUrl: 'https://visora.test/api',
          accessTokenProvider: () async => 'resident-session',
        ),
      );

      final IncidentPage page = await service.loadIncidents(page: 2, limit: 10);

      expect(page.page, 2);
      expect(page.limit, 10);
      expect(page.total, 25);
      expect(page.totalPages, 3);
      client.close();
    },
  );

  test('reports an incident through the authenticated backend API', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/incidents');
      expect(request.headers['Authorization'], 'Bearer resident-session');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['category'], 'security_concern');
      expect(body['location'], 'North entrance');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'incident': <String, dynamic>{
            'id': 'incident-1',
            'reference': 'INC-20261224-AB12CD34',
            'title': 'Unknown person at entrance',
            'description': 'A person attempted to enter without approval.',
            'category': 'security_concern',
            'location': 'North entrance',
            'reportedAt': '2026-12-24T03:00:00.000Z',
            'status': 'reported',
            'reportedBy': <String, dynamic>{
              'id': 'resident-1',
              'name': 'Resident One',
              'role': 'resident',
            },
            'history': <Object>[
              <String, Object>{
                'id': 'update-1',
                'status': 'reported',
                'note': 'Incident reported.',
                'changedByName': 'Resident One',
                'changedByRole': 'resident',
                'createdAt': '2026-12-24T03:00:00.000Z',
              },
            ],
          },
        }),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final IncidentService service = IncidentService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'resident-session',
      ),
    );

    final incident = await service.reportIncident(
      title: 'Unknown person at entrance',
      description: 'A person attempted to enter without approval.',
      category: 'security_concern',
      location: 'North entrance',
    );

    expect(incident.reference, 'INC-20261224-AB12CD34');
    expect(incident.status.value, 'reported');
    client.close();
  });
}
