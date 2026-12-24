import 'package:flutter_test/flutter_test.dart';
import 'package:visora/models/incident.dart';

void main() {
  test('parses incident details and status history', () {
    final IncidentRecord incident = IncidentRecord.fromJson(
      <String, dynamic>{
        'id': 'incident-1',
        'reference': 'INC-20261224-AB12CD34',
        'title': 'Unrecognized visitor',
        'description': 'A visitor attempted to enter without approval.',
        'category': 'unauthorized_visitor',
        'location': 'North entrance',
        'reportedAt': '2026-12-24T03:00:00.000Z',
        'status': 'under_review',
        'reportedBy': <String, dynamic>{
          'id': 'resident-1',
          'name': 'Resident One',
          'role': 'resident',
        },
        'history': <Object>[
          <String, Object>{
            'id': 'update-1',
            'status': 'reported',
            'note': 'Incident reported.',
            'changedByName': 'Resident One',
            'changedByRole': 'resident',
            'createdAt': '2026-12-24T03:00:00.000Z',
          },
          <String, Object>{
            'id': 'update-2',
            'status': 'under_review',
            'note': 'Security team is reviewing the report.',
            'changedByName': 'Guard One',
            'changedByRole': 'security',
            'createdAt': '2026-12-24T03:10:00.000Z',
          },
        ],
      },
    );

    expect(incident.category, IncidentCategory.unauthorizedVisitor);
    expect(incident.status, IncidentStatus.underReview);
    expect(incident.history, hasLength(2));
    expect(incident.status.nextStatuses, contains(IncidentStatus.inProgress));
  });

  test('closed incidents have no further status transitions', () {
    expect(IncidentStatus.closed.nextStatuses, isEmpty);
  });

  test('parses paginated incident records and totals', () {
    final IncidentPage page = IncidentPage.fromJson(<String, dynamic>{
      'incidents': <Object>[],
      'pagination': <String, int>{
        'page': 2,
        'limit': 20,
        'total': 45,
        'totalPages': 3,
      },
    });

    expect(page.incidents, isEmpty);
    expect(page.page, 2);
    expect(page.total, 45);
    expect(page.totalPages, 3);
  });

  test('rejects an unsupported incident status', () {
    expect(
      () => IncidentStatus.parse('reopened'),
      throwsFormatException,
    );
  });
}
