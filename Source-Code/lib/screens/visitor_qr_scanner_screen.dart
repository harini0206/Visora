import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/auth_user.dart';
import '../models/visitor_qr_pass.dart';
import '../services/auth_service.dart';
import '../services/visora_api_client.dart';
import '../services/visitor_qr_pass_service.dart';

class VisitorQrScannerScreen extends StatefulWidget {
  const VisitorQrScannerScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<VisitorQrScannerScreen> createState() => _VisitorQrScannerScreenState();
}

class _VisitorQrScannerScreenState extends State<VisitorQrScannerScreen> {
  late final VisitorQrPassService _service = VisitorQrPassService(
    widget.authService.apiClient,
  );

  VisitorQrValidation? _validation;
  String? _scannedToken;
  String? _error;
  bool _cameraActive = false;
  bool _validating = false;
  bool _actionBusy = false;

  bool get _isAuthorized =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  bool get _scannerSupported {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthorized) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'QR pass scanning is available to Security and Admin users.',
          ),
        ),
      );
    }

    final ThemeData theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Scan visitor pass', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Scan a Visora QR pass to verify it with the server and record entry or departure.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 18),
              if (!_scannerSupported)
                const _ScannerMessage(
                  icon: Icons.videocam_off_outlined,
                  message: 'Camera scanning is not supported on this platform. Use an Android, iOS, macOS, or supported Web device.',
                )
              else if (_cameraActive)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 1.2,
                    child: MobileScanner(
                      onDetect: _onDetect,
                      errorBuilder: _buildCameraError,
                      placeholderBuilder: (_) => const ColoredBox(
                        color: Color(0xFF111827),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  ),
                )
              else
                _ScannerStartCard(
                  hasScanned: _validation != null || _error != null,
                  onStart: _startCamera,
                ),
              if (_validating) ...<Widget>[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                const Text(
                  'Validating the pass with Visora…',
                  textAlign: TextAlign.center,
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 14),
                _ScannerMessage(
                  icon: Icons.error_outline_rounded,
                  message: _error!,
                  isError: true,
                ),
              ],
              if (_validation != null) ...<Widget>[
                const SizedBox(height: 16),
                _VisitorValidationCard(
                  validation: _validation!,
                  actionBusy: _actionBusy,
                  onAction: _performAction,
                  onScanAnother: _startCamera,
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Only Admin and Security accounts can validate passes. Pass status and validity are confirmed by the backend.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraError(BuildContext context, MobileScannerException error) {
    final String message = switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied => 'Camera permission is required to scan passes. Allow camera access in your device settings, then retry.',
      MobileScannerErrorCode.unsupported =>
        'No supported camera is available on this device.',
      _ => error.errorDetails?.message ?? error.errorCode.message,
    };
    return ColoredBox(
      color: const Color(0xFF111827),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.white,
                size: 36,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _restartCamera,
                child: const Text('Retry camera access'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onDetect(BarcodeCapture capture) {
    if (_validating || _validation != null) return;
    String? token;
    for (final Barcode barcode in capture.barcodes) {
      if (barcode.format != BarcodeFormat.qrCode) continue;
      final String? value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty) {
        token = value;
        break;
      }
    }
    if (token == null) return;
    _scannedToken = token;
    setState(() {
      _cameraActive = false;
      _validating = true;
      _error = null;
    });
    unawaited(_validateToken(token));
  }

  Future<void> _validateToken(String token) async {
    try {
      final VisitorQrValidation validation = await _service.validateToken(
        token,
      );
      if (mounted) setState(() => _validation = validation);
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  Future<void> _performAction() async {
    final String? token = _scannedToken;
    final VisitorQrAction? action = _validation?.nextAction;
    if (token == null || action == null) return;
    setState(() {
      _actionBusy = true;
      _error = null;
    });
    try {
      final VisitorQrValidation result = await _service.performAction(
        token: token,
        action: action,
      );
      if (!mounted) return;
      setState(() => _validation = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == VisitorQrAction.checkIn
                ? 'Visitor checked in.'
                : 'Visitor checked out.',
          ),
        ),
      );
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  void _startCamera() {
    if (!_scannerSupported || _validating || _actionBusy) return;
    setState(() {
      _validation = null;
      _scannedToken = null;
      _error = null;
      _cameraActive = true;
    });
  }

  Future<void> _restartCamera() async {
    if (!_scannerSupported || _validating || _actionBusy) return;
    setState(() => _cameraActive = false);
    await Future<void>.delayed(Duration.zero);
    if (mounted) _startCamera();
  }
}

class _ScannerStartCard extends StatelessWidget {
  const _ScannerStartCard({required this.hasScanned, required this.onStart});

  final bool hasScanned;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          children: <Widget>[
            Icon(
              hasScanned
                  ? Icons.qr_code_scanner_rounded
                  : Icons.camera_alt_outlined,
              size: 42,
              color: colors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              hasScanned ? 'Ready to scan another pass' : 'Camera is off',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            const Text(
              'Camera access is requested only after you start scanning.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Start scanning'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitorValidationCard extends StatelessWidget {
  const _VisitorValidationCard({
    required this.validation,
    required this.actionBusy,
    required this.onAction,
    required this.onScanAnother,
  });

  final VisitorQrValidation validation;
  final bool actionBusy;
  final VoidCallback onAction;
  final VoidCallback onScanAnother;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final VisitorQrDetails visitor = validation.visitor;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.verified_rounded,
                  color: theme.colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Pass validated · ${visitor.status.label}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _VisitorDetail(label: 'Visitor', value: visitor.name),
            _VisitorDetail(
              label: 'Approval status',
              value: validation.approvalStatus,
            ),
            _VisitorDetail(
              label: 'Current status',
              value: visitor.status.label,
            ),
            _VisitorDetail(label: 'Purpose', value: visitor.purpose),
            _VisitorDetail(
              label: 'Resident / unit',
              value: '${visitor.residentName} · ${visitor.unit}',
            ),
            _VisitorDetail(
              label: 'Arrival',
              value: _formatDateTime(visitor.arrivalAt),
            ),
            _VisitorDetail(
              label: 'Expected departure',
              value: _formatDateTime(visitor.departureAt),
            ),
            const SizedBox(height: 14),
            if (validation.nextAction != null)
              FilledButton.icon(
                onPressed: actionBusy ? null : onAction,
                icon: actionBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        validation.nextAction == VisitorQrAction.checkIn
                            ? Icons.login_rounded
                            : Icons.logout_rounded,
                      ),
                label: Text(
                  actionBusy ? 'Updating…' : validation.nextAction!.label,
                ),
              )
            else
              const _ScannerMessage(
                icon: Icons.check_circle_outline_rounded,
                message: 'This pass has completed its check-in and check-out.',
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: actionBusy ? null : onScanAnother,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan another pass'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime value) {
    final DateTime local = value.toLocal();
    final String day = local.day.toString().padLeft(2, '0');
    final String month = local.month.toString().padLeft(2, '0');
    final String hour = local.hour.toString().padLeft(2, '0');
    final String minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} · $hour:$minute';
  }
}

class _VisitorDetail extends StatelessWidget {
  const _VisitorDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 142,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _ScannerMessage extends StatelessWidget {
  const _ScannerMessage({
    required this.icon,
    required this.message,
    this.isError = false,
  });

  final IconData icon;
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      color: isError ? colors.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              color: isError ? colors.onErrorContainer : colors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: isError ? colors.onErrorContainer : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
