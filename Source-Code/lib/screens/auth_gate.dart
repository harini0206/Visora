import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../services/auth_service.dart';
import 'app_shell.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.authService});

  final AuthService authService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _showRegistration = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.authService.restoreSession());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.authService,
      builder: (BuildContext context, Widget? child) {
        final AuthUser? user = widget.authService.currentUser;
        if (widget.authService.isRestoring) {
          return const _AuthLoadingScreen();
        }
        if (widget.authService.restoreError != null) {
          return _RestoreErrorScreen(
            message: widget.authService.restoreError!,
            onRetry: widget.authService.restoreSession,
            onUseAnotherAccount: _clearSavedSession,
          );
        }
        if (user != null) {
          return AppShell(authService: widget.authService, user: user);
        }
        if (_showRegistration) {
          return RegisterScreen(
            authService: widget.authService,
            onBackToLogin: () => setState(() => _showRegistration = false),
            onLogoPreview: () => Navigator.of(context).pushNamed('/logo-preview'),
            onHelp: () => Navigator.of(context).pushNamed('/help-support'),
          );
        }
        return LoginScreen(
          authService: widget.authService,
          onCreateAccount: () => setState(() => _showRegistration = true),
          onLogoPreview: () => Navigator.of(context).pushNamed('/logo-preview'),
          onHelp: () => Navigator.of(context).pushNamed('/help-support'),
        );
      },
    );
  }

  Future<void> _clearSavedSession() async {
    try {
      await widget.authService.signOut();
    } on AuthServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }
}

class _AuthLoadingScreen extends StatelessWidget {
  const _AuthLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Image.asset(
              'assets/icons/visora_logo.png',
              width: 76,
              height: 76,
              errorBuilder: (_, _, _) => Icon(
                Icons.verified_user_rounded,
                size: 64,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 18),
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text('Restoring your secure session…', style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _RestoreErrorScreen extends StatelessWidget {
  const _RestoreErrorScreen({
    required this.message,
    required this.onRetry,
    required this.onUseAnotherAccount,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onUseAnotherAccount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.cloud_off_rounded, size: 48, color: colors.error),
                  const SizedBox(height: 14),
                  Text(
                    'Could not restore your session',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                  TextButton(
                    onPressed: onUseAnotherAccount,
                    child: const Text('Sign in with another account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
