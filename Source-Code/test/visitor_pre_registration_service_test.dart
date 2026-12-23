import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:visora/models/visitor_pre_registration.dart';
import 'package:visora/services/visora_api_client.dart';
import 'package:visora/services/visitor_pre_registration_service.dart';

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
  const Map<String, dynamic> resident = <String, dynamic>{
    '_id': 'resident-1',
    'name': 'Maya Patel',
    'unit': 'A-204',
  };

  Map<String, dynamic> visitorJson({
    String status = 'pending',
    String id = 'visitor-1',
  }) {
    return <String, dynamic>{
      '_id': id,
      'name': 'Alex Morgan',
      'phone': '+1 555 000 1234',
      'purpose': 'Family visit',
      'unit': 'A-204',
      'resident': resident,
      'scheduledAt': '2027-01-05T15:00:00.000Z',
      'expectedDepartureAt': '2027-01-05T17:00:00.000Z',
      'status': status,
    };
  }

  test('submits a pre-registration with authenticated UTC schedule', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/visitors/pre-registrations');
      expect(request.headers['Authorization'], 'Bearer resident-token');
      final Map<String, dynamic> body =
          jsonDecode((request as http.Request).body) as Map<String, dynamic>;
      expect(body['scheduledAt'], '2027-01-05T15:00:00.000Z');
      expect(body['expectedDepartureAt'], '2027-01-05T17:00:00.000Z');
      return http.Response(
        jsonEncode(<String, dynamic>{'visitor': visitorJson()}),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisoraApiClient apiClient = VisoraApiClient(
      client: httpClient,
      baseUrl: 'http://localhost:5000/api',
      accessTokenProvider: () async => 'resident-token',
    );
    final VisitorPreRegistrationService service = VisitorPreRegistrationService(
      apiClient,
    );

    final VisitorPreRegistration request = await service.createRequest(
      name: ' Alex Morgan ',
      phone: '+1 555 000 1234',
      purpose: ' Family visit ',
      arrivalAt: DateTime.utc(2027, 1, 5, 15),
      departureAt: DateTime.utc(2027, 1, 5, 17),
    );

    expect(request.status, VisitorRequestStatus.pending);
    expect(request.residentName, 'Maya Patel');
    expect(request.unit, 'A-204');
    httpClient.close();
  });

  test('admin decision uses the dedicated request endpoint', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'PATCH');
      expect(
        request.url.path,
        '/api/visitors/pre-registrations/visitor-1/decision',
      );
      final Map<String, dynamic> body =
          jsonDecode((request as http.Request).body) as Map<String, dynamic>;
      expect(body['status'], 'approved');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'visitor': visitorJson(status: 'approved'),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisoraApiClient apiClient = VisoraApiClient(
      client: httpClient,
      baseUrl: 'http://localhost:5000/api',
      accessTokenProvider: () async => 'admin-token',
    );
    final VisitorPreRegistrationService service = VisitorPreRegistrationService(
      apiClient,
    );

    final VisitorPreRegistration request = await service.decideRequest(
      requestId: 'visitor-1',
      status: VisitorRequestStatus.approved,
    );

    expect(request.status, VisitorRequestStatus.approved);
    httpClient.close();
  });
}
