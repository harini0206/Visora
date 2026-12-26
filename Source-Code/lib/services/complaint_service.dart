import '../models/complaint.dart';
import 'visora_api_client.dart';

class ComplaintService {
  const ComplaintService(this._api);

  final VisoraApiClient _api;

  Future<ComplaintSummary> loadSummary() async {
    final Map<String, dynamic> response = await _api.get(
      'complaints/summary',
      authenticated: true,
    );
    return ComplaintSummary.fromJson(response['summary']);
  }

  Future<List<ComplaintStaffOption>> loadStaff() async {
    final Map<String, dynamic> response = await _api.get(
      'complaints/staff',
      authenticated: true,
    );
    final Object? rows = response['staff'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Staff list is missing.');
    }
    return rows.map(ComplaintStaffOption.fromJson).toList(growable: false);
  }

  Future<List<ComplaintRecord>> loadComplaints({
    String search = '',
    String category = 'all',
    String priority = 'all',
    String status = 'all',
    String scope = 'all',
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (category != 'all') 'category': category,
      if (priority != 'all') 'priority': priority,
      if (status != 'all') 'status': status,
      if (scope != 'all') 'scope': scope,
    };
    final String path = params.isEmpty
        ? 'complaints'
        : 'complaints?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response =
        await _api.get(path, authenticated: true);
    final Object? rows = response['complaints'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Complaints are missing.');
    }
    return rows.map(ComplaintRecord.fromJson).toList(growable: false);
  }

  Future<ComplaintRecord> loadComplaint(String id) async {
    final Map<String, dynamic> response = await _api.get(
      'complaints/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }

  Future<ComplaintRecord> submitComplaint({
    required String title,
    required String description,
    required ComplaintCategory category,
    required ComplaintPriority priority,
    String location = '',
    String? attachment,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'complaints',
      authenticated: true,
      body: <String, dynamic>{
        'title': title.trim(),
        'description': description.trim(),
        'category': category.value,
        'priority': priority.value,
        'location': location.trim(),
        'attachment': ?attachment,
      },
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }

  Future<ComplaintRecord> assignComplaint(
    String id, {
    required String assigneeId,
    String note = '',
  }) async {
    final Map<String, dynamic> response = await _api.patch(
      'complaints/${Uri.encodeComponent(id)}/assign',
      authenticated: true,
      body: <String, dynamic>{
        'assigneeId': assigneeId,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }

  Future<ComplaintRecord> updateStatus(
    String id, {
    ComplaintStatus? status,
    ComplaintPriority? priority,
    String note = '',
  }) async {
    final String? statusValue = status?.value;
    final String? priorityValue = priority?.value;
    final Map<String, dynamic> response = await _api.patch(
      'complaints/${Uri.encodeComponent(id)}/status',
      authenticated: true,
      body: <String, dynamic>{
        'status': ?statusValue,
        'priority': ?priorityValue,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }

  Future<ComplaintRecord> addResponse(
    String id, {
    required String message,
    bool isInternal = false,
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'complaints/${Uri.encodeComponent(id)}/responses',
      authenticated: true,
      body: <String, dynamic>{
        'message': message.trim(),
        'isInternal': isInternal,
      },
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }

  Future<ComplaintRecord> submitFeedback(
    String id, {
    required int rating,
    String comment = '',
  }) async {
    final Map<String, dynamic> response = await _api.post(
      'complaints/${Uri.encodeComponent(id)}/feedback',
      authenticated: true,
      body: <String, dynamic>{
        'rating': rating,
        if (comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
    return ComplaintRecord.fromJson(response['complaint']);
  }
}
