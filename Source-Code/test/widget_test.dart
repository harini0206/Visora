import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visora/main.dart';
import 'package:visora/screens/help_and_support_screen.dart';
import 'package:visora/services/auth_service.dart';

class _InMemoryTokenStorage implements AuthTokenStorage {
  @override
  Future<void> deleteToken() async {}

  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}
}

void main() {
  testWidgets('help screen filters FAQs by search text', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: HelpAndSupportScreen()),
    );

    expect(find.text('How do I create a visitor request?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('help-search')),
      'sign in',
    );
    await tester.pumpAndSettle();

    expect(find.text('What should I do if I cannot sign in?'), findsOneWidget);
    expect(find.text('How do I create a visitor request?'), findsNothing);
  });

  testWidgets('support form shows validation before sending', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: HelpAndSupportScreen()),
    );

    final Finder submit =
        find.byKey(const ValueKey<String>('submit-support-request'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Enter a subject.'), findsOneWidget);
    expect(find.text('Choose a category.'), findsOneWidget);
    expect(find.text('Enter a description.'), findsOneWidget);
  });

  testWidgets('login validates credentials and preserves logo/help routes', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      VisoraApp(authService: AuthService(tokenStorage: _InMemoryTokenStorage())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Visora'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.tap(find.byTooltip('View logo preview'));
    await tester.pumpAndSettle();
    expect(find.text('Visitor Log Management'), findsOneWidget);

    final Finder help = find.text('Help & Support');
    await tester.ensureVisible(help);
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.text('Frequently asked questions'), findsOneWidget);
  });
}
