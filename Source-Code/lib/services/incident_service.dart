import '../models/incident.dart';
import 'visora_api_client.dart';

class IncidentService {
  const IncidentService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<IncidentPage> loadIncidents({
    String category = 'all',
    String status = 'all',
    String search = '',
    DateTime? from,
    DateTime? to,
    int page = 1,
    int limit = 20,
  }) async {
    final Map<String, String> query = <String, String>{
      if (category != 'all') 'category': category,
      if (status != 'all') 'status': status,
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final String queryString = Uri(queryParameters: query).query;
    final Map<String, dynamic> response = await _apiClient.get(
      'incidents${queryString.isEmpty ? '' : '?$queryString'}',
      authenticated: true,
    );
    try {
      return IncidentPage.fromJson(response);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<IncidentRecord> loadIncident(String id) async {
    final Map<String, dynamic> response = await _apiClient.get(
      'incidents/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return _parseIncident(response['incident']);
  }

  Future<IncidentRecord> reportIncident({
    required String title,
    required String description,
    required String category,
    required String location,
    String? attachment,
  }) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'incidents',
      body: <String, dynamic>{
        'title': title.trim(),
        'description': description.trim(),
        'category': category,
        'location': location.trim(),
        if (attachment != null) 'attachment': attachment,
      },
      authenticated: true,
    );
    return _parseIncident(response['incident']);
  }

  Future<IncidentRecord> updateIncident({
    required String id,
    required String status,
    required String note,
  }) async {
    final Map<String, dynamic> response = await _apiClient.patch(
      'incidents/${Uri.encodeComponent(id)}',
      body: <String, dynamic>{'status': status, 'note': note.trim()},
      authenticated: true,
    );
    return _parseIncident(response['incident']);
  }

  IncidentRecord _parseIncident(Object? value) {
    try {
      return IncidentRecord.fromJson(value);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
