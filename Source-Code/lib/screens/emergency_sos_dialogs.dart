import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/emergency_alert.dart';
import '../services/auth_service.dart';
import '../services/emergency_alert_service.dart';
import '../services/visora_api_client.dart';

String formatEmergencyDateTime(DateTime value) {
  final DateTime d = value.toLocal();
  final String day = d.day.toString().padLeft(2, '0');
  final String month = d.month.toString().padLeft(2, '0');
  final String hour = d.hour.toString().padLeft(2, '0');
  final String min = d.minute.toString().padLeft(2, '0');
  return '$day/$month/${d.year} $hour:$min';
}

IconData emergencyTypeIcon(EmergencyType type) => switch (type) {
      EmergencyType.medical => Icons.medical_services_outlined,
      EmergencyType.fire => Icons.local_fire_department_outlined,
      EmergencyType.securityThreat => Icons.gpp_maybe_outlined,
      EmergencyType.suspiciousActivity => Icons.visibility_outlined,
      EmergencyType.accident => Icons.car_crash_outlined,
      EmergencyType.powerHazard => Icons.bolt_rounded,
      EmergencyType.other => Icons.warning_amber_rounded,
    };

Color emergencyStatusColor(BuildContext context, EmergencyStatus status) =>
    switch (status) {
      EmergencyStatus.active => Theme.of(context).colorScheme.error,
      EmergencyStatus.acknowledged => const Color(0xFFB87916),
      EmergencyStatus.responding => Theme.of(context).colorScheme.primary,
      EmergencyStatus.resolved => const Color(0xFF16845B),
      EmergencyStatus.falseAlarm => Theme.of(context).colorScheme.outline,
    };

class EmergencyBadge extends StatelessWidget {
  const EmergencyBadge({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class TriggerSosDialog extends StatefulWidget {
  const TriggerSosDialog({
    super.key,
    required this.service,
    required this.user,
  });

  final EmergencyAlertService service;
  final AuthUser user;

  @override
  State<TriggerSosDialog> createState() => _TriggerSosDialogState();
}

class _TriggerSosDialogState extends State<TriggerSosDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _location = TextEditingController(
    text: widget.user.unit.isNotEmpty ? 'Unit ${widget.user.unit}' : '',
  );
  final TextEditingController _message = TextEditingController();
  final TextEditingController _lat = TextEditingController();
  final TextEditingController _lng = TextEditingController();
  EmergencyType _type = EmergencyType.securityThreat;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _location.dispose();
    _message.dispose();
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final String latText = _lat.text.trim();
    final String lngText = _lng.text.trim();
    double? lat;
    double? lng;
    if (latText.isNotEmpty || lngText.isNotEmpty) {
      lat = double.tryParse(latText);
      lng = double.tryParse(lngText);
      if (lat == null || lng == null || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        setState(
          () => _error = 'Enter valid latitude (-90..90) and longitude (-180..180).',
        );
        return;
      }
    }

    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final EmergencyAlert alert = await widget.service.triggerSos(
        type: _type,
        locationLabel: _location.text,
        message: _message.text,
        latitude: lat,
        longitude: lng,
      );
      if (mounted) Navigator.pop(context, alert);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color errorColor = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(Icons.emergency_rounded, color: errorColor),
          const SizedBox(width: 8),
          const Expanded(child: Text('Activate Emergency SOS')),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'This immediately notifies Admin and Security staff with your '
                  'selected emergency type and current location.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Text(
                  'Emergency type',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: EmergencyType.values
                      .map(
                        (EmergencyType type) => ChoiceChip(
                          avatar: Icon(emergencyTypeIcon(type), size: 16),
                          label: Text(type.label),
                          selected: _type == type,
                          onSelected: _sending
                              ? null
                              : (_) => setState(() => _type = type),
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(
                    labelText: 'Current location / unit',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter your current location.'
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _lat,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Latitude (opt.)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _lng,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Longitude (opt.)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _message,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Details for responders (optional)',
                  ),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(_error!, style: TextStyle(color: errorColor)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: errorColor,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.sos_rounded),
          label: Text(_sending ? 'Sending SOS…' : 'Send SOS now'),
        ),
      ],
    );
  }
}

class EmergencyAlertDetailDialog extends StatefulWidget {
  const EmergencyAlertDetailDialog({
    super.key,
    required this.service,
    required this.initialAlert,
    required this.user,
  });

  final EmergencyAlertService service;
  final EmergencyAlert initialAlert;
  final AuthUser user;

  @override
  State<EmergencyAlertDetailDialog> createState() =>
      _EmergencyAlertDetailDialogState();
}

