import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/incident.dart';
import '../models/patrol.dart';
import '../services/auth_service.dart';
import '../services/patrol_service.dart';
import '../services/visora_api_client.dart';

String formatPatrolDateTime(DateTime value) {
  final DateTime d = value.toLocal();
  final String day = d.day.toString().padLeft(2, '0');
  final String month = d.month.toString().padLeft(2, '0');
  final String hour = d.hour.toString().padLeft(2, '0');
  final String min = d.minute.toString().padLeft(2, '0');
  return '$day/$month/${d.year} $hour:$min';
}

String formatPatrolTime(DateTime value) {
  final DateTime d = value.toLocal();
  return '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}

Color patrolStatusColor(BuildContext context, String status, {bool overdue = false}) {
  if (overdue && (status == 'scheduled' || status == 'in_progress')) {
    return Theme.of(context).colorScheme.error;
  }
  return switch (status) {
    'completed' => const Color(0xFF16845B),
    'in_progress' => Theme.of(context).colorScheme.primary,
    'missed' => Theme.of(context).colorScheme.error,
    'cancelled' => Theme.of(context).colorScheme.outline,
    _ => Theme.of(context).colorScheme.secondary,
  };
}

class PatrolStatusBadge extends StatelessWidget {
  const PatrolStatusBadge({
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

class CheckpointQrDialog extends StatefulWidget {
  const CheckpointQrDialog({
    super.key,
    required this.checkpoint,
    required this.service,
    required this.isAdmin,
  });

  final PatrolCheckpoint checkpoint;
  final PatrolService service;
  final bool isAdmin;

  @override
  State<CheckpointQrDialog> createState() => _CheckpointQrDialogState();
}

class _CheckpointQrDialogState extends State<CheckpointQrDialog> {
  late PatrolCheckpoint _checkpoint = widget.checkpoint;
  bool _busy = false;
  bool _rotated = false;
  String? _error;

  Future<void> _rotateQr() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Rotate checkpoint QR code?'),
        content: const Text(
          'The old printed QR code will stop working immediately after rotation.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Rotate QR'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final PatrolCheckpoint updated = await widget.service
          .updateCheckpoint(_checkpoint.id, regenerateQr: true);
      if (!mounted) return;
      setState(() {
        _checkpoint = updated;
        _rotated = true;
      });
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyToken() async {
    await Clipboard.setData(ClipboardData(text: _checkpoint.qrToken));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checkpoint QR token copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${_checkpoint.name} (${_checkpoint.code})'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '${_checkpoint.location} · ${_checkpoint.zone}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: QrImageView(
                  data: _checkpoint.qrToken,
                  version: QrVersions.auto,
                  size: 200,
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                _checkpoint.qrToken,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontFamily: 'monospace',
                    ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton.icon(
          onPressed: _copyToken,
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy token'),
        ),
        if (widget.isAdmin)
          OutlinedButton.icon(
            onPressed: _busy ? null : _rotateQr,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Rotate QR'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _rotated),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class CheckpointEditorDialog extends StatefulWidget {
  const CheckpointEditorDialog({
    super.key,
    required this.service,
    this.checkpoint,
  });

  final PatrolService service;
  final PatrolCheckpoint? checkpoint;

  @override
  State<CheckpointEditorDialog> createState() => _CheckpointEditorDialogState();
}

class _CheckpointEditorDialogState extends State<CheckpointEditorDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.checkpoint?.name ?? '');
  late final TextEditingController _code =
      TextEditingController(text: widget.checkpoint?.code ?? '');
  late final TextEditingController _location =
      TextEditingController(text: widget.checkpoint?.location ?? '');
  late final TextEditingController _zone =
      TextEditingController(text: widget.checkpoint?.zone ?? 'General');
  late final TextEditingController _description =
      TextEditingController(text: widget.checkpoint?.description ?? '');
  late final TextEditingController _order =
      TextEditingController(text: '${widget.checkpoint?.order ?? 0}');
  late bool _active = widget.checkpoint?.active ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _location.dispose();
    _zone.dispose();
    _description.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final int order = int.tryParse(_order.text.trim()) ?? 0;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.checkpoint == null) {
        await widget.service.createCheckpoint(
          name: _name.text,
          code: _code.text,
          location: _location.text,
          zone: _zone.text,
          description: _description.text,
          order: order,
        );
      } else {
        await widget.service.updateCheckpoint(
          widget.checkpoint!.id,
          name: _name.text,
          code: _code.text,
          location: _location.text,
          zone: _zone.text,
          description: _description.text,
          order: order,
          active: _active,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool editing = widget.checkpoint != null;
    return AlertDialog(
      title: Text(editing ? 'Edit checkpoint' : 'Add patrol checkpoint'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Checkpoint name'),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter a checkpoint name.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Checkpoint code',
                    hintText: 'e.g. CP-NORTH-01',
                  ),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter a unique code.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(labelText: 'Location'),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter the checkpoint location.'
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _zone,
                        decoration: const InputDecoration(labelText: 'Zone'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _order,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Order'),
                        validator: (String? v) {
                          final int? parsed = int.tryParse((v ?? '').trim());
                          if (parsed == null || parsed < 0) return '0+';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Instructions / description (optional)',
                  ),
                ),
                if (editing)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active checkpoint'),
                    subtitle: const Text(
                      'Inactive checkpoints cannot be added to new patrols.',
                    ),
                    value: _active,
                    onChanged: _saving
                        ? null
                        : (bool value) => setState(() => _active = value),
                  ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class SchedulePatrolDialog extends StatefulWidget {
  const SchedulePatrolDialog({
    super.key,
    required this.service,
    required this.guards,
    required this.checkpoints,
  });

  final PatrolService service;
  final List<PatrolGuardOption> guards;
  final List<PatrolCheckpoint> checkpoints;

  @override
  State<SchedulePatrolDialog> createState() => _SchedulePatrolDialogState();
}

class _SchedulePatrolDialogState extends State<SchedulePatrolDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late String? _guardId =
      widget.guards.isNotEmpty ? widget.guards.first.id : null;
  String _recurrence = 'once';
  DateTime _start = DateTime.now().add(const Duration(minutes: 15));
  DateTime _end = DateTime.now().add(const Duration(hours: 2));
  final Set<String> _selectedIds = <String>{};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool isStart}) async {
    final DateTime initial = isStart ? _start : _end;
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final DateTime combined =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isStart) {
        _start = combined;
        if (!_end.isAfter(_start)) {
          _end = _start.add(const Duration(hours: 1));
        }
      } else {
        _end = combined;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_guardId == null) {
      setState(() => _error = 'Select a guard to assign.');
      return;
    }
    if (_selectedIds.isEmpty) {
      setState(() => _error = 'Select at least one active checkpoint.');
      return;
    }
    if (!_end.isAfter(_start)) {
      setState(() => _error = 'End time must be after the start time.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.createPatrol(
        title: _title.text,
        description: _description.text,
        assignedGuardId: _guardId!,
        scheduledStart: _start,
        scheduledEnd: _end,
        recurrence: _recurrence,
        checkpointIds: _selectedIds.toList(growable: false),
      );
      if (mounted) Navigator.pop(context, true);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<PatrolCheckpoint> activeCheckpoints =
        widget.checkpoints.where((c) => c.active).toList(growable: false);
    return AlertDialog(
      title: const Text('Schedule patrol'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Patrol title',
                    hintText: 'e.g. Night Perimeter Round',
                  ),
                  validator: (String? v) => v == null || v.trim().length < 3
                      ? 'Enter a patrol title (3+ characters).'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Instructions (optional)',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _guardId,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Assign security guard'),
                  items: widget.guards
                      .map(
                        (PatrolGuardOption guard) => DropdownMenuItem<String>(
                          value: guard.id,
                          child: Text('${guard.name} (${guard.role})'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _saving
                      ? null
                      : (String? value) => setState(() => _guardId = value),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _recurrence,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Recurrence'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'once',
                      child: Text('One-time'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'daily',
                      child: Text('Daily'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'weekly',
                      child: Text('Weekly'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (String? value) {
                          if (value != null) {
                            setState(() => _recurrence = value);
                          }
                        },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed:
                          _saving ? null : () => _pickDateTime(isStart: true),
                      icon: const Icon(Icons.schedule_rounded),
                      label: Text('Start: ${formatPatrolDateTime(_start)}'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _saving ? null : () => _pickDateTime(isStart: false),
                      icon: const Icon(Icons.event_rounded),
                      label: Text('End: ${formatPatrolDateTime(_end)}'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Checkpoints (${_selectedIds.length} selected)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                if (activeCheckpoints.isEmpty)
                  Text(
                    'No active checkpoints yet. Add checkpoints first in the Checkpoints tab.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  ...activeCheckpoints.map(
                    (PatrolCheckpoint cp) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _selectedIds.contains(cp.id),
                      title: Text('${cp.name} (${cp.code})'),
                      subtitle: Text('${cp.location} · ${cp.zone}'),
                      onChanged: _saving
                          ? null
                          : (bool? checked) {
                              setState(() {
                                if (checked == true) {
                                  _selectedIds.add(cp.id);
                                } else {
                                  _selectedIds.remove(cp.id);
                                }
                              });
                            },
                    ),
                  ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.add_task_rounded),
          label: Text(_saving ? 'Scheduling…' : 'Schedule patrol'),
        ),
      ],
    );
  }
}

class PatrolDetailDialog extends StatefulWidget {
  const PatrolDetailDialog({
    super.key,
    required this.service,
    required this.initialPatrol,
    required this.isAdmin,
  });

  final PatrolService service;
  final PatrolSchedule initialPatrol;
  final bool isAdmin;

  @override
  State<PatrolDetailDialog> createState() => _PatrolDetailDialogState();
}

class _PatrolDetailDialogState extends State<PatrolDetailDialog> {
  late PatrolSchedule _patrol = widget.initialPatrol;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  Future<void> _runAction(Future<PatrolSchedule> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final PatrolSchedule updated = await action();
      if (!mounted) return;
      setState(() {
        _patrol = updated;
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

  Future<void> _openScanner([String? suggestedCode]) async {
    final PatrolSchedule? updated = await showDialog<PatrolSchedule>(
      context: context,
      builder: (_) => _CheckpointVerifyDialog(
        service: widget.service,
        patrolId: _patrol.id,
        suggestedCode: suggestedCode,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _patrol = updated;
        _changed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checkpoint verified with automatic timestamp.'),
        ),
      );
    }
  }

  Future<void> _skipCheckpoint(PatrolCheckpointVisit visit) async {
    final TextEditingController notes = TextEditingController();
    final String? reason = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('Skip ${visit.name}?'),
        content: TextField(
          controller: notes,
          maxLength: 500,
          minLines: 2,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason for skipping (min 5 characters)',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, notes.text.trim()),
            child: const Text('Confirm skip'),
          ),
        ],
      ),
    );
    notes.dispose();
    if (reason == null || reason.length < 5) return;
    await _runAction(
      () => widget.service.skipCheckpoint(
        _patrol.id,
        checkpointId: visit.checkpointId,
        notes: reason,
      ),
    );
  }

  Future<void> _reportIncident([PatrolCheckpointVisit? visit]) async {
    final PatrolIncidentResult? result = await showDialog<PatrolIncidentResult>(
      context: context,
      builder: (_) => _ReportPatrolIncidentDialog(
        service: widget.service,
        patrolId: _patrol.id,
        visit: visit,
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _patrol = result.patrol;
        _changed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Incident ${result.incidentReference} reported and linked to patrol.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color color = patrolStatusColor(
      context,
      _patrol.status,
      overdue: _patrol.overdue,
    );
    final TextTheme textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Expanded(child: Text(_patrol.title)),
          const SizedBox(width: 8),
          PatrolStatusBadge(
            label: _patrol.overdue && !_patrol.isClosed
                ? '${_patrol.statusLabel} · Overdue'
                : _patrol.statusLabel,
            color: color,
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '${_patrol.reference} · Guard: ${_patrol.assignedGuardName} · '
                '${_patrol.recurrenceLabel}',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Window: ${formatPatrolDateTime(_patrol.scheduledStart)} → '
                '${formatPatrolTime(_patrol.scheduledEnd)}',
                style: textTheme.bodySmall,
              ),
              if (_patrol.startedAt != null)
                Text(
                  'Started: ${formatPatrolDateTime(_patrol.startedAt!)}',
                  style: textTheme.bodySmall,
                ),
              if (_patrol.completedAt != null)
                Text(
                  'Completed: ${formatPatrolDateTime(_patrol.completedAt!)}',
                  style: textTheme.bodySmall,
                ),
              if (_patrol.description.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(_patrol.description),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _patrol.progressRatio,
                        minHeight: 8,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${_patrol.verifiedCount}/${_patrol.totalCheckpoints} '
                    '(${_patrol.progressPercent}%)',
                    style: textTheme.labelMedium,
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 14),
              Text('Checkpoints', style: textTheme.titleSmall),
              const SizedBox(height: 6),
              ..._patrol.checkpoints.map((PatrolCheckpointVisit visit) {
                final IconData icon = visit.isVerified
                    ? Icons.check_circle_rounded
                    : visit.isSkipped
                        ? Icons.remove_circle_outline_rounded
                        : Icons.radio_button_unchecked_rounded;
                final Color iconColor = visit.isVerified
                    ? const Color(0xFF16845B)
                    : visit.isSkipped
                        ? const Color(0xFFB87916)
                        : Theme.of(context).colorScheme.outline;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(icon, color: iconColor),
                    title: Text('${visit.name} (${visit.code})'),
                    subtitle: Text(
                      <String>[
                        '${visit.location} · ${visit.zone}',
                        if (visit.scannedAt != null)
                          '${visit.statusLabel} ${formatPatrolDateTime(visit.scannedAt!)}'
                              '${visit.verifiedVia != null ? ' via ${visit.verifiedVia!.toUpperCase()}' : ''}',
                        if (visit.notes.isNotEmpty) 'Note: ${visit.notes}',
                        if (visit.incidentReference != null)
                          'Incident: ${visit.incidentReference}',
                      ].join('\n'),
                    ),
                    isThreeLine: visit.scannedAt != null ||
                        visit.incidentReference != null,
                    trailing: _patrol.isClosed
                        ? null
                        : Wrap(
                            spacing: 0,
                            children: <Widget>[
                              if (visit.isPending)
                                IconButton(
                                  tooltip: 'Verify checkpoint',
                                  onPressed: _busy
                                      ? null
                                      : () => _openScanner(visit.code),
                                  icon: const Icon(Icons.qr_code_scanner_rounded),
                                ),
                              if (visit.isPending)
                                IconButton(
                                  tooltip: 'Skip checkpoint',
                                  onPressed: _busy
                                      ? null
                                      : () => _skipCheckpoint(visit),
                                  icon: const Icon(Icons.skip_next_rounded),
                                ),
                              IconButton(
                                tooltip: 'Report incident',
                                onPressed: _busy
                                    ? null
                                    : () => _reportIncident(visit),
                                icon: const Icon(Icons.report_problem_outlined),
                              ),
                            ],
                          ),
                  ),
                );
              }),
              const SizedBox(height: 12),
              Text('Activity timeline', style: textTheme.titleSmall),
              const SizedBox(height: 4),
              ..._patrol.activity.reversed.map(
                (PatrolActivityEntry entry) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_rounded, size: 18),
                  title: Text(entry.summary),
                  subtitle: Text(
                    '${entry.actorName} · ${entry.actorRole} · '
                    '${formatPatrolDateTime(entry.createdAt)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, _changed),
          child: const Text('Close'),
        ),
        if (!_patrol.isClosed)
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _reportIncident(),
            icon: const Icon(Icons.warning_amber_rounded),
            label: const Text('Incident'),
          ),
        if (_patrol.status == 'scheduled' && !_patrol.isClosed)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _runAction(() => widget.service.startPatrol(_patrol.id)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start'),
          ),
        if (!_patrol.isClosed)
          FilledButton.icon(
            onPressed: _busy ? null : () => _openScanner(),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan QR'),
          ),
        if (widget.isAdmin && !_patrol.isClosed)
          TextButton(
            onPressed: _busy
                ? null
                : () => _runAction(
                      () => widget.service.updatePatrol(
                        _patrol.id,
                        status: 'cancelled',
                      ),
                    ),
            child: const Text('Cancel patrol'),
          ),
      ],
    );
  }
}

class _CheckpointVerifyDialog extends StatefulWidget {
  const _CheckpointVerifyDialog({
    required this.service,
    required this.patrolId,
    this.suggestedCode,
  });

  final PatrolService service;
  final String patrolId;
  final String? suggestedCode;

  @override
  State<_CheckpointVerifyDialog> createState() =>
      _CheckpointVerifyDialogState();
}

class _CheckpointVerifyDialogState extends State<_CheckpointVerifyDialog> {
  late final TextEditingController _codeController =
      TextEditingController(text: widget.suggestedCode ?? '');
  final TextEditingController _notesController = TextEditingController();
  bool _cameraActive = false;
  bool _verifying = false;
  String? _error;

  bool get _scannerSupported {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  void dispose() {
    _codeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _verify({String? qrToken, String? checkpointCode}) async {
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final PatrolSchedule updated = await widget.service.verifyCheckpoint(
        widget.patrolId,
        qrToken: qrToken,
        checkpointCode: checkpointCode,
        notes: _notesController.text,
      );
      if (mounted) Navigator.pop(context, updated);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_verifying) return;
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        setState(() => _cameraActive = false);
        unawaited(_verify(qrToken: raw));
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verify checkpoint'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_cameraActive && _scannerSupported) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 1.25,
                    child: MobileScanner(onDetect: _onDetect),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => setState(() => _cameraActive = false),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Stop camera'),
                ),
              ] else if (_scannerSupported)
                OutlinedButton.icon(
                  onPressed: _verifying
                      ? null
                      : () => setState(() => _cameraActive = true),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Open QR camera scanner'),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Or enter checkpoint code / QR token',
                  hintText: 'e.g. CP-NORTH-01 or VISORA-CP-...',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesController,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Visit note (optional)',
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _verifying ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _verifying
              ? null
              : () {
                  final String input = _codeController.text.trim();
                  if (input.isEmpty) {
                    setState(
                      () => _error = 'Scan a QR code or enter a checkpoint code.',
                    );
                    return;
                  }
                  if (input.startsWith('VISORA-CP-')) {
                    unawaited(_verify(qrToken: input));
                  } else {
                    unawaited(_verify(checkpointCode: input));
                  }
                },
          icon: const Icon(Icons.verified_rounded),
          label: Text(_verifying ? 'Verifying…' : 'Verify'),
        ),
      ],
    );
  }
}

class _ReportPatrolIncidentDialog extends StatefulWidget {
  const _ReportPatrolIncidentDialog({
    required this.service,
    required this.patrolId,
    this.visit,
  });

  final PatrolService service;
  final String patrolId;
  final PatrolCheckpointVisit? visit;

  @override
  State<_ReportPatrolIncidentDialog> createState() =>
      _ReportPatrolIncidentDialogState();
}

class _ReportPatrolIncidentDialogState
    extends State<_ReportPatrolIncidentDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late final TextEditingController _location =
      TextEditingController(text: widget.visit?.location ?? '');
  IncidentCategory _category = IncidentCategory.securityConcern;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final PatrolIncidentResult result =
          await widget.service.reportPatrolIncident(
        widget.patrolId,
        checkpointId: widget.visit?.checkpointId,
        title: _title.text,
        description: _description.text,
        category: _category.value,
        location: _location.text,
      );
      if (mounted) Navigator.pop(context, result);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.visit == null
            ? 'Report patrol incident'
            : 'Report incident at ${widget.visit!.code}',
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DropdownButtonFormField<IncidentCategory>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: IncidentCategory.values
                      .map(
                        (IncidentCategory item) =>
                            DropdownMenuItem<IncidentCategory>(
                          value: item,
                          child: Text(item.label),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _saving
                      ? null
                      : (IncidentCategory? value) {
                          if (value != null) setState(() => _category = value);
                        },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Incident title'),
                  validator: (String? v) => v == null || v.trim().length < 5
                      ? 'Enter a title (at least 5 characters).'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(labelText: 'Location'),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter the incident location.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 3000,
                  decoration: const InputDecoration(labelText: 'Description'),
                  validator: (String? v) => v == null || v.trim().length < 10
                      ? 'Describe what happened (at least 10 characters).'
                      : null,
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.send_rounded),
          label: Text(_saving ? 'Submitting…' : 'Report incident'),
        ),
      ],
    );
  }
}
