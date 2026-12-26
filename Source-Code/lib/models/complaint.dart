enum ComplaintCategory {
  maintenance('maintenance', 'Maintenance'),
  security('security', 'Security'),
  cleanliness('cleanliness', 'Cleanliness'),
  noise('noise', 'Noise'),
  parking('parking', 'Parking'),
  plumbing('plumbing', 'Plumbing'),
  electrical('electrical', 'Electrical'),
  amenities('amenities', 'Amenities'),
  visitorService('visitor_service', 'Visitor service'),
  other('other', 'Other');

  const ComplaintCategory(this.value, this.label);

  final String value;
  final String label;

  static ComplaintCategory parse(Object? value) {
    return ComplaintCategory.values.firstWhere(
      (ComplaintCategory item) => item.value == value,
      orElse: () => ComplaintCategory.other,
    );
  }
}

enum ComplaintPriority {
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High'),
  urgent('urgent', 'Urgent');

  const ComplaintPriority(this.value, this.label);

  final String value;
  final String label;

  static ComplaintPriority parse(Object? value) {
    return ComplaintPriority.values.firstWhere(
      (ComplaintPriority item) => item.value == value,
      orElse: () => ComplaintPriority.medium,
    );
  }
}

enum ComplaintStatus {
  submitted('submitted', 'Submitted'),
  assigned('assigned', 'Assigned'),
  inProgress('in_progress', 'In progress'),
  resolved('resolved', 'Resolved'),
  closed('closed', 'Closed'),
  reopened('reopened', 'Reopened');

  const ComplaintStatus(this.value, this.label);

  final String value;
  final String label;

  bool get isOpen =>
      this == ComplaintStatus.submitted ||
      this == ComplaintStatus.assigned ||
      this == ComplaintStatus.inProgress ||
      this == ComplaintStatus.reopened;

  static ComplaintStatus parse(Object? value) {
    return ComplaintStatus.values.firstWhere(
      (ComplaintStatus item) => item.value == value,
      orElse: () => ComplaintStatus.submitted,
    );
  }
}

class ComplaintStaffOption {
  const ComplaintStaffOption({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone = '',
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String phone;

  factory ComplaintStaffOption.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid staff option.');
    }
    final Object? id = value['id'] ?? value['_id'];
    if (id is! String || value['name'] is! String) {
      throw const FormatException('Staff option data is incomplete.');
    }
    return ComplaintStaffOption(
      id: id,
      name: value['name'] as String,
      email: value['email'] as String? ?? '',
      role: value['role'] as String? ?? 'security',
      phone: value['phone'] as String? ?? '',
    );
  }
}

class ComplaintResponse {
  const ComplaintResponse({
    required this.id,
    required this.message,
    required this.isInternal,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.createdAt,
  });

  final String id;
  final String message;
  final bool isInternal;
  final String authorId;
  final String authorName;
  final String authorRole;
  final DateTime createdAt;