class _EmergencyAlertDetailDialogState
    extends State<EmergencyAlertDetailDialog> {
  final TextEditingController _noteController = TextEditingController();
  late EmergencyAlert _alert = widget.initialAlert;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  bool get _isStaff =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  bool get _isOwner => _alert.triggeredById == widget.user.id;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(EmergencyStatus nextStatus) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final EmergencyAlert updated = await widget.service.updateStatus(
        _alert.id,
        status: nextStatus,
        note: _noteController.text,
      );
      if (!mounted) return;
      _noteController.clear();
      setState(() {
        _alert = updated;
        _changed = true;
      });
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addNote() async {
    final String note = _noteController.text.trim();
    if (note.length < 2) {
      setState(() => _error = 'Enter a note (at least 2 characters).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final EmergencyAlert updated =
          await widget.service.addNote(_alert.id, note);
      if (!mounted) return;
      _noteController.clear();
      setState(() {
        _alert = updated;
        _changed = true;
      });
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateLocation() async {
    final TextEditingController labelCtrl =
        TextEditingController(text: _alert.currentLocation.label);
    final TextEditingController latCtrl = TextEditingController();
    final TextEditingController lngCtrl = TextEditingController();
    final Map<String, dynamic>? payload =
        await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Update live location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: 'Location / landmark'),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: latCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Latitude'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: lngCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Longitude'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, <String, dynamic>{
              'label': labelCtrl.text.trim(),
              'lat': double.tryParse(latCtrl.text.trim()),
              'lng': double.tryParse(lngCtrl.text.trim()),
            }),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    labelCtrl.dispose();
    latCtrl.dispose();
    lngCtrl.dispose();
    if (payload == null) return;
    final String label = payload['label'] as String? ?? '';
    if (label.length < 2) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final EmergencyAlert updated = await widget.service.updateLocation(
        _alert.id,
        label: label,
        latitude: payload['lat'] as double?,
        longitude: payload['lng'] as double?,
      );
      if (!mounted) return;
      setState(() {
        _alert = updated;
        _changed = true;
      });
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color statusColor = emergencyStatusColor(context, _alert.status);
    final TextTheme textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Icon(emergencyTypeIcon(_alert.type), color: statusColor),
          const SizedBox(width: 8),
          Expanded(child: Text(_alert.type.label)),
          const SizedBox(width: 8),
          EmergencyBadge(label: _alert.status.label, color: statusColor),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '${_alert.reference} · Severity: ${_alert.severity.toUpperCase()} · '
                'Triggered ${formatEmergencyDateTime(_alert.createdAt)}',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              Text(
                'By: ${_alert.triggeredByName}'
                '${_alert.triggeredByUnit.isNotEmpty ? ' (${_alert.triggeredByUnit})' : ''}'
                '${_alert.triggeredByPhone.isNotEmpty ? ' · ${_alert.triggeredByPhone}' : ''}',
                style: textTheme.bodySmall,
              ),
              if (_alert.assignedResponderName != null)
                Text(
                  'Responder: ${_alert.assignedResponderName}',
                  style: textTheme.bodySmall,
                ),
              if (_alert.notificationsSentCount > 0)
                Text(
                  'Staff alerts sent: ${_alert.notificationsSentCount}',
                  style: textTheme.bodySmall,
                ),
              if (_alert.message.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(_alert.message),
              ],
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: Icon(Icons.my_location_rounded, color: statusColor),
                  title: Text(_alert.currentLocation.label),
                  subtitle: Text(
                    <String>[
                      if (_alert.currentLocation.hasCoordinates)
                        'GPS: ${_alert.currentLocation.coordinatesLabel}',
                      'Updated ${formatEmergencyDateTime(_alert.currentLocation.recordedAt)}',
                    ].join('\n'),
                  ),
                  trailing: _alert.isOpen
                      ? TextButton(
                          onPressed: _busy ? null : _updateLocation,
                          child: const Text('Update'),
                        )
                      : null,
                ),
              ),
              if (_alert.isOpen) ...<Widget>[
                const SizedBox(height: 12),
                TextField(
                  controller: _noteController,
                  enabled: !_busy,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Response note (optional)',
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: _busy ? null : _addNote,
                      icon: const Icon(Icons.note_add_outlined),
                      label: const Text('Add note'),
                    ),
                    if (_isStaff) ...<Widget>[
                      if (_alert.status == EmergencyStatus.active)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _updateStatus(EmergencyStatus.acknowledged),
                          child: const Text('Acknowledge'),
                        ),
                      if (_alert.status != EmergencyStatus.responding)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _updateStatus(EmergencyStatus.responding),
                          child: const Text('Responding'),
                        ),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _updateStatus(EmergencyStatus.resolved),
                        child: const Text('Resolve'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _updateStatus(EmergencyStatus.falseAlarm),
                        child: const Text('False alarm'),
                      ),
                    ] else if (_isOwner &&
                        _alert.status == EmergencyStatus.active)
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _updateStatus(EmergencyStatus.falseAlarm),
                        child: const Text('Cancel (False alarm)'),
                      ),
                  ],
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_alert.locationHistory.length > 1) ...<Widget>[
                const SizedBox(height: 12),
                Text('Location trail', style: textTheme.titleSmall),
                ..._alert.locationHistory.reversed.map(
                  (EmergencyLocationPing ping) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.pin_drop_outlined, size: 18),
                    title: Text(ping.label),
                    subtitle: Text(
                      '${ping.hasCoordinates ? '${ping.coordinatesLabel} · ' : ''}'
                      '${ping.recordedByName} · ${formatEmergencyDateTime(ping.recordedAt)}',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text('Response history', style: textTheme.titleSmall),
              const SizedBox(height: 4),
              ..._alert.history.reversed.map(
                (EmergencyAlertHistoryEntry entry) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: emergencyStatusColor(context, entry.status),
                  ),
                  title: Text(entry.note.isNotEmpty ? entry.note : entry.action),
                  subtitle: Text(
                    '${entry.actorName} · ${entry.actorRole} · '
                    '${formatEmergencyDateTime(entry.createdAt)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: _busy ? null : () => Navigator.pop(context, _changed),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
