import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef AccessTokenProvider = Future<String?> Function();

class VisoraApiException implements Exception {
  const VisoraApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class VisoraApiClient {
  VisoraApiClient({
    http.Client? client,
    String? baseUrl,
    AccessTokenProvider? accessTokenProvider,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _baseUrl = (baseUrl ?? defaultBaseUrl).replaceFirst(RegExp(r'/$'), ''),
       _tokenProvider = accessTokenProvider;

  final http.Client _client;
  final bool _ownsClient;
  final String _baseUrl;
  final AccessTokenProvider? _tokenProvider;

  static String get defaultBaseUrl {
    const configured = String.fromEnvironment('VISORA_API_URL');
    if (configured.isNotEmpty) return configured;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:5000/api';
    }
    return 'http://localhost:5000/api';
  }

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<Map<String, dynamic>> get(
    String path, {
    String? token,
    bool authenticated = false,
  }) {
    return _send(
      path,
      method: 'GET',
      token: token,
      authenticated: authenticated,
    );
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic> body = const <String, dynamic>{},
    String? token,
    bool authenticated = false,
  }) {
    return _send(
      path,
      method: 'POST',
      body: body,
      token: token,
      authenticated: authenticated,
    );
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic> body = const <String, dynamic>{},
    String? token,
    bool authenticated = false,
  }) {
    return _send(
      path,
      method: 'PATCH',
      body: body,
      token: token,
      authenticated: authenticated,
    );
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    String? token,
    bool authenticated = false,
  }) {
    return _send(
      path,
      method: 'DELETE',
      token: token,
      authenticated: authenticated,
    );
  }

  Future<Map<String, dynamic>> _send(
    String path, {
    required String method,
    Map<String, dynamic>? body,
    String? token,
    bool authenticated = false,
  }) async {
    String? accessToken = token;
    if (authenticated && accessToken == null) {
      accessToken = await _tokenProvider?.call();
    }
    if (authenticated && (accessToken == null || accessToken.trim().isEmpty)) {
      throw const VisoraApiException(
        'Your session is missing or expired. Please sign in again.',
        statusCode: 401,
      );
    }

    final Uri uri = Uri.parse('$_baseUrl/$path');
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      if (body != null) 'Content-Type': 'application/json',
    };
    late final http.Response response;
    try {
      if (method == 'POST') {
        response = await _client.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        );
      } else if (method == 'PATCH') {
        response = await _client.patch(
          uri,
          headers: headers,
          body: jsonEncode(body),
        );
      } else if (method == 'DELETE') {
        response = await _client.delete(uri, headers: headers);
      } else {
        response = await _client.get(uri, headers: headers);
      }
    } on http.ClientException catch (error) {
      throw VisoraApiException(
        'Could not connect to the Visora service: ${error.message}',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw VisoraApiException(
        'The Visora service returned an unreadable response '
        '(${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw VisoraApiException(
        'The Visora service returned an invalid response '
        '(${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw VisoraApiException(
        decoded['message'] as String? ??
            'The request failed (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }
}
