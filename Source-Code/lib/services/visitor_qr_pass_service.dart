import '../models/visitor_qr_pass.dart';
import '../models/visitor_pre_registration.dart';
import 'visora_api_client.dart';

class VisitorQrPassService {
  const VisitorQrPassService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<VisitorQrPass> generatePass(String requestId) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'visitors/pre-registrations/${Uri.encodeComponent(requestId)}/pass',
      authenticated: true,
    );
    try {
      return VisitorQrPass.fromJson(response['pass']);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<VisitorRequestStatus> loadPassStatus(String requestId) async {
    final Map<String, dynamic> response = await _apiClient.get(
      'visitors/pre-registrations/${Uri.encodeComponent(requestId)}/pass-status',
      authenticated: true,
    );
    try {
      return VisitorRequestStatus.parse(response['status']);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<VisitorQrValidation> validateToken(String token) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'visitors/qr/validate',
      authenticated: true,
      body: <String, dynamic>{'token': token},
    );
    return _readValidation(response);
  }

  Future<VisitorQrValidation> performAction({
    required String token,
    required VisitorQrAction action,
  }) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'visitors/qr/action',
      authenticated: true,
      body: <String, dynamic>{'token': token, 'action': action.value},
    );
    return _readValidation(response);
  }

  VisitorQrValidation _readValidation(Map<String, dynamic> response) {
    try {
      return VisitorQrValidation.fromJson(response);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
