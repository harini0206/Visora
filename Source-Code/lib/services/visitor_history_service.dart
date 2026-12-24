import '../models/visitor_history_report.dart';
import '../models/visitor_pre_registration.dart';
import 'visora_api_client.dart';

class VisitorHistoryService {
  const VisitorHistoryService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<List<VisitorRecord>> loadVisitors({
    DateTime? from,
    DateTime? to,
    VisitorRequestStatus? status,
    String search = '',
  }) async {
    final Map<String, String> query = <String, String>{};
    if (from != null) query['from'] = from.toUtc().toIso8601String();
    if (to != null) query['to'] = to.toUtc().toIso8601String();
    if (status != null) query['status'] = status.value;
    if (search.trim().isNotEmpty) query['search'] = search.trim();
    final String queryString = Uri(queryParameters: query).query;
    final Map<String, dynamic> response = await _apiClient.get(
      'visitors${queryString.isEmpty ? '' : '?$queryString'}',
      authenticated: true,
    );
    final Object? rawVisitors = response['visitors'];
    if (rawVisitors is! List<dynamic>) {
      throw const VisoraApiException(
        'The server returned an invalid visitor history.',
      );
    }
    try {
      return rawVisitors.map(VisitorRecord.fromJson).toList(growable: false);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<VisitorReport> loadReport(String period) async {
    if (!['day', 'week', 'month'].contains(period)) {
      throw const VisoraApiException(
        'Choose a daily, weekly or monthly report.',
      );
    }
    final Map<String, dynamic> response = await _apiClient.get(
      'dashboard/reports?period=$period',
      authenticated: true,
    );
    try {
      return VisitorReport.fromJson(response);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
