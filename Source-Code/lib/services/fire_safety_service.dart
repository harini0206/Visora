import '../models/fire_equipment.dart';
import 'visora_api_client.dart';

class FireSafetyService {
  const FireSafetyService(this._api);

  final VisoraApiClient _api;

  Future<FireSafetySummary> loadSummary() async {
    final Map<String, dynamic> response = await _api.get(
      'fire-safety/summary',
      authenticated: true,
    );
    return FireSafetySummary.fromJson(response['summary']);
  }

  Future<List<FireEquipment>> loadEquipment({
    String search = '',
    String status = 'all',
    String type = 'all',
    String zone = 'all',
    bool alertsOnly = false,
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status != 'all') 'status': status,
      if (type != 'all') 'type': type,
      if (zone != 'all' && zone.trim().isNotEmpty) 'zone': zone.trim(),
      if (alertsOnly) 'alertsOnly': 'true',
    };
    final String path = params.isEmpty
        ? 'fire-safety'
        : 'fire-safety?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['equipment'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Fire safety equipment list is missing.');
    }
    return rows.map(FireEquipment.fromJson).toList(growable: false);
  }

  Future<FireEquipment> loadEquipmentItem(String id) async {
    final Map<String, dynamic> response = await _api.get(
      'fire-safety/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return FireEquipment.fromJson(response['equipment']);
  }

  Future<List<FireInspectionRecord>> loadInspections({
    String search = '',
    String result = 'all',
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (result != 'all') 'result': result,
    };
    final String path = params.isEmpty
        ? 'fire-safety/inspections'
        : 'fire-safety/inspections?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['inspections'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Inspection history is missing.');
    }
    return rows.map(FireInspectionRecord.fromJson).toList(growable: false);
  }

  Future<FireEquipment> saveEquipment({
    String? id,
    required String assetCode,
    required String name,
    required FireEquipmentType type,
    required String location,
    required FireSafetyStatus status,
    required DateTime installedAt,
    DateTime? expiryDate,
    bool includeExpiryDate = true,
    int inspectionFrequencyDays = 90,
    String capacity = '',
    String manufacturer = '',
    String modelNumber = '',
    String serialNumber = '',
    String building = '',
    String floor = '',
    String zone = 'General',
    String notes = '',
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'assetCode': assetCode.trim(),
      'name': name.trim(),
      'type': type.value,
      'location': location.trim(),
      'status': status.value,
      'installedAt': installedAt.toUtc().toIso8601String(),
      if (includeExpiryDate) 'expiryDate': expiryDate?.toUtc().toIso8601String(),
      'inspectionFrequencyDays': inspectionFrequencyDays,
      'capacity': capacity.trim(),
      'manufacturer': manufacturer.trim(),
      'modelNumber': modelNumber.trim(),
      'serialNumber': serialNumber.trim(),
      'building': building.trim(),
      'floor': floor.trim(),
      'zone': zone.trim().isEmpty ? 'General' : zone.trim(),
      'notes': notes.trim(),
    };
    final Map<String, dynamic> response = id == null
        ? await _api.post('fire-safety', authenticated: true, body: body)
        : await _api.patch(
            'fire-safety/${Uri.encodeComponent(id)}',
            authenticated: true,
            body: body,
          );
    return FireEquipment.fromJson(response['equipment']);
  }

  Future<FireEquipment> recordInspection(
    String equipmentId, {
    required InspectionResult result,
    required String pressureStatus,
    required bool sealIntact,
    required bool accessible,
    String notes = '',
    DateTime? nextInspectionDue,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'fire-safety/${Uri.encodeComponent(equipmentId)}/inspections',
      authenticated: true,
      body: <String, dynamic>{
        'result': result.value,
        'pressureStatus': pressureStatus,
        'sealIntact': sealIntact,
        'accessible': accessible,
        'notes': notes.trim(),
        if (nextInspectionDue != null)
          'nextInspectionDue': nextInspectionDue.toUtc().toIso8601String(),
      },
    );
    return FireEquipment.fromJson(response['equipment']);
  }

  Future<int> sendReminders() async {
    final Map<String, dynamic> response = await _api.post(
      'fire-safety/send-reminders',
      authenticated: true,
    );
    return (response['remindersSent'] as num?)?.toInt() ?? 0;
  }

  Future<void> deleteEquipment(String id) async {
    await _api.delete(
      'fire-safety/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
  }
}