  factory ComplaintResponse.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid complaint response.');
    }
    return ComplaintResponse(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      message: value['message'] as String? ?? '',
      isInternal: value['isInternal'] as bool? ?? false,
      authorId: value['authorId'] as String? ?? '',
      authorName: value['authorName'] as String? ?? 'Staff',
      authorRole: value['authorRole'] as String? ?? '',
      createdAt: DateTime.tryParse(value['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ComplaintFeedback {
  const ComplaintFeedback({
    required this.rating,
    required this.comment,
    required this.submittedByName,
    required this.submittedAt,
  });

  final int rating;
  final String comment;
  final String submittedByName;
  final DateTime submittedAt;

  factory ComplaintFeedback.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid complaint feedback.');
    }
    return ComplaintFeedback(
      rating: (value['rating'] as num?)?.toInt() ?? 5,
      comment: value['comment'] as String? ?? '',
      submittedByName: value['submittedByName'] as String? ?? 'Resident',
      submittedAt: DateTime.tryParse(value['submittedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ComplaintHistoryEntry {
  const ComplaintHistoryEntry({
    required this.id,
    required this.action,
    required this.status,
    required this.note,
    required this.actorName,
    required this.actorRole,
    required this.createdAt,
  });

  final String id;
  final String action;
  final ComplaintStatus status;
  final String note;
  final String actorName;
  final String actorRole;
  final DateTime createdAt;

  factory ComplaintHistoryEntry.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid complaint history entry.');
    }
    return ComplaintHistoryEntry(
      id: (value['id'] ?? value['_id']) as String? ?? '',
      action: value['action'] as String? ?? 'status_updated',
      status: ComplaintStatus.parse(value['status']),
      note: value['note'] as String? ?? '',
      actorName: value['actorName'] as String? ?? 'User',
      actorRole: value['actorRole'] as String? ?? '',
      createdAt: DateTime.tryParse(value['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ComplaintRecord {
  const ComplaintRecord({
    required this.id,
    required this.reference,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    required this.status,
    required this.submittedById,
    required this.submittedByName,
    required this.submittedByRole,
    required this.createdAt,
    this.location = '',
    this.hasAttachment = false,
    this.attachment,
    this.submittedByUnit = '',
    this.assignedToId,
    this.assignedToName,
    this.assignedToRole,
    this.assignedAt,
    this.resolvedAt,
    this.closedAt,
    this.responseCount = 0,
    this.responses = const <ComplaintResponse>[],
    this.feedback,
    this.history = const <ComplaintHistoryEntry>[],
  });

  final String id;
  final String reference;
  final String title;
  final String description;
  final ComplaintCategory category;
  final ComplaintPriority priority;
  final ComplaintStatus status;
  final String location;
  final bool hasAttachment;
  final String? attachment;
  final String submittedById;
  final String submittedByName;
  final String submittedByRole;
  final String submittedByUnit;
  final String? assignedToId;
  final String? assignedToName;
  final String? assignedToRole;
  final DateTime? assignedAt;
  final DateTime? resolvedAt;
  final DateTime? closedAt;
  final int responseCount;
  final List<ComplaintResponse> responses;
  final ComplaintFeedback? feedback;
  final List<ComplaintHistoryEntry> history;
  final DateTime createdAt;

  bool get isOpen => status.isOpen;

  factory ComplaintRecord.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid complaint record.');
    }
    final Object? id = value['id'] ?? value['_id'];
    final DateTime? createdAt =
        DateTime.tryParse(value['createdAt'] as String? ?? '');
    if (id is! String ||
        value['reference'] is! String ||
        value['title'] is! String ||
        createdAt == null) {
      throw const FormatException('Complaint data is incomplete.');
    }
    final Object? rawResponses = value['responses'];
    final Object? rawHistory = value['history'];
    final List<ComplaintResponse> responses = rawResponses is List<dynamic>
        ? rawResponses.map(ComplaintResponse.fromJson).toList(growable: false)
        : const <ComplaintResponse>[];
    final String? attachment = value['attachment'] as String?;

    return ComplaintRecord(
      id: id,
      reference: value['reference'] as String,
      title: value['title'] as String,
      description: value['description'] as String? ?? '',
      category: ComplaintCategory.parse(value['category']),
      priority: ComplaintPriority.parse(value['priority']),
      status: ComplaintStatus.parse(value['status']),
      location: value['location'] as String? ?? '',
      hasAttachment:
          (value['hasAttachment'] as bool?) ?? (attachment != null && attachment.isNotEmpty),
      attachment: attachment,
      submittedById: value['submittedById'] as String? ?? '',
      submittedByName: value['submittedByName'] as String? ?? 'Resident',
      submittedByRole: value['submittedByRole'] as String? ?? 'resident',
      submittedByUnit: value['submittedByUnit'] as String? ?? '',
      assignedToId: value['assignedToId'] as String?,
      assignedToName: value['assignedToName'] as String?,
      assignedToRole: value['assignedToRole'] as String?,
      assignedAt: DateTime.tryParse(value['assignedAt'] as String? ?? ''),
      resolvedAt: DateTime.tryParse(value['resolvedAt'] as String? ?? ''),
      closedAt: DateTime.tryParse(value['closedAt'] as String? ?? ''),
      responseCount: (value['responseCount'] as num?)?.toInt() ?? responses.length,
      responses: responses,
      feedback: value['feedback'] == null
          ? null
          : ComplaintFeedback.fromJson(value['feedback']),
      history: rawHistory is List<dynamic>
          ? rawHistory
              .map(ComplaintHistoryEntry.fromJson)
              .toList(growable: false)
          : const <ComplaintHistoryEntry>[],
      createdAt: createdAt,
    );
  }
}

class ComplaintSummary {
  const ComplaintSummary({
    required this.total,
    required this.submitted,
    required this.assigned,
    required this.inProgress,
    required this.resolved,
    required this.closed,
    required this.reopened,
    required this.urgentOpen,
    required this.averageRating,
    required this.feedbackCount,
  });

  final int total;
  final int submitted;
  final int assigned;
  final int inProgress;
  final int resolved;
  final int closed;
  final int reopened;
  final int urgentOpen;
  final double averageRating;
  final int feedbackCount;

  int get openTotal => submitted + assigned + inProgress + reopened;

  static const ComplaintSummary empty = ComplaintSummary(
    total: 0,
    submitted: 0,
    assigned: 0,
    inProgress: 0,
    resolved: 0,
    closed: 0,
    reopened: 0,
    urgentOpen: 0,
    averageRating: 0,
    feedbackCount: 0,
  );

  factory ComplaintSummary.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid complaint summary.');
    }
    return ComplaintSummary(
      total: (value['total'] as num?)?.toInt() ?? 0,
      submitted: (value['submitted'] as num?)?.toInt() ?? 0,
      assigned: (value['assigned'] as num?)?.toInt() ?? 0,
      inProgress: (value['inProgress'] as num?)?.toInt() ?? 0,
      resolved: (value['resolved'] as num?)?.toInt() ?? 0,
      closed: (value['closed'] as num?)?.toInt() ?? 0,
      reopened: (value['reopened'] as num?)?.toInt() ?? 0,
      urgentOpen: (value['urgentOpen'] as num?)?.toInt() ?? 0,
      averageRating: (value['averageRating'] as num?)?.toDouble() ?? 0,
      feedbackCount: (value['feedbackCount'] as num?)?.toInt() ?? 0,
    );
  }
}
