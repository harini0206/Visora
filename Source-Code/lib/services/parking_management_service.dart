import '../models/parking_management.dart';
import 'visora_api_client.dart';

class ParkingManagementService {
  const ParkingManagementService(this._apiClient);

  final VisoraApiClient _apiClient;

  Future<List<ParkingSlot>> loadSlots() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'parking',
      authenticated: true,
    );
    try {
      final Object? values = response['slots'];
      if (values is! List<dynamic>) {
        throw const FormatException('The parking slot list is missing.');
      }
      return values.map(ParkingSlot.fromJson).toList(growable: false);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<List<ParkingAssignmentRecord>> loadHistory() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'parking/history',
      authenticated: true,
    );
    try {
      final Object? values = response['records'];
      if (values is! List<dynamic>) {
        throw const FormatException('The parking assignment history is missing.');
      }
      return values
          .map(ParkingAssignmentRecord.fromJson)
          .toList(growable: false);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<List<AssignableVisitor>> loadAssignableVisitors() async {
    final Map<String, dynamic> response = await _apiClient.get(
      'parking/assignable-visitors',
      authenticated: true,
    );
    try {
      final Object? values = response['visitors'];
      if (values is! List<dynamic>) {
        throw const FormatException('The approved visitor list is missing.');
      }
      return values.map(AssignableVisitor.fromJson).toList(growable: false);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }

  Future<ParkingSlot> createSlot(String slotNumber) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'parking/slots',
      body: <String, dynamic>{'slotNumber': slotNumber},
      authenticated: true,
    );
    return _parseSlot(response['slot']);
  }

  Future<ParkingSlot> updateSlot(
    String slotId, {
    String? slotNumber,
    bool? active,
  }) async {
    final Map<String, dynamic> body = <String, dynamic>{
      if (slotNumber != null) 'slotNumber': slotNumber,
      if (active != null) 'active': active,
    };
    final Map<String, dynamic> response = await _apiClient.patch(
      'parking/slots/$slotId',
      body: body,
      authenticated: true,
    );
    return _parseSlot(response['slot']);
  }

  Future<ParkingSlot> assignVisitor({
    required String slotId,
    required String visitorId,
    required String vehicleRegistration,
    required String vehicleType,
    required String vehicleModel,
  }) async {
    final Map<String, dynamic> response = await _apiClient.post(
      'parking/slots/$slotId/assign',
      body: <String, dynamic>{
        'visitorId': visitorId,
        'vehicleRegistration': vehicleRegistration,
        'vehicleType': vehicleType,
        'vehicleModel': vehicleModel,
      },
      authenticated: true,
    );
    return _parseSlot(response['slot']);
  }

  ParkingSlot _parseSlot(Object? value) {
    try {
      return ParkingSlot.fromJson(value);
    } on FormatException catch (error) {
      throw VisoraApiException(error.message);
    }
  }
}
