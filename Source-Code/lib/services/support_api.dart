import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef SupportTokenProvider = Future<String?> Function();

class SupportApiException implements Exception {
  const SupportApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupportRequest {
  const SupportRequest({
    required this.id,
    required this.subject,
    required this.category,
    required this.description,
    required this.status,
    required this.createdAt,
    this.adminResponse = '',
    this.submitterName,
    this.submitterEmail,
    this.assigneeName,
  });

  final String id;
  final String subject;
  final String category;
  final String description;
  final String status;
  final DateTime? createdAt;
  final String adminResponse;
  final String? submitterName;
  final String? submitterEmail;
  final String? assigneeName;

  factory SupportRequest.fromJson(Map<String, dynamic> json) {
    final Object? submitter = json['submittedBy'];
    final Object? assignee = json['assignedTo'];
    final Map<String, dynamic>? submitterData =
        submitter is Map<String, dynamic> ? submitter : null;
    final Map<String, dynamic>? assigneeData = assignee is Map<String, dynamic>
        ? assignee
        : null;

    return SupportRequest(
      id: json['_id'] as String? ?? '',
      subject: json['subject'] as String? ?? '',
      category: json['category'] as String? ?? '',
      description: json['description'] as String? ?? '',
      status: json['status'] as String? ?? 'submitted',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      adminResponse: json['adminResponse'] as String? ?? '',
      submitterName: submitterData?['name'] as String?,
      submitterEmail: submitterData?['email'] as String?,
      assigneeName: assigneeData?['name'] as String?,
    );
  }
}

class SupportApi {
  SupportApi({
    http.Client? client,
    String? baseUrl,
    SupportTokenProvider? authTokenProvider,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _baseUrl = (baseUrl ?? _defaultBaseUrl()).replaceFirst(
         RegExp(r'/$'),
         '',
       ),
       _tokenProvider = authTokenProvider;

  final http.Client _client;
  final bool _ownsClient;
  final String _baseUrl;
  final SupportTokenProvider? _tokenProvider;

  static String _defaultBaseUrl() {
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

  Future<List<SupportRequest>> myRequests({
    String search = '',
    String status = 'all',
  }) async {
    final Map<String, String> query = <String, String>{};
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    if (status != 'all') query['status'] = status;
    final Map<String, dynamic> payload = await _send(
      'support-requests/mine',
      query: query,
    );
    return _parseRequests(payload);
  }

  Future<List<SupportRequest>> adminRequests({
    String search = '',
    String status = 'all',
  }) async {
    final Map<String, String> query = <String, String>{};
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    if (status != 'all') query['status'] = status;
    final Map<String, dynamic> payload = await _send(
      'support-requests/admin',
      query: query,
    );
    return _parseRequests(payload);
  }

  Future<SupportRequest> submit({
    required String subject,
    required String category,
    required String description,
  }) async {
    final Map<String, dynamic> payload = await _send(
      'support-requests',
      method: 'POST',
      body: <String, String>{
        'subject': subject.trim(),
        'category': category,
        'description': description.trim(),
      },
    );
    final Object? request = payload['request'];
    if (request is! Map<String, dynamic>) {
      throw const SupportApiException(
        'The server returned an invalid support request response.',
      );
    }
    return SupportRequest.fromJson(request);
  }

  Future<SupportRequest> update({
    required String id,
    required String status,
    required String adminResponse,
  }) async {
    final Map<String, dynamic> payload = await _send(
      'support-requests/$id',
      method: 'PATCH',
      body: <String, String>{'status': status, 'adminResponse': adminResponse},
    );
    final Object? request = payload['request'];
    if (request is! Map<String, dynamic>) {
      throw const SupportApiException(
        'The server returned an invalid support request response.',
      );
    }
    return SupportRequest.fromJson(request);
  }

  List<SupportRequest> _parseRequests(Map<String, dynamic> payload) {
    final Object? requests = payload['requests'];
    if (requests is! List<dynamic>) {
      throw const SupportApiException(
        'The server returned an invalid support request list.',
      );
    }
    return requests
        .whereType<Map<String, dynamic>>()
        .map(SupportRequest.fromJson)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> _send(
    String path, {
    String method = 'GET',
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final SupportTokenProvider? tokenProvider = _tokenProvider;
    if (tokenProvider == null) {
      throw const SupportApiException(
        'Sign in is required. Connect the Flutter authentication token provider '
        'to submit or view support requests.',
      );
    }
    final String? token = await tokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const SupportApiException(
        'Your session is missing or expired. Please sign in again.',
      );
    }

    final Uri uri = Uri.parse('$_baseUrl/$path')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
    final Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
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
      } else {
        response = await _client.get(uri, headers: headers);
      }
    } on http.ClientException catch (error) {
      throw SupportApiException(
        'Could not connect to the Visora support service: ${error.message}',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const SupportApiException(
        'The support service returned an unreadable response.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const SupportApiException(
        'The support service returned an invalid response.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SupportApiException(
        decoded['message'] as String? ??
            'Support request failed (${response.statusCode}).',
      );
    }
    return decoded;
  }
}
