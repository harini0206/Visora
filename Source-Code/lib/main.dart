import 'package:material_ui/material_ui.dart';

import 'models/auth_user.dart';
import 'screens/auth_gate.dart';
import 'screens/help_and_support_screen.dart';
import 'screens/logo_preview_screen.dart';
import 'services/auth_service.dart';
import 'services/support_api.dart';
import 'themes/themes.dart';

void main() {
  runApp(VisoraApp(authService: AuthService()));
}

class VisoraApp extends StatelessWidget {
  const VisoraApp({
    super.key,
    required this.authService,
    this.supportTokenProvider,
  });

  final AuthService authService;
  final SupportTokenProvider? supportTokenProvider;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Visora',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: AuthGate(authService: authService),
      routes: <String, WidgetBuilder>{
        '/help-support': (BuildContext context) => HelpAndSupportScreen(
          tokenProvider: supportTokenProvider ?? authService.readAccessToken,
          showAdminQueue: authService.currentUser?.role == UserRole.admin,
        ),
        '/logo-preview': (BuildContext context) => const LogoPreviewScreen(),
      },
    );
  }
}
