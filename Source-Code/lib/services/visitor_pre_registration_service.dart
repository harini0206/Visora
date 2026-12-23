import '../models/visitor_pre_registration.dart';
import 'visora_api_client.dart';

class VisitorPreRegistrationService {
  const VisitorPreRegistrationService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<List<VisitorPreRegistration>> loadRequests() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'visitors/pre-registrations',
      authenticated: true,
    );
    final Object? rawRequests = response['requests'];
    if (rawRequests is! List<dynamic>) {
      throw const VisoraApiException(
        'The server returned an invalid visitor request list.',
      );
    }
    try {
      return rawRequests
          .map(VisitorPreRegistration.fromJson)
          .toList(growable: false);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<VisitorPreRegistration> createRequest({
    required String name,
    required String phone,
    required String purpose,
    required DateTime arrivalAt,
    required DateTime departureAt,
  }) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'visitors/pre-registrations',
      authenticated: true,
      body: <String, dynamic>{
        'name': name.trim(),
        'phone': phone.trim(),
        'purpose': purpose.trim(),
        'scheduledAt': arrivalAt.toUtc().toIso8601String(),
        'expectedDepartureAt': departureAt.toUtc().toIso8601String(),
      },
    );
    return _readVisitor(response);
  }

  Future<VisitorPreRegistration> decideRequest({
    required String requestId,
    required VisitorRequestStatus status,
  }) async {
    if (status != VisitorRequestStatus.approved &&
        status != VisitorRequestStatus.rejected) {
      throw const VisoraApiException(
        'Choose approve or reject for this visitor request.',
      );
    }
    final Map<String, dynamic> response = await _apiClient.patch(
      'visitors/pre-registrations/${Uri.encodeComponent(requestId)}/decision',
      authenticated: true,
      body: <String, dynamic>{'status': status.value},
    );
    return _readVisitor(response);
  }

  VisitorPreRegistration _readVisitor(Map<String, dynamic> response) {
    try {
      return VisitorPreRegistration.fromJson(response['visitor']);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
