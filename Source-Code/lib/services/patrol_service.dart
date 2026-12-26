import '../models/patrol.dart';
import 'visora_api_client.dart';

class PatrolService {
  const PatrolService(this._api);

  final VisoraApiClient _api;

  Future<PatrolDashboardSummary> loadDashboard() async {
    final Map<String, dynamic> response = await _api.get(
      'patrols/dashboard',
      authenticated: true,
    );
    return PatrolDashboardSummary.fromJson(response['summary']);
  }

  Future<List<PatrolGuardOption>> loadGuards() async {
    final Map<String, dynamic> response = await _api.get(
      'patrols/guards',
      authenticated: true,
    );
    final Object? rows = response['guards'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Guard list is missing.');
    }
    return rows.map(PatrolGuardOption.fromJson).toList(growable: false);
  }

  Future<List<PatrolCheckpoint>> loadCheckpoints({
    String search = '',
    String zone = 'all',
    String active = 'all',
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (zone != 'all' && zone.trim().isNotEmpty) 'zone': zone.trim(),
      if (active != 'all') 'active': active,
    };
    final String path = params.isEmpty
        ? 'patrols/checkpoints'
        : 'patrols/checkpoints?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['checkpoints'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Checkpoints are missing.');
    }
    return rows.map(PatrolCheckpoint.fromJson).toList(growable: false);
  }

  Future<PatrolCheckpoint> createCheckpoint({
    required String name,
    required String code,
    required String location,
    String zone = 'General',
    String description = '',
    int order = 0,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/checkpoints',
      authenticated: true,
      body: <String, dynamic>{
        'name': name.trim(),
        'code': code.trim(),
        'location': location.trim(),
        'zone': zone.trim().isEmpty ? 'General' : zone.trim(),
        'description': description.trim(),
        'order': order,
      },
    );
    return PatrolCheckpoint.fromJson(response['checkpoint']);
  }

  Future<PatrolCheckpoint> updateCheckpoint(
    String id, {
    String? name,
    String? code,
    String? location,
    String? zone,
    String? description,
    int? order,
    bool? active,
    bool? regenerateQr,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'name': ?name?.trim(),
      'code': ?code?.trim(),
      'location': ?location?.trim(),
      'zone': ?zone?.trim(),
      'description': ?description?.trim(),
      'order': ?order,
      'active': ?active,
      'regenerateQr': ?regenerateQr,
    };
    final Map<String, dynamic> response = await _api.patch(
      'patrols/checkpoints/${Uri.encodeComponent(id)}',
      authenticated: true,
      body: body,
    );
    return PatrolCheckpoint.fromJson(response['checkpoint']);
  }

  Future<void> deleteCheckpoint(String id) async {
    await _api.delete(
      'patrols/checkpoints/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
  }

  Future<List<PatrolSchedule>> loadPatrols({
    String search = '',
    String status = 'all',
    String guardId = 'all',
    DateTime? from,
    DateTime? to,
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status != 'all') 'status': status,
      if (guardId != 'all' && guardId.trim().isNotEmpty)
        'guardId': guardId.trim(),
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final String path = params.isEmpty
        ? 'patrols'
        : 'patrols?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['patrols'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Patrol schedules are missing.');
    }
    return rows.map(PatrolSchedule.fromJson).toList(growable: false);
  }

  Future<PatrolSchedule> loadPatrol(String id) async {
    final Map<String, dynamic> response = await _api.get(
      'patrols/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolSchedule> createPatrol({
    required String title,
    String description = '',
    required String assignedGuardId,
    required DateTime scheduledStart,
    required DateTime scheduledEnd,
    String recurrence = 'once',
    required List<String> checkpointIds,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols',
      authenticated: true,
      body: <String, dynamic>{
        'title': title.trim(),
        'description': description.trim(),
        'assignedGuardId': assignedGuardId,
        'scheduledStart': scheduledStart.toUtc().toIso8601String(),
        'scheduledEnd': scheduledEnd.toUtc().toIso8601String(),
        'recurrence': recurrence,
        'checkpointIds': checkpointIds,
      },
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolSchedule> updatePatrol(
    String id, {
    String? title,
    String? description,
    String? assignedGuardId,
    DateTime? scheduledStart,
    DateTime? scheduledEnd,
    String? recurrence,
    String? status,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      'title': ?title?.trim(),
      'description': ?description?.trim(),
      'assignedGuardId': ?assignedGuardId,
      if (scheduledStart != null)
        'scheduledStart': scheduledStart.toUtc().toIso8601String(),
      if (scheduledEnd != null)
        'scheduledEnd': scheduledEnd.toUtc().toIso8601String(),
      'recurrence': ?recurrence,
      'status': ?status,
    };
    final Map<String, dynamic> response = await _api.patch(
      'patrols/${Uri.encodeComponent(id)}',
      authenticated: true,
      body: body,
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<void> deletePatrol(String id) async {
    await _api.delete(
      'patrols/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
  }

  Future<PatrolSchedule> startPatrol(String id) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/${Uri.encodeComponent(id)}/start',
      authenticated: true,
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolSchedule> verifyCheckpoint(
    String patrolId, {
    String? qrToken,
    String? checkpointCode,
    String notes = '',
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/${Uri.encodeComponent(patrolId)}/verify-checkpoint',
      authenticated: true,
      body: <String, dynamic>{
        if (qrToken != null && qrToken.trim().isNotEmpty)
          'qrToken': qrToken.trim(),
        if (checkpointCode != null && checkpointCode.trim().isNotEmpty)
          'checkpointCode': checkpointCode.trim(),
        if (notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolSchedule> skipCheckpoint(
    String patrolId, {
    required String checkpointId,
    required String notes,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/${Uri.encodeComponent(patrolId)}/skip-checkpoint',
      authenticated: true,
      body: <String, dynamic>{
        'checkpointId': checkpointId,
        'notes': notes.trim(),
      },
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolSchedule> completePatrol(String id) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/${Uri.encodeComponent(id)}/complete',
      authenticated: true,
    );
    return PatrolSchedule.fromJson(response['patrol']);
  }

  Future<PatrolIncidentResult> reportPatrolIncident(
    String patrolId, {
    String? checkpointId,
    required String title,
    required String description,
    required String category,
    String? location,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'patrols/${Uri.encodeComponent(patrolId)}/incidents',
      authenticated: true,
      body: <String, dynamic>{
        if (checkpointId != null && checkpointId.isNotEmpty)
          'checkpointId': checkpointId,
        'title': title.trim(),
        'description': description.trim(),
        'category': category,
        if (location != null && location.trim().isNotEmpty)
          'location': location.trim(),
      },
    );
    final Map<String, dynamic>? incident =
        response['incident'] as Map<String, dynamic>?;
    return PatrolIncidentResult(
      patrol: PatrolSchedule.fromJson(response['patrol']),
      incidentReference: incident?['reference'] as String? ?? '',
      incidentTitle: incident?['title'] as String? ?? title.trim(),
    );
  }
}
