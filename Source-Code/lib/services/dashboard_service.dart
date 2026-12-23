import '../models/dashboard_snapshot.dart';
import 'visora_api_client.dart';

class DashboardService {
  const DashboardService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<DashboardSnapshot> load() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'dashboard',
      authenticated: true,
    );
    try {
      return DashboardSnapshot.fromJson(response);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
