import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:visora/models/auth_user.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/visora_api_client.dart';

class _InMemoryTokenStorage implements AuthTokenStorage {
  String? token;

  @override
  Future<void> deleteToken() async {
    token = null;
  }

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String value) async {
    token = value;
  }
}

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
  const Map<String, dynamic> userJson = <String, dynamic>{
    '_id': 'user-1',
    'name': 'Ari Resident',
    'email': 'ari@example.com',
    'role': 'resident',
    'unit': 'A-12',
  };

  test('sign in stores the server JWT and role', () async {
    final _InMemoryTokenStorage storage = _InMemoryTokenStorage();
    final _FakeHttpClient httpClient = _FakeHttpClient(
      (http.BaseRequest request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/auth/login');
        final Map<String, dynamic> body =
            jsonDecode((request as http.Request).body) as Map<String, dynamic>;
        expect(body['email'], 'ari@example.com');
        return http.Response(
          jsonEncode(<String, dynamic>{'token': 'signed-jwt', 'user': userJson}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      },
    );
    final VisoraApiClient apiClient = VisoraApiClient(
      client: httpClient,
      baseUrl: 'http://localhost:5000/api',
    );
    final AuthService auth = AuthService(
      tokenStorage: storage,
      apiClient: apiClient,
    );

    await auth.signIn(email: ' Ari@Example.com ', password: 'password123');

    expect(storage.token, 'signed-jwt');
    expect(auth.currentUser?.role, UserRole.resident);
    expect(auth.currentUser?.unit, 'A-12');
    auth.dispose();
    httpClient.close();
  });

  test('session restoration validates the stored JWT through /auth/me', () async {
    final _InMemoryTokenStorage storage = _InMemoryTokenStorage()
      ..token = 'stored-jwt';
    final _FakeHttpClient httpClient = _FakeHttpClient(
      (http.BaseRequest request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/auth/me');
        expect(request.headers['Authorization'], 'Bearer stored-jwt');
        return http.Response(
          jsonEncode(<String, dynamic>{'user': userJson}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      },
    );
    final VisoraApiClient apiClient = VisoraApiClient(
      client: httpClient,
      baseUrl: 'http://localhost:5000/api',
    );
    final AuthService auth = AuthService(
      tokenStorage: storage,
      apiClient: apiClient,
    );

    await auth.restoreSession();

    expect(auth.currentUser?.id, 'user-1');
    expect(auth.isRestoring, isFalse);
    auth.dispose();
    httpClient.close();
  });
}
