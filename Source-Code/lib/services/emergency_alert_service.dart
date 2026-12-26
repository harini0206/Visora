import '../models/emergency_alert.dart';
import 'visora_api_client.dart';

class EmergencyAlertService {
  const EmergencyAlertService(this._api);

  final VisoraApiClient _api;

  Future<EmergencyAlertSummary> loadSummary() async {
    final Map<String, dynamic> response = await _api.get(
      'emergency-alerts/summary',
      authenticated: true,
    );
    return EmergencyAlertSummary.fromJson(response['summary']);
  }

  Future<List<EmergencyAlert>> loadAlerts({
    String search = '',
    String status = 'all',
    String type = 'all',
    String scope = 'all',
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status != 'all') 'status': status,
      if (type != 'all') 'type': type,
      if (scope != 'all') 'scope': scope,
    };
    final String path = params.isEmpty
        ? 'emergency-alerts'
        : 'emergency-alerts?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['alerts'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Emergency alerts are missing.');
    }
    return rows.map(EmergencyAlert.fromJson).toList(growable: false);
  }

  Future<EmergencyAlert> loadAlert(String id) async {
    final Map<String, dynamic> response = await _api.get(
      'emergency-alerts/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return EmergencyAlert.fromJson(response['alert']);
  }

  Future<EmergencyAlert> triggerSos({
    required EmergencyType type,
    required String locationLabel,
    String message = '',
    double? latitude,
    double? longitude,
    double? accuracyMeters,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'emergency-alerts',
      authenticated: true,
      body: <String, dynamic>{
        'type': type.value,
        'locationLabel': locationLabel.trim(),
        if (message.trim().isNotEmpty) 'message': message.trim(),
        'latitude': ?latitude,
        'longitude': ?longitude,
        'accuracyMeters': ?accuracyMeters,
      },
    );
    return EmergencyAlert.fromJson(response['alert']);
  }

  Future<EmergencyAlert> updateLocation(
    String alertId, {
    required String label,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'emergency-alerts/${Uri.encodeComponent(alertId)}/location',
      authenticated: true,
      body: <String, dynamic>{
        'label': label.trim(),
        'latitude': ?latitude,
        'longitude': ?longitude,
        'accuracyMeters': ?accuracyMeters,
      },
    );
    return EmergencyAlert.fromJson(response['alert']);
  }

  Future<EmergencyAlert> updateStatus(
    String alertId, {
    required EmergencyStatus status,
    String note = '',
  }) async {
    final Map<String, dynamic> response = await _api.patch(
      'emergency-alerts/${Uri.encodeComponent(alertId)}/status',
      authenticated: true,
      body: <String, dynamic>{
        'status': status.value,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return EmergencyAlert.fromJson(response['alert']);
  }

  Future<EmergencyAlert> addNote(String alertId, String note) async {
    final Map<String, dynamic> response = await _api.post(
      'emergency-alerts/${Uri.encodeComponent(alertId)}/notes',
      authenticated: true,
      body: <String, dynamic>{'note': note.trim()},
    );
    return EmergencyAlert.fromJson(response['alert']);
  }
}
