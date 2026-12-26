import '../models/visitor_security_record.dart';
import 'visora_api_client.dart';

class VisitorSecurityService {
  const VisitorSecurityService(this._api);

  final VisoraApiClient _api;

  Future<VisitorSecurityListResult> loadWithSummary({
    String search = '',
    String status = 'all',
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (status != 'all') 'status': status,
    };
    final String path = params.isEmpty
        ? 'visitor-security'
        : 'visitor-security?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response = await _api.get(
      path,
      authenticated: true,
    );
    final Object? rows = response['records'];
    if (rows is! List<dynamic>) {
      throw const VisoraApiException('Visitor security records are missing.');
    }
    final List<VisitorSecurityRecord> records =
        rows.map(VisitorSecurityRecord.fromJson).toList(growable: false);
    final VisitorSecuritySummary summary = VisitorSecuritySummary.fromJson(
      response['summary'],
      fallbackRecords: records,
    );
    return VisitorSecurityListResult(records: records, summary: summary);
  }

  Future<List<VisitorSecurityRecord>> load({
    String search = '',
    String status = 'all',
  }) async {
    final VisitorSecurityListResult result = await loadWithSummary(
      search: search,
      status: status,
    );
    return result.records;
  }

  Future<VisitorSecurityRecord> save({
    String? id,
    required String visitorName,
    required String phone,
    required String reason,
    required String status,
    String? photo,
    bool includePhoto = false,
    String? reviewNote,
  }) async {
    final String trimmedNote = reviewNote?.trim() ?? '';
    final Map<String, dynamic> body = <String, dynamic>{
      'visitorName': visitorName.trim(),
      'phone': phone.trim(),
      'reason': reason.trim(),
      'status': status,
      if (includePhoto || (id == null && photo != null)) 'photo': photo,
      if (trimmedNote.isNotEmpty) 'reviewNote': trimmedNote,
    };
    final Map<String, dynamic> response = id == null
        ? await _api.post('visitor-security', body: body, authenticated: true)
        : await _api.patch(
            'visitor-security/${Uri.encodeComponent(id)}',
            body: body,
            authenticated: true,
          );
    return VisitorSecurityRecord.fromJson(response['record']);
  }

  Future<VisitorSecurityRecord> updateStatus(
    String id,
    String status, {
    String? reviewNote,
  }) async {
    final String trimmedNote = reviewNote?.trim() ?? '';
    final Map<String, dynamic> body = <String, dynamic>{
      'status': status,
      if (trimmedNote.isNotEmpty) 'reviewNote': trimmedNote,
    };
    final Map<String, dynamic> response = await _api.patch(
      'visitor-security/${Uri.encodeComponent(id)}',
      body: body,
      authenticated: true,
    );
    return VisitorSecurityRecord.fromJson(response['record']);
  }

  Future<VisitorSecurityRecord> review(String id, {String? reviewNote}) async {
    final String trimmedNote = reviewNote?.trim() ?? '';
    final Map<String, dynamic> body = <String, dynamic>{
      if (trimmedNote.isNotEmpty) 'reviewNote': trimmedNote,
    };
    final Map<String, dynamic> response = await _api.patch(
      'visitor-security/${Uri.encodeComponent(id)}',
      body: body,
      authenticated: true,
    );
    return VisitorSecurityRecord.fromJson(response['record']);
  }

  Future<VisitorSecurityRecord> loadRecord(String id) async {
    final Map<String, dynamic> response = await _api.get(
      'visitor-security/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
    return VisitorSecurityRecord.fromJson(response['record']);
  }

  Future<List<VisitorSecurityAudit>> loadAudit({
    String search = '',
    String action = 'all',
    String? recordId,
  }) async {
    final Map<String, String> params = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (action != 'all') 'action': action,
      if (recordId != null && recordId.trim().isNotEmpty)
        'recordId': recordId.trim(),
    };
    final String path = params.isEmpty
        ? 'visitor-security/audit'
        : 'visitor-security/audit?${Uri(queryParameters: params).query}';
    final Map<String, dynamic> response = await _api.get(
      path,
      authenticated: true,
    );
    final Object? entries = response['audit'];
    if (entries is! List<dynamic>) {
      throw const VisoraApiException('Visitor security audit log is missing.');
    }
    return entries.map(VisitorSecurityAudit.fromJson).toList(growable: false);
  }

  Future<void> remove(String id) async {
    await _api.delete(
      'visitor-security/${Uri.encodeComponent(id)}',
      authenticated: true,
    );
  }
}
