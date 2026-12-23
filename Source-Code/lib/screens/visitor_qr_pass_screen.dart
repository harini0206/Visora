import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../models/visitor_qr_pass.dart';
import '../models/visitor_pre_registration.dart';
import '../services/auth_service.dart';
import '../services/visora_api_client.dart';
import '../services/visitor_qr_pass_service.dart';
import '../themes/themes.dart';

class VisitorQrPassScreen extends StatefulWidget {
  const VisitorQrPassScreen({
    super.key,
    required this.pass,
    required this.passService,
    required this.canViewContactDetails,
  });

  final VisitorQrPass pass;
  final VisitorQrPassService passService;
  final bool canViewContactDetails;

  @override
  State<VisitorQrPassScreen> createState() => _VisitorQrPassScreenState();
}

class _VisitorQrPassScreenState extends State<VisitorQrPassScreen> {
  final GlobalKey _qrImageKey = GlobalKey();
  late VisitorQrPass _pass;
  Timer? _expiryTimer;
  bool _sharing = false;
  bool _loadingStatus = true;
  String? _statusError;

  VisitorQrPass get pass => _pass;

  @override
  void initState() {
    super.initState();
    _pass = widget.pass;
    final Duration untilExpiry = pass.validUntil.difference(DateTime.now());
    if (untilExpiry > Duration.zero) {
      _expiryTimer = Timer(untilExpiry, () {
        if (mounted) setState(() {});
      });
    }
    unawaited(_refreshPassStatus());
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  String get _shareHint {
    if (_loadingStatus) {
      return 'Verifying the current pass status before sharing.';
    }
    if (_statusError != null) {
      return 'Pass status could not be verified. Retry before sharing.';
    }
    if (pass.displayStatus == VisitorPassDisplayStatus.expired) {
      return 'Expired passes cannot be shared. The server will reject this QR.';
    }
    if (pass.displayStatus == VisitorPassDisplayStatus.used) {
      return 'Used passes cannot be shared again.';
    }
    if (_canShare) {
      return 'Shares a QR image and validity window only; contact details and account credentials are not included. Anyone with the QR can present this pass, so share it only with the intended visitor.';
    }
    return 'Only authorized Residents or Admins can share an active pass.';
  }

  Future<void> _refreshPassStatus() async {
    setState(() {
      _loadingStatus = true;
      _statusError = null;
    });
    try {
      final VisitorRequestStatus status = await widget.passService
          .loadPassStatus(pass.visitor.id);
      if (mounted) {
        setState(() {
          _pass = _pass.withVisitorStatus(status);
          _loadingStatus = false;
        });
      }
    } on VisoraApiException catch (error) {
      if (mounted) {
        setState(() {
          _statusError = error.message;
          _loadingStatus = false;
        });
      }
    } on AuthServiceException catch (error) {
      if (mounted) {
        setState(() {
          _statusError = error.message;
          _loadingStatus = false;
        });
      }
    }
  }

  bool get _canShare =>
      widget.canViewContactDetails &&
      !_loadingStatus &&
      _statusError == null &&
      pass.displayStatus == VisitorPassDisplayStatus.approved;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final VisitorPassDisplayStatus status = pass.displayStatus;
    return Scaffold(
      appBar: AppBar(title: const Text('Digital visitor pass')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient:
                          theme.extension<VisoraGradients>()?.brand ??
                          VisoraGradients.light.brand,
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.verified_user_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'VISORA',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: Colors.white,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              Text(
                                'Visitor entry pass',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _PassStatusBadge(status: status),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          pass.visitor.name,
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pass.visitor.purpose,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _PassDetail(
                          icon: Icons.home_outlined,
                          label: 'Host / unit',
                          value:
                              '${pass.visitor.residentName} · ${pass.visitor.unit}',
                        ),
                        if (widget.canViewContactDetails &&
                            pass.visitor.phone != null &&
                            pass.visitor.phone!.trim().isNotEmpty) ...<Widget>[
                          const SizedBox(height: 10),
                          _PassDetail(
                            icon: Icons.phone_outlined,
                            label: 'Visitor contact',
                            value: pass.visitor.phone!,
                          ),
                        ],
                        const SizedBox(height: 10),
                        _PassDetail(
                          icon: Icons.login_rounded,
                          label: 'Scheduled arrival',
                          value: _formatDateTime(pass.validFrom),
                        ),
                        const SizedBox(height: 10),
                        _PassDetail(
                          icon: Icons.logout_rounded,
                          label: 'Expected departure',
                          value: _formatDateTime(pass.validUntil),
                        ),
                        const SizedBox(height: 16),
                        _ValidityNotice(pass: pass),
                        if (_loadingStatus) ...<Widget>[
                          const SizedBox(height: 8),
                          const LinearProgressIndicator(),
                          const SizedBox(height: 4),
                          Text(
                            'Refreshing pass status securely…',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ] else if (_statusError != null) ...<Widget>[
                          const SizedBox(height: 8),
                          _PassStatusError(
                            message: _statusError!,
                            onRetry: _refreshPassStatus,
                          ),
                        ] else ...<Widget>[
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _refreshPassStatus,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Refresh status'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        LayoutBuilder(
                          builder:
                              (
                                BuildContext context,
                                BoxConstraints constraints,
                              ) {
                                final double qrSize =
                                    (constraints.maxWidth - 24)
                                        .clamp(0.0, 220.0)
                                        .toDouble();
                                return Center(
                                  child: RepaintBoundary(
                                    key: _qrImageKey,
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      child: QrImageView(
                                        data: pass.token,
                                        size: qrSize,
                                        backgroundColor: Colors.white,
                                        semanticsLabel: 'Secure Visora visitor pass QR code',
                                        eyeStyle: const QrEyeStyle(
                                          eyeShape: QrEyeShape.square,
                                          color: Color(0xFF2563EB),
                                        ),
                                        dataModuleStyle:
                                            const QrDataModuleStyle(
                                              dataModuleShape:
                                                  QrDataModuleShape.square,
                                              color: Color(0xFF1E1B4B),
                                            ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                        ),
                        const SizedBox(height: 14),
                        Text(
                          status == VisitorPassDisplayStatus.expired ||
                                  status == VisitorPassDisplayStatus.used
                              ? 'This QR is retained for reference. The server will reject expired or used passes.'
                              : 'This QR contains only a private pass token. Visitor details are retrieved securely by authorized staff when it is scanned.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: !_canShare || _sharing ? null : _sharePass,
                          icon: _sharing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.ios_share_rounded),
                          label: Text(
                            _sharing
                                ? 'Preparing pass…'
                                : 'Share / save QR pass',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _shareHint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sharePass() async {
    if (!_canShare || _sharing) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Share visitor pass?'),
        content: const Text(
          'The attached QR can be presented at the entrance until it expires. Share it only with the intended visitor. Personal contact details and account credentials are not included.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _sharing = true);
    final RenderObject? originObject = context.findRenderObject();
    final Rect? shareOrigin = originObject is RenderBox && originObject.hasSize
        ? originObject.localToGlobal(Offset.zero) & originObject.size
        : null;
    try {
      await WidgetsBinding.instance.endOfFrame;
      final RenderObject? renderObject = _qrImageKey.currentContext
          ?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        _showShareError('The visitor QR image is not ready yet. Please retry.');
        return;
      }

      final ui.Image image = await renderObject.toImage(pixelRatio: 3);
      Uint8List? pngBytes;
      try {
        final ByteData? data = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data != null) {
          pngBytes = data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          );
        }
      } finally {
        image.dispose();
      }
      if (pngBytes == null) {
        _showShareError('The visitor QR image could not be prepared.');
        return;
      }

      final String shareText =
          'Visora visitor pass\n'
          'Valid from ${_formatDateTime(pass.validFrom)}\n'
          'Expires ${_formatDateTime(pass.validUntil)}\n'
          'Present the attached QR at the entrance.';
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(
              pngBytes,
              mimeType: 'image/png',
              name: 'visora-visitor-pass.png',
            ),
          ],
          fileNameOverrides: const <String>['visora-visitor-pass.png'],
          subject: 'Visora visitor pass',
          text: shareText,
          sharePositionOrigin: shareOrigin,
          downloadFallbackEnabled: true,
        ),
      );
    } on PlatformException catch (error) {
      _showShareError(
        error.message ?? 'The pass could not be shared on this device.',
      );
    } on FormatException catch (error) {
      _showShareError(error.message);
    } on MissingPluginException {
      _showShareError('Pass sharing is unavailable on this platform.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _showShareError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

class _PassStatusBadge extends StatelessWidget {
  const _PassStatusBadge({required this.status});

  final VisitorPassDisplayStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      VisitorPassDisplayStatus.approved => const Color(0xFF16845B),
      VisitorPassDisplayStatus.used => const Color(0xFF475569),
      VisitorPassDisplayStatus.expired ||
      VisitorPassDisplayStatus.rejected => const Color(0xFFB42318),
      VisitorPassDisplayStatus.pending => const Color(0xFFB87916),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        status.label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ValidityNotice extends StatelessWidget {
  const _ValidityNotice({required this.pass});

  final VisitorQrPass pass;

  @override
  Widget build(BuildContext context) {
    final VisitorPassDisplayStatus status = pass.displayStatus;
    final bool expired = status == VisitorPassDisplayStatus.expired;
    final bool used = status == VisitorPassDisplayStatus.used;
    final Color color = expired || used
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    final String message = switch (status) {
      VisitorPassDisplayStatus.expired => 'Expired: the scheduled departure time has passed on this device. The server confirms validity when scanned.',
      VisitorPassDisplayStatus.used =>
        'Used: this pass has been checked out and cannot be used again.',
      VisitorPassDisplayStatus.rejected =>
        'Rejected visitor requests do not have a valid pass.',
      VisitorPassDisplayStatus.pending =>
        'A pass is available only after the request is approved.',
      VisitorPassDisplayStatus.approved =>
        'Valid from ${_format(pass.validFrom)} until ${_format(pass.validUntil)}.',
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            expired || used
                ? Icons.error_outline_rounded
                : Icons.schedule_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  String _format(DateTime value) {
    final DateTime local = value.toLocal();
    final String day = local.day.toString().padLeft(2, '0');
    final String month = local.month.toString().padLeft(2, '0');
    final String hour = local.hour.toString().padLeft(2, '0');
    final String minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} · $hour:$minute';
  }
}

class _PassDetail extends StatelessWidget {
  const _PassDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(icon, color: theme.colorScheme.primary, size: 19),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: theme.textTheme.labelSmall),
              Text(value, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _PassStatusError extends StatelessWidget {
  const _PassStatusError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Color error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Could not refresh the latest pass status. The displayed status is from pass issuance. $message',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: error),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }
}
