enum VisitorRequestStatus {
  pending('pending', 'Pending'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected'),
  checkedIn('checked-in', 'Checked in'),
  checkedOut('checked-out', 'Checked out');

  const VisitorRequestStatus(this.value, this.label);

  final String value;
  final String label;

  static VisitorRequestStatus parse(Object? value) {
    return VisitorRequestStatus.values.firstWhere(
      (VisitorRequestStatus status) => status.value == value,
      orElse: () => throw FormatException(
        'The server returned an unsupported visitor status: $value',
      ),
    );
  }
}

class VisitorPreRegistration {
  const VisitorPreRegistration({
    required this.id,
    required this.name,
    required this.phone,
    required this.purpose,
    required this.unit,
    required this.residentName,
    required this.arrivalAt,
    required this.departureAt,
    required this.status,
  });

  final String id;
  final String name;
  final String phone;
  final String purpose;
  final String unit;
  final String residentName;
  final DateTime arrivalAt;
  final DateTime departureAt;
  final VisitorRequestStatus status;

  factory VisitorPreRegistration.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException(
        'The server returned an invalid visitor request.',
      );
    }
    final Object? rawResident = value['resident'];
    if (rawResident is! Map<String, dynamic>) {
      throw const FormatException(
        'The visitor request is missing its resident details.',
      );
    }
    final Object? id = value['_id'];
    final Object? name = value['name'];
    final Object? phone = value['phone'];
    final Object? purpose = value['purpose'];
    final Object? unit = value['unit'];
    final Object? residentName = rawResident['name'];
    final Object? rawArrival = value['scheduledAt'];
    final Object? rawDeparture = value['expectedDepartureAt'];
    if (id is! String ||
        name is! String ||
        phone is! String ||
        purpose is! String ||
        unit is! String ||
        residentName is! String ||
        rawArrival is! String ||
        rawDeparture is! String) {
      throw const FormatException(
        'The server returned incomplete visitor request details.',
      );
    }
    final DateTime? arrivalAt = DateTime.tryParse(rawArrival);
    final DateTime? departureAt = DateTime.tryParse(rawDeparture);
    if (arrivalAt == null || departureAt == null) {
      throw const FormatException(
        'The server returned an invalid visitor schedule.',
      );
    }
    return VisitorPreRegistration(
      id: id,
      name: name,
      phone: phone,
      purpose: purpose,
      unit: unit,
      residentName: residentName,
      arrivalAt: arrivalAt,
      departureAt: departureAt,
      status: VisitorRequestStatus.parse(value['status']),
    );
  }
}
