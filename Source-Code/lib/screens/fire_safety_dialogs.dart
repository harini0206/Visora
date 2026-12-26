import 'package:material_ui/material_ui.dart';

import '../models/fire_equipment.dart';
import '../services/auth_service.dart';
import '../services/fire_safety_service.dart';
import '../services/visora_api_client.dart';

String formatFireDate(DateTime value) {
  final DateTime d = value.toLocal();
  return '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

Color fireStatusColor(BuildContext context, FireSafetyStatus status) =>
    switch (status) {
      FireSafetyStatus.operational => const Color(0xFF16845B),
      FireSafetyStatus.needsMaintenance => const Color(0xFFB87916),
      FireSafetyStatus.outOfService => Theme.of(context).colorScheme.error,
      FireSafetyStatus.expired => Theme.of(context).colorScheme.error,
    };

Color inspectionResultColor(BuildContext context, InspectionResult result) =>
    switch (result) {
      InspectionResult.passed => const Color(0xFF16845B),
      InspectionResult.needsAttention => const Color(0xFFB87916),
      InspectionResult.failed => Theme.of(context).colorScheme.error,
    };

class FireStatusBadge extends StatelessWidget {
  const FireStatusBadge({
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

class FireEquipmentEditorDialog extends StatefulWidget {
  const FireEquipmentEditorDialog({
    super.key,
    required this.service,
    this.equipment,
  });

  final FireSafetyService service;
  final FireEquipment? equipment;

  @override
  State<FireEquipmentEditorDialog> createState() =>
      _FireEquipmentEditorDialogState();
}

class _FireEquipmentEditorDialogState extends State<FireEquipmentEditorDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _assetCode =
      TextEditingController(text: widget.equipment?.assetCode ?? '');
  late final TextEditingController _name =
      TextEditingController(text: widget.equipment?.name ?? '');
  late final TextEditingController _capacity =
      TextEditingController(text: widget.equipment?.capacity ?? '');
  late final TextEditingController _manufacturer =
      TextEditingController(text: widget.equipment?.manufacturer ?? '');
  late final TextEditingController _model =
      TextEditingController(text: widget.equipment?.modelNumber ?? '');
  late final TextEditingController _serial =
      TextEditingController(text: widget.equipment?.serialNumber ?? '');
  late final TextEditingController _building =
      TextEditingController(text: widget.equipment?.building ?? '');
  late final TextEditingController _floor =
      TextEditingController(text: widget.equipment?.floor ?? '');
  late final TextEditingController _zone =
      TextEditingController(text: widget.equipment?.zone ?? 'General');
  late final TextEditingController _location =
      TextEditingController(text: widget.equipment?.location ?? '');
  late final TextEditingController _frequency = TextEditingController(
    text: '${widget.equipment?.inspectionFrequencyDays ?? 90}',
  );
  late final TextEditingController _notes =
      TextEditingController(text: widget.equipment?.notes ?? '');

  late FireEquipmentType _type =
      widget.equipment?.type ?? FireEquipmentType.extinguisherAbc;
  late FireSafetyStatus _status =
      widget.equipment?.status ?? FireSafetyStatus.operational;
  late DateTime _installedAt = widget.equipment?.installedAt ?? DateTime.now();
  late DateTime? _expiryDate = widget.equipment?.expiryDate;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _assetCode.dispose();
    _name.dispose();
    _capacity.dispose();
    _manufacturer.dispose();
    _model.dispose();
    _serial.dispose();
    _building.dispose();
    _floor.dispose();
    _zone.dispose();
    _location.dispose();
    _frequency.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isExpiry}) async {
    final DateTime initial = isExpiry
        ? (_expiryDate ?? DateTime.now().add(const Duration(days: 365)))
        : _installedAt;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2050),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isExpiry) {
        _expiryDate = picked;
      } else {
        _installedAt = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final int freq = int.tryParse(_frequency.text.trim()) ?? 90;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.saveEquipment(
        id: widget.equipment?.id,
        assetCode: _assetCode.text,
        name: _name.text,
        type: _type,
        location: _location.text,
        status: _status,
        installedAt: _installedAt,
        expiryDate: _expiryDate,
        inspectionFrequencyDays: freq,
        capacity: _capacity.text,
        manufacturer: _manufacturer.text,
        modelNumber: _model.text,
        serialNumber: _serial.text,
        building: _building.text,
        floor: _floor.text,
        zone: _zone.text,
        notes: _notes.text,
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
    final bool editing = widget.equipment != null;
    return AlertDialog(
      title: Text(editing ? 'Edit fire equipment' : 'Add fire equipment'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _assetCode,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Asset code',
                          hintText: 'FE-A-101',
                        ),
                        validator: (String? v) =>
                            v == null || v.trim().length < 2
                                ? 'Required'
                                : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<FireSafetyStatus>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: FireSafetyStatus.values
                            .map(
                              (FireSafetyStatus s) =>
                                  DropdownMenuItem<FireSafetyStatus>(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _saving
                            ? null
                            : (FireSafetyStatus? value) {
                                if (value != null) {
                                  setState(() => _status = value);
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Equipment name'),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter the equipment name.'
                      : null,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<FireEquipmentType>(
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Equipment type'),
                  items: FireEquipmentType.values
                      .map(
                        (FireEquipmentType t) =>
                            DropdownMenuItem<FireEquipmentType>(
                          value: t,
                          child: Text(t.label),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _saving
                      ? null
                      : (FireEquipmentType? value) {
                          if (value != null) setState(() => _type = value);
                        },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(
                    labelText: 'Installation location',
                    hintText: 'Block A Ground Lobby near Staircase',
                  ),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter the installation location.'
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _building,
                        decoration:
                            const InputDecoration(labelText: 'Building / Block'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _floor,
                        decoration: const InputDecoration(labelText: 'Floor'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _zone,
                        decoration: const InputDecoration(labelText: 'Zone'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _capacity,
                        decoration: const InputDecoration(
                          labelText: 'Capacity / Size',
                          hintText: '6 kg',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _frequency,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Inspect every (days)',
                        ),
                        validator: (String? v) {
                          final int? n = int.tryParse((v ?? '').trim());
                          if (n == null || n < 7 || n > 1095) {
                            return '7–1095';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextFormField(
                        controller: _manufacturer,
                        decoration:
                            const InputDecoration(labelText: 'Manufacturer'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _model,
                        decoration: const InputDecoration(labelText: 'Model'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _serial,
                  decoration: const InputDecoration(labelText: 'Serial number'),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed:
                          _saving ? null : () => _pickDate(isExpiry: false),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text('Installed: ${formatFireDate(_installedAt)}'),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _saving ? null : () => _pickDate(isExpiry: true),
                      icon: const Icon(Icons.event_busy_outlined),
                      label: Text(
                        _expiryDate == null
                            ? 'Set expiry date'
                            : 'Expires: ${formatFireDate(_expiryDate!)}',
                      ),
                    ),
                    if (_expiryDate != null)
                      IconButton(
                        tooltip: 'Clear expiry date',
                        onPressed: _saving
                            ? null
                            : () => setState(() => _expiryDate = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notes,
                  minLines: 2,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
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

class FireEquipmentDetailDialog extends StatefulWidget {
  const FireEquipmentDetailDialog({
    super.key,
    required this.service,
    required this.initialEquipment,
    required this.isAdmin,
    required this.onEdit,
  });

  final FireSafetyService service;
  final FireEquipment initialEquipment;
  final bool isAdmin;
  final VoidCallback onEdit;

  @override
  State<FireEquipmentDetailDialog> createState() =>
      _FireEquipmentDetailDialogState();
}

class _FireEquipmentDetailDialogState extends State<FireEquipmentDetailDialog> {
  late FireEquipment _item = widget.initialEquipment;
  bool _changed = false;

  Future<void> _recordInspection() async {
    final FireEquipment? updated = await showDialog<FireEquipment>(
      context: context,
      builder: (_) => _RecordInspectionDialog(
        service: widget.service,
        equipment: _item,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _item = updated;
        _changed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Inspection recorded.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color statusColor = fireStatusColor(context, _item.effectiveStatus);
    final TextTheme textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Expanded(child: Text('${_item.name} (${_item.assetCode})')),
          const SizedBox(width: 8),
          FireStatusBadge(
            label: _item.effectiveStatus.label,
            color: statusColor,
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_item.alertLabels.isNotEmpty) ...<Widget>[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _item.alertLabels
                      .map(
                        (String label) => FireStatusBadge(
                          label: label,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: 10),
              ],
              Text('Type: ${_item.type.label}'),
              Text(
                'Location: ${_item.location}'
                '${_item.building.isNotEmpty ? ' · ${_item.building}' : ''}'
                '${_item.floor.isNotEmpty ? ' · Floor ${_item.floor}' : ''}'
                ' · Zone: ${_item.zone}',
              ),
              if (_item.capacity.isNotEmpty) Text('Capacity: ${_item.capacity}'),
              if (_item.manufacturer.isNotEmpty || _item.modelNumber.isNotEmpty)
                Text(
                  'Make/Model: ${_item.manufacturer} ${_item.modelNumber}'.trim(),
                ),
              if (_item.serialNumber.isNotEmpty)
                Text('Serial: ${_item.serialNumber}'),
              const SizedBox(height: 8),
              Text(
                'Installed: ${formatFireDate(_item.installedAt)}'
                '${_item.expiryDate != null ? ' · Expires: ${formatFireDate(_item.expiryDate!)}' : ''}',
                style: textTheme.bodySmall,
              ),
              Text(
                'Inspection schedule: every ${_item.inspectionFrequencyDays} days · '
                'Next due: ${formatFireDate(_item.nextInspectionDue)}',
                style: textTheme.bodySmall,
              ),
              if (_item.lastInspectedAt != null)
                Text(
                  'Last inspected: ${formatFireDate(_item.lastInspectedAt!)}',
                  style: textTheme.bodySmall,
                ),
              if (_item.notes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(_item.notes),
              ],
              const SizedBox(height: 14),
              Text('Inspection history', style: textTheme.titleSmall),
              const SizedBox(height: 4),
              if (_item.inspections.isEmpty)
                Text('No inspections logged yet.', style: textTheme.bodySmall)
              else
                ..._item.inspections.reversed.map(
                  (FireInspectionRecord rec) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      rec.result == InspectionResult.passed
                          ? Icons.verified_rounded
                          : rec.result == InspectionResult.needsAttention
                              ? Icons.build_circle_outlined
                              : Icons.error_outline_rounded,
                      color: inspectionResultColor(context, rec.result),
                    ),
                    title: Text(
                      '${rec.result.label} · Pressure: ${rec.pressureStatus}',
                    ),
                    subtitle: Text(
                      <String>[
                        'Seal: ${rec.sealIntact ? 'OK' : 'Broken'} · '
                            'Accessible: ${rec.accessible ? 'Yes' : 'Blocked'}',
                        if (rec.notes.isNotEmpty) rec.notes,
                        '${rec.inspectorName} (${rec.inspectorRole}) · '
                            '${formatFireDate(rec.inspectedAt)}',
                      ].join('\n'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, _changed),
          child: const Text('Close'),
        ),
        if (widget.isAdmin)
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context, _changed);
              widget.onEdit();
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        FilledButton.icon(
          onPressed: _recordInspection,
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('Log inspection'),
        ),
      ],
    );
  }
}

class _RecordInspectionDialog extends StatefulWidget {
  const _RecordInspectionDialog({
    required this.service,
    required this.equipment,
  });

  final FireSafetyService service;
  final FireEquipment equipment;

  @override
  State<_RecordInspectionDialog> createState() =>
      _RecordInspectionDialogState();
}

class _RecordInspectionDialogState extends State<_RecordInspectionDialog> {
  final TextEditingController _notes = TextEditingController();
  InspectionResult _result = InspectionResult.passed;
  String _pressure = 'normal';
  bool _sealIntact = true;
  bool _accessible = true;
  late DateTime _nextDue = DateTime.now().add(
    Duration(days: widget.equipment.inspectionFrequencyDays),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickNextDue() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _nextDue,
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 1095)),
    );
    if (picked != null && mounted) setState(() => _nextDue = picked);
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final FireEquipment updated = await widget.service.recordInspection(
        widget.equipment.id,
        result: _result,
        pressureStatus: _pressure,
        sealIntact: _sealIntact,
        accessible: _accessible,
        notes: _notes.text,
        nextInspectionDue: _nextDue,
      );
      if (mounted) Navigator.pop(context, updated);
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
      title: Text('Log inspection · ${widget.equipment.assetCode}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DropdownButtonFormField<InspectionResult>(
                initialValue: _result,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Inspection result'),
                items: InspectionResult.values
                    .map(
                      (InspectionResult r) =>
                          DropdownMenuItem<InspectionResult>(
                        value: r,
                        child: Text(r.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _saving
                    ? null
                    : (InspectionResult? value) {
                        if (value != null) setState(() => _result = value);
                      },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _pressure,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Pressure gauge'),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(value: 'normal', child: Text('Normal')),
                  DropdownMenuItem<String>(value: 'low', child: Text('Low pressure')),
                  DropdownMenuItem<String>(value: 'overcharged', child: Text('Overcharged')),
                  DropdownMenuItem<String>(value: 'not_applicable', child: Text('N/A')),
                ],
                onChanged: _saving
                    ? null
                    : (String? value) {
                        if (value != null) setState(() => _pressure = value);
                      },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Safety seal intact'),
                value: _sealIntact,
                onChanged:
                    _saving ? null : (bool v) => setState(() => _sealIntact = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Clear & easily accessible'),
                value: _accessible,
                onChanged:
                    _saving ? null : (bool v) => setState(() => _accessible = v),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickNextDue,
                icon: const Icon(Icons.event_rounded),
                label: Text('Next due: ${formatFireDate(_nextDue)}'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                maxLength: 1000,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Inspection notes (optional)',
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
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: const Icon(Icons.check_rounded),
          label: Text(_saving ? 'Saving…' : 'Submit inspection'),
        ),
      ],
    );
  }
}
