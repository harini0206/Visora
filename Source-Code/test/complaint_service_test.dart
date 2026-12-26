import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/models/auth_user.dart';
import 'package:visora/models/complaint.dart';
import 'package:visora/screens/complaint_management_screen.dart';
import 'package:visora/services/auth_service.dart';
import 'package:visora/services/complaint_service.dart';
import 'package:visora/services/visora_api_client.dart';

class _MemoryTokenStorage implements AuthTokenStorage {
  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async => _token = token;

  @override
  Future<void> deleteToken() async => _token = null;
}

Map<String, dynamic> _sampleComplaintJson({
  String id = 'cmp-1',
  String status = 'resolved',
  String submittedById = 'res-1',
  bool withFeedback = false,
}) =>
    <String, dynamic>{
      'id': id,
      'reference': 'CMP-20261226-1122AABB',
      'title': 'Water leakage near Block B lift',
      'description': 'Continuous seepage observed on the ground floor near lift 2.',
      'category': 'plumbing',
      'priority': 'high',
      'status': status,
      'location': 'Block B Ground Floor',
      'hasAttachment': true,
      'submittedById': submittedById,
      'submittedByName': 'Resident One',
      'submittedByRole': 'resident',
      'submittedByUnit': 'B-204',
      'assignedToId': 'sec-1',
      'assignedToName': 'Guard One',
      'assignedToRole': 'security',
      'responseCount': 1,
      'responses': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'r-1',
          'message': 'Maintenance team notified and valve closed.',
          'isInternal': false,
          'authorId': 'sec-1',
          'authorName': 'Guard One',
          'authorRole': 'security',
          'createdAt': '2026-12-26T02:40:00.000Z',
        },
      ],
      if (withFeedback)
        'feedback': <String, dynamic>{
          'rating': 5,
          'comment': 'Quick resolution!',
          'submittedByName': 'Resident One',
          'submittedAt': '2026-12-26T03:00:00.000Z',
        },
      'history': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'h-1',
          'action': 'submitted',
          'status': 'submitted',
          'note': 'Complaint submitted (plumbing, high priority).',
          'actorName': 'Resident One',
          'actorRole': 'resident',
          'createdAt': '2026-12-26T02:30:00.000Z',
        },
      ],
      'createdAt': '2026-12-26T02:30:00.000Z',
    };

Map<String, dynamic> _sampleSummaryJson() => <String, dynamic>{
      'total': 5,
      'submitted': 1,
      'assigned': 1,
      'inProgress': 1,
      'resolved': 1,
      'closed': 1,
      'reopened': 0,
      'urgentOpen': 1,
      'averageRating': 4.5,
      'feedbackCount': 2,
    };

void main() {
  test('submitComplaint sends category, priority, location and attachment',
      () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/complaints');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['category'], 'plumbing');
      expect(body['priority'], 'high');
      expect(body['location'], 'Block B Ground Floor');
      expect(body['attachment'], 'data:image/png;base64,AAA=');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'complaint': _sampleComplaintJson(status: 'submitted'),
        }),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final ComplaintService service = ComplaintService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'res-token',
      ),
    );

    final ComplaintRecord record = await service.submitComplaint(
      title: 'Water leakage near Block B lift',
      description: 'Continuous seepage observed on the ground floor near lift 2.',
      category: ComplaintCategory.plumbing,
      priority: ComplaintPriority.high,
      location: 'Block B Ground Floor',
      attachment: 'data:image/png;base64,AAA=',
    );

    expect(record.reference, 'CMP-20261226-1122AABB');
    expect(record.hasAttachment, isTrue);
    client.close();
  });

  test('assignComplaint and submitFeedback call dedicated endpoints', () async {
    final List<String> paths = <String>[];
    final MockClient client = MockClient((http.Request request) async {
      paths.add('${request.method} ${request.url.path}');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.path.endsWith('/assign')) {
        expect(body['assigneeId'], 'sec-1');
      } else {
        expect(body['rating'], 5);
        expect(body['comment'], 'Quick resolution!');
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'complaint': _sampleComplaintJson(withFeedback: true),
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final ComplaintService service = ComplaintService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'token',
      ),
    );

    await service.assignComplaint('cmp-1', assigneeId: 'sec-1');
    final ComplaintRecord rated = await service.submitFeedback(
      'cmp-1',
      rating: 5,
      comment: 'Quick resolution!',
    );

    expect(paths, <String>[
      'PATCH /api/complaints/cmp-1/assign',
      'POST /api/complaints/cmp-1/feedback',
    ]);
    expect(rated.feedback?.rating, 5);
    client.close();
  });

  test('addResponse sends message and internal flag', () async {
    final MockClient client = MockClient((http.Request request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/complaints/cmp-1/responses');
      final Map<String, dynamic> body =
          jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['message'], 'Technician dispatched.');
      expect(body['isInternal'], isTrue);
      return http.Response(
        jsonEncode(<String, dynamic>{'complaint': _sampleComplaintJson()}),
        201,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final ComplaintService service = ComplaintService(
      VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );

    await service.addResponse(
      'cmp-1',
      message: 'Technician dispatched.',
      isInternal: true,
    );
    client.close();
  });

  testWidgets('admin sees KPIs, complaint card and assignment controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/summary')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleSummaryJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/staff')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'staff': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'sec-1',
                'name': 'Guard One',
                'email': 'security@visora.app',
                'role': 'security',
              },
            ],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/cmp-1')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'complaint': _sampleComplaintJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'complaints': <Map<String, dynamic>>[_sampleComplaintJson()],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final AuthService authService = AuthService(
      tokenStorage: _MemoryTokenStorage(),
      apiClient: VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'admin-token',
      ),
    );
    const AuthUser admin = AuthUser(
      id: 'adm-1',
      name: 'Admin User',
      email: 'admin@visora.app',
      role: UserRole.admin,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComplaintManagementScreen(
            authService: authService,
            user: admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Complaints & feedback'), findsOneWidget);
    expect(find.text('4.5★'), findsOneWidget);
    expect(find.text('Water leakage near Block B lift'), findsOneWidget);

    await tester.tap(find.text('Water leakage near Block B lift'));
    await tester.pumpAndSettle();

    expect(find.text('Assign staff'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Assign'), findsOneWidget);
    expect(find.text('Complaint history'), findsOneWidget);
    client.close();
  });

  testWidgets('resident sees feedback prompt on resolved complaint',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final MockClient client = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/summary')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'summary': _sampleSummaryJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path.endsWith('/cmp-1')) {
        return http.Response(
          jsonEncode(<String, dynamic>{'complaint': _sampleComplaintJson()}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'complaints': <Map<String, dynamic>>[_sampleComplaintJson()],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    });
    final AuthService authService = AuthService(
      tokenStorage: _MemoryTokenStorage(),
      apiClient: VisoraApiClient(
        client: client,
        baseUrl: 'https://visora.test/api',
        accessTokenProvider: () async => 'res-token',
      ),
    );
    const AuthUser resident = AuthUser(
      id: 'res-1',
      name: 'Resident One',
      email: 'resident@visora.app',
      role: UserRole.resident,
      unit: 'B-204',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ComplaintManagementScreen(
            authService: authService,
            user: resident,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Water leakage near Block B lift'));
    await tester.pumpAndSettle();

    expect(find.text('Rate resolution feedback'), findsOneWidget);
    expect(find.text('Submit feedback'), findsOneWidget);
    expect(find.text('Reopen complaint'), findsOneWidget);
    expect(find.text('Assign staff'), findsNothing);
    client.close();
  });
}
