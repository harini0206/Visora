import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:visora/models/visitor_pre_registration.dart';
import 'package:visora/models/visitor_qr_pass.dart';
import 'package:visora/services/visora_api_client.dart';
import 'package:visora/services/visitor_qr_pass_service.dart';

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
  const String token = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ';
  const Map<String, dynamic> visitor = <String, dynamic>{
    'id': 'visitor-1',
    'name': 'Alex Morgan',
    'phone': '+1 555 010 2040',
    'purpose': 'Family visit',
    'unit': 'A-204',
    'residentName': 'Maya Patel',
    'scheduledAt': '2027-01-05T15:00:00.000Z',
    'expectedDepartureAt': '2027-01-05T17:00:00.000Z',
    'status': 'approved',
  };

  test('generates a QR pass from the authenticated backend response', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.method, 'POST');
      expect(
        request.url.path,
        '/api/visitors/pre-registrations/request-1/pass',
      );
      expect(request.headers['Authorization'], 'Bearer resident-token');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'pass': <String, dynamic>{
            'token': token,
            'validFrom': visitor['scheduledAt'],
            'validUntil': visitor['expectedDepartureAt'],
            'approvalStatus': 'approved',
            'visitor': visitor,
          },
        }),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorQrPassService service = VisitorQrPassService(
      VisoraApiClient(
        client: httpClient,
        baseUrl: 'http://localhost:5000/api',
        accessTokenProvider: () async => 'resident-token',
      ),
    );

    final VisitorQrPass pass = await service.generatePass('request-1');

    expect(pass.token, token);
    expect(pass.visitor.name, 'Alex Morgan');
    expect(pass.visitor.phone, '+1 555 010 2040');
    expect(pass.visitor.status, VisitorRequestStatus.approved);
    expect(pass.displayStatus, VisitorPassDisplayStatus.approved);
    httpClient.close();
  });

  test('marks checked-out passes used and elapsed passes expired', () {
    final DateTime now = DateTime.now();
    final VisitorQrDetails details = VisitorQrDetails(
      id: 'visitor-1',
      name: 'Alex Morgan',
      phone: null,
      purpose: 'Family visit',
      unit: 'A-204',
      residentName: 'Maya Patel',
      arrivalAt: DateTime.utc(2027, 1, 5, 15),
      departureAt: DateTime.utc(2027, 1, 5, 17),
      status: VisitorRequestStatus.checkedOut,
    );
    final VisitorQrPass usedPass = VisitorQrPass(
      token: token,
      validFrom: now.subtract(const Duration(hours: 1)),
      validUntil: now.add(const Duration(hours: 1)),
      approvalStatus: 'approved',
      visitor: details,
    );
    final VisitorQrPass expiredPass = VisitorQrPass(
      token: token,
      validFrom: now.subtract(const Duration(hours: 2)),
      validUntil: now.subtract(const Duration(minutes: 1)),
      approvalStatus: 'approved',
      visitor: VisitorQrDetails(
        id: 'visitor-1',
        name: 'Alex Morgan',
        phone: null,
        purpose: 'Family visit',
        unit: 'A-204',
        residentName: 'Maya Patel',
        arrivalAt: DateTime.utc(2027, 1, 5, 15),
        departureAt: DateTime.utc(2027, 1, 5, 17),
        status: VisitorRequestStatus.approved,
      ),
    );

    expect(usedPass.displayStatus, VisitorPassDisplayStatus.used);
    expect(expiredPass.displayStatus, VisitorPassDisplayStatus.expired);
  });

  test(
    'refreshes an issued pass status without requesting another token',
    () async {
      final _FakeHttpClient httpClient = _FakeHttpClient((
        http.BaseRequest request,
      ) async {
        expect(request.method, 'GET');
        expect(
          request.url.path,
          '/api/visitors/pre-registrations/request-1/pass-status',
        );
        expect(request.headers['Authorization'], 'Bearer resident-token');
        return http.Response(
          jsonEncode(<String, dynamic>{'status': 'checked-out'}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final VisitorQrPassService service = VisitorQrPassService(
        VisoraApiClient(
          client: httpClient,
          baseUrl: 'http://localhost:5000/api',
          accessTokenProvider: () async => 'resident-token',
        ),
      );

      final VisitorRequestStatus status = await service.loadPassStatus(
        'request-1',
      );

      expect(status, VisitorRequestStatus.checkedOut);
      httpClient.close();
    },
  );

  test(
    'validates a pass through the backend before enabling its action',
    () async {
      final _FakeHttpClient httpClient = _FakeHttpClient((
        http.BaseRequest request,
      ) async {
        expect(request.url.path, '/api/visitors/qr/validate');
        final Map<String, dynamic> body =
            jsonDecode((request as http.Request).body) as Map<String, dynamic>;
        expect(body['token'], token);
        return http.Response(
          jsonEncode(<String, dynamic>{
            'visitor': visitor,
            'approvalStatus': 'approved',
            'nextAction': 'check-in',
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });
      final VisitorQrPassService service = VisitorQrPassService(
        VisoraApiClient(
          client: httpClient,
          baseUrl: 'http://localhost:5000/api',
          accessTokenProvider: () async => 'security-token',
        ),
      );

      final VisitorQrValidation result = await service.validateToken(token);

      expect(result.visitor.status, VisitorRequestStatus.approved);
      expect(result.nextAction, VisitorQrAction.checkIn);
      httpClient.close();
    },
  );

  test('records the next pass action only after a backend response', () async {
    final _FakeHttpClient httpClient = _FakeHttpClient((
      http.BaseRequest request,
    ) async {
      expect(request.url.path, '/api/visitors/qr/action');
      final Map<String, dynamic> body =
          jsonDecode((request as http.Request).body) as Map<String, dynamic>;
      expect(body['token'], token);
      expect(body['action'], 'check-out');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'visitor': <String, dynamic>{...visitor, 'status': 'checked-out'},
          'approvalStatus': 'approved',
          'nextAction': null,
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final VisitorQrPassService service = VisitorQrPassService(
      VisoraApiClient(
        client: httpClient,
        baseUrl: 'http://localhost:5000/api',
        accessTokenProvider: () async => 'security-token',
      ),
    );

    final VisitorQrValidation result = await service.performAction(
      token: token,
      action: VisitorQrAction.checkOut,
    );

    expect(result.visitor.status, VisitorRequestStatus.checkedOut);
    expect(result.nextAction, isNull);
    httpClient.close();
  });
}
