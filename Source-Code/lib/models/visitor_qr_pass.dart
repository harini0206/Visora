import 'visitor_pre_registration.dart';

class VisitorQrPass {
  const VisitorQrPass({
    required this.token,
    required this.validFrom,
    required this.validUntil,
    required this.approvalStatus,
    required this.visitor,
  });

  final String token;
  final DateTime validFrom;
  final DateTime validUntil;
  final String approvalStatus;
  final VisitorQrDetails visitor;

  VisitorPassDisplayStatus get displayStatus {
    if (visitor.status == VisitorRequestStatus.rejected) {
      return VisitorPassDisplayStatus.rejected;
    }
    if (visitor.status == VisitorRequestStatus.pending) {
      return VisitorPassDisplayStatus.pending;
    }
    if (visitor.status == VisitorRequestStatus.checkedOut) {
      return VisitorPassDisplayStatus.used;
    }
    if (!DateTime.now().isBefore(validUntil)) {
      return VisitorPassDisplayStatus.expired;
    }
    return VisitorPassDisplayStatus.approved;
  }

  VisitorQrPass withVisitorStatus(VisitorRequestStatus status) {
    return VisitorQrPass(
      token: token,
      validFrom: validFrom,
      validUntil: validUntil,
      approvalStatus: approvalStatus,
      visitor: visitor.withStatus(status),
    );
  }

  factory VisitorQrPass.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['token'] is! String ||
        value['approvalStatus'] != 'approved') {
      throw const FormatException(
        'The server returned an invalid visitor pass.',
      );
    }
    final String token = value['token'] as String;
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
      throw const FormatException('The server returned an invalid pass token.');
    }
    final DateTime? validFrom = _readDate(value['validFrom']);
    final DateTime? validUntil = _readDate(value['validUntil']);
    if (validFrom == null ||
        validUntil == null ||
        !validUntil.isAfter(validFrom)) {
      throw const FormatException(
        'The server returned invalid pass validity dates.',
      );
    }
    return VisitorQrPass(
      token: token,
      validFrom: validFrom,
      validUntil: validUntil,
      approvalStatus: value['approvalStatus'] as String,
      visitor: VisitorQrDetails.fromJson(value['visitor']),
    );
  }
}

enum VisitorPassDisplayStatus {
  pending('Pending'),
  approved('Approved'),
  rejected('Rejected'),
  used('Used'),
  expired('Expired');

  const VisitorPassDisplayStatus(this.label);

  final String label;
}

enum VisitorQrAction {
  checkIn('check-in', 'Check in visitor'),
  checkOut('check-out', 'Check out visitor');

  const VisitorQrAction(this.value, this.label);

  final String value;
  final String label;

  static VisitorQrAction parse(Object? value) {
    return VisitorQrAction.values.firstWhere(
      (VisitorQrAction action) => action.value == value,
      orElse: () => throw FormatException(
        'The server returned an unsupported QR action: $value',
      ),
    );
  }
}

class VisitorQrDetails {
  const VisitorQrDetails({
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
  final String? phone;
  final String purpose;
  final String unit;
  final String residentName;
  final DateTime arrivalAt;
  final DateTime departureAt;
  final VisitorRequestStatus status;

  VisitorQrDetails withStatus(VisitorRequestStatus value) {
    return VisitorQrDetails(
      id: id,
      name: name,
      phone: phone,
      purpose: purpose,
      unit: unit,
      residentName: residentName,
      arrivalAt: arrivalAt,
      departureAt: departureAt,
      status: value,
    );
  }

  factory VisitorQrDetails.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['name'] is! String ||
        (value['phone'] != null && value['phone'] is! String) ||
        value['purpose'] is! String ||
        value['unit'] is! String ||
        value['residentName'] is! String) {
      throw const FormatException(
        'The server returned invalid visitor details.',
      );
    }
    final DateTime? arrivalAt = _readDate(value['scheduledAt']);
    final DateTime? departureAt = _readDate(value['expectedDepartureAt']);
    if (arrivalAt == null || departureAt == null) {
      throw const FormatException(
        'The server returned an invalid visit schedule.',
      );
    }
    return VisitorQrDetails(
      id: value['id'] as String,
      name: value['name'] as String,
      phone: value['phone'] as String?,
      purpose: value['purpose'] as String,
      unit: value['unit'] as String,
      residentName: value['residentName'] as String,
      arrivalAt: arrivalAt,
      departureAt: departureAt,
      status: VisitorRequestStatus.parse(value['status']),
    );
  }
}

class VisitorQrValidation {
  const VisitorQrValidation({
    required this.visitor,
    required this.nextAction,
    required this.approvalStatus,
  });

  final VisitorQrDetails visitor;
  final VisitorQrAction? nextAction;
  final String approvalStatus;

  factory VisitorQrValidation.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['approvalStatus'] != 'approved') {
      throw const FormatException(
        'The server did not confirm an approved pass.',
      );
    }
    final Object? rawAction = value['nextAction'];
    return VisitorQrValidation(
      visitor: VisitorQrDetails.fromJson(value['visitor']),
      nextAction: rawAction == null ? null : VisitorQrAction.parse(rawAction),
      approvalStatus: value['approvalStatus'] as String,
    );
  }
}

DateTime? _readDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;
