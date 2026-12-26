import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/fire_equipment.dart';
import '../services/auth_service.dart';
import '../services/fire_safety_service.dart';
import '../services/visora_api_client.dart';
import 'fire_safety_dialogs.dart';

enum _FireView { equipment, alerts, history }

class FireSafetyScreen extends StatefulWidget {
  const FireSafetyScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<FireSafetyScreen> createState() => _FireSafetyScreenState();
}

class _FireSafetyScreenState extends State<FireSafetyScreen> {
  late final FireSafetyService _service =
      FireSafetyService(widget.authService.apiClient);
  final TextEditingController _search = TextEditingController();
  final TextEditingController _historySearch = TextEditingController();

  _FireView _view = _FireView.equipment;
  FireSafetySummary _summary = FireSafetySummary.empty;
  List<FireEquipment> _equipment = <FireEquipment>[];
  List<FireInspectionRecord> _inspections = <FireInspectionRecord>[];

  String _statusFilter = 'all';
  String _typeFilter = 'all';
  String _zoneFilter = 'all';
  String _resultFilter = 'all';
  bool _loading = true;
  bool _sendingReminders = false;
  String? _error;
  int _loadVersion = 0;
  Timer? _searchTimer;

  bool get _hasAccess =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  bool get _isAdmin => widget.user.role == UserRole.admin;

  @override
  void initState() {
    super.initState();
    if (_hasAccess) {
      unawaited(_load());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    _historySearch.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final FireSafetySummary summary = await _service.loadSummary();
      final List<FireEquipment> equipment = await _service.loadEquipment(
        search: _search.text,
        status: _statusFilter,
        type: _typeFilter,
        zone: _zoneFilter,
        alertsOnly: _view == _FireView.alerts,
      );
      final List<FireInspectionRecord> inspections = _view == _FireView.history
          ? await _service.loadInspections(
              search: _historySearch.text,
              result: _resultFilter,
            )
          : _inspections;
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _summary = summary;
        _equipment = equipment;
        _inspections = inspections;
      });
    } on VisoraApiException catch (e) {
      if (mounted && version == _loadVersion) {
        setState(() => _error = e.message);
      }
    } on AuthServiceException catch (e) {
      if (mounted && version == _loadVersion) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted && version == _loadVersion) {
        setState(() => _loading = false);
      }
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _openEditor([FireEquipment? item]) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (_) => FireEquipmentEditorDialog(
        service: _service,
        equipment: item,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            item == null ? 'Equipment added.' : 'Equipment updated.',
          ),
        ),
      );
      await _load();
    }
  }

  Future<void> _openDetail(FireEquipment item) async {
    FireEquipment detail = item;
    try {
      detail = await _service.loadEquipmentItem(item.id);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    }
    if (!mounted) return;
    final bool? changed = await showDialog<bool>(
      context: context,
      builder: (_) => FireEquipmentDetailDialog(
        service: _service,
        initialEquipment: detail,
        isAdmin: _isAdmin,
        onEdit: () => _openEditor(detail),
      ),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _deleteEquipment(FireEquipment item) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Remove fire equipment?'),
        content: Text(
          'Remove ${item.name} (${item.assetCode}) and its inspection history?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _service.deleteEquipment(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Removed ${item.assetCode}.')),
        );
      }
      await _load();
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _sendReminders() async {
    setState(() => _sendingReminders = true);
    try {
      final int count = await _service.sendReminders();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'No expiring or overdue equipment reminders needed.'
                : 'Sent $count maintenance/expiry reminder notification(s).',
          ),
        ),
      );
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sendingReminders = false);
    }
  }

  List<String> get _zones {
    final Set<String> zones = <String>{'all'};
    for (final FireEquipment item in _equipment) {
      if (item.zone.trim().isNotEmpty) zones.add(item.zone.trim());
    }
    return zones.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasAccess) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 40,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Access restricted',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Only Admin and Security staff can manage fire safety '
                      'equipment and inspections.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final ColorScheme colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Fire safety & equipment',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  'Track extinguishers, schedules, expiry alerts and inspections.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            if (_isAdmin)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _sendingReminders ? null : _sendReminders,
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: Text(
                      _sendingReminders ? 'Sending…' : 'Send reminders',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add equipment'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _FireKpiCard(
              label: 'Operational',
              value: '${_summary.operational}',
              icon: Icons.verified_outlined,
              color: const Color(0xFF16845B),
            ),
            _FireKpiCard(
              label: 'Alerts active',
              value: '${_summary.alertsTotal}',
              icon: Icons.warning_amber_rounded,
              color: colors.error,
            ),
            _FireKpiCard(
              label: 'Overdue inspect.',
              value: '${_summary.inspectionOverdue}',
              icon: Icons.event_busy_outlined,
              color: colors.error,
            ),
            _FireKpiCard(
              label: 'Due soon (14d)',
              value: '${_summary.inspectionDueSoon}',
              icon: Icons.schedule_rounded,
              color: const Color(0xFFB87916),
            ),
            _FireKpiCard(
              label: 'Expired',
              value: '${_summary.expired}',
              icon: Icons.dangerous_outlined,
              color: colors.error,
            ),
            _FireKpiCard(
              label: 'Expiring (30d)',
              value: '${_summary.expiringSoon}',
              icon: Icons.hourglass_bottom_rounded,
              color: const Color(0xFFB87916),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<_FireView>(
            segments: const <ButtonSegment<_FireView>>[
              ButtonSegment<_FireView>(
                value: _FireView.equipment,
                icon: Icon(Icons.fire_extinguisher_outlined),
                label: Text('Equipment'),
              ),
              ButtonSegment<_FireView>(
                value: _FireView.alerts,
                icon: Icon(Icons.notifications_active_outlined),
                label: Text('Alerts'),
              ),
              ButtonSegment<_FireView>(
                value: _FireView.history,
                icon: Icon(Icons.history_rounded),
                label: Text('History'),
              ),
            ],
            selected: <_FireView>{_view},
            onSelectionChanged: (Set<_FireView> value) {
              setState(() => _view = value.first);
              unawaited(_load());
            },
          ),
        ),
        const SizedBox(height: 12),
        if (_view == _FireView.history)
          _buildHistoryFilters()
        else
          _buildEquipmentFilters(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(
              color: colors.errorContainer,
              child: ListTile(
                leading: Icon(
                  Icons.error_outline_rounded,
                  color: colors.onErrorContainer,
                ),
                title: Text(
                  _error!,
                  style: TextStyle(color: colors.onErrorContainer),
                ),
                trailing: TextButton(
                  onPressed: _load,
                  child: const Text('Retry'),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_view == _FireView.history)
          ..._buildHistoryList()
        else
          ..._buildEquipmentList(),
      ],
    );
  }

  Widget _buildEquipmentFilters() {
    final List<String> zones = _zones;
    final String safeZone = zones.contains(_zoneFilter) ? _zoneFilter : 'all';
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 280,
          child: TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'Search code, name, location or serial',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _search.clear();
                        unawaited(_load());
                      },
                      icon: const Icon(Icons.clear_rounded),
                    ),
            ),
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            initialValue: _statusFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Safety status'),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(
                value: 'all',
                child: Text('All statuses'),
              ),
              ...FireSafetyStatus.values.map(
                (FireSafetyStatus s) => DropdownMenuItem<String>(
                  value: s.value,
                  child: Text(s.label),
                ),
              ),
            ],
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _statusFilter = value);
                unawaited(_load());
              }
            },
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            initialValue: _typeFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Equipment type'),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(
                value: 'all',
                child: Text('All types'),
              ),
              ...FireEquipmentType.values.map(
                (FireEquipmentType t) => DropdownMenuItem<String>(
                  value: t.value,
                  child: Text(t.label),
                ),
              ),
            ],
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _typeFilter = value);
                unawaited(_load());
              }
            },
          ),
        ),
        SizedBox(
          width: 170,
          child: DropdownButtonFormField<String>(
            initialValue: safeZone,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Zone'),
            items: zones
                .map(
                  (String z) => DropdownMenuItem<String>(
                    value: z,
                    child: Text(z == 'all' ? 'All zones' : z),
                  ),
                )
                .toList(growable: false),
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _zoneFilter = value);
                unawaited(_load());
              }
            },
          ),
        ),
        IconButton(
          onPressed: _load,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _buildHistoryFilters() {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 280,
          child: TextField(
            controller: _historySearch,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: 'Search asset, inspector or notes',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _historySearch.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _historySearch.clear();
                        unawaited(_load());
                      },
                      icon: const Icon(Icons.clear_rounded),
                    ),
            ),
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            initialValue: _resultFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Inspection result'),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(
                value: 'all',
                child: Text('All results'),
              ),
              ...InspectionResult.values.map(
                (InspectionResult r) => DropdownMenuItem<String>(
                  value: r.value,
                  child: Text(r.label),
                ),
              ),
            ],
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _resultFilter = value);
                unawaited(_load());
              }
            },
          ),
        ),
        IconButton(
          onPressed: _load,
          tooltip: 'Refresh history',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  List<Widget> _buildEquipmentList() {
    if (_equipment.isEmpty) {
      return <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Center(
              child: Text(
                _view == _FireView.alerts
                    ? 'No active maintenance or expiry alerts.'
                    : 'No fire safety equipment matches these filters.',
              ),
            ),
          ),
        ),
      ];
    }

    return _equipment
        .map(
          (FireEquipment item) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              onTap: () => _openDetail(item),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: CircleAvatar(
                backgroundColor: fireStatusColor(context, item.effectiveStatus)
                    .withValues(alpha: 0.12),
                child: Icon(
                  Icons.local_fire_department_outlined,
                  color: fireStatusColor(context, item.effectiveStatus),
                ),
              ),
              title: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${item.name} (${item.assetCode})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FireStatusBadge(
                    label: item.effectiveStatus.label,
                    color: fireStatusColor(context, item.effectiveStatus),
                  ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  <String>[
                    '${item.type.label}${item.capacity.isNotEmpty ? ' · ${item.capacity}' : ''} · ${item.location}',
                    'Next inspection: ${formatFireDate(item.nextInspectionDue)}'
                        '${item.expiryDate != null ? ' · Expires: ${formatFireDate(item.expiryDate!)}' : ''}',
                    if (item.alertLabels.isNotEmpty)
                      'Alerts: ${item.alertLabels.join(' · ')}',
                  ].join('\n'),
                ),
              ),
              isThreeLine: true,
              trailing: Wrap(
                spacing: 0,
                children: <Widget>[
                  IconButton(
                    tooltip: 'Details & inspect',
                    onPressed: () => _openDetail(item),
                    icon: const Icon(Icons.fact_check_outlined),
                  ),
                  if (_isAdmin)
                    IconButton(
                      tooltip: 'Delete equipment',
                      onPressed: () => _deleteEquipment(item),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                ],
              ),
            ),
          ),
        )
        .toList(growable: false);
  }

  List<Widget> _buildHistoryList() {
    if (_inspections.isEmpty) {
      return const <Widget>[
        Card(
          child: Padding(
            padding: EdgeInsets.all(30),
            child: Center(
              child: Text('No inspection history matches these filters.'),
            ),
          ),
        ),
      ];
    }

    return _inspections
        .map(
          (FireInspectionRecord rec) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: inspectionResultColor(context, rec.result)
                    .withValues(alpha: 0.12),
                child: Icon(
                  rec.result == InspectionResult.passed
                      ? Icons.verified_rounded
                      : rec.result == InspectionResult.needsAttention
                          ? Icons.build_circle_outlined
                          : Icons.error_outline_rounded,
                  color: inspectionResultColor(context, rec.result),
                ),
              ),
              title: Text(
                '${rec.equipmentName} (${rec.assetCode})',
              ),
              subtitle: Text(
                <String>[
                  '${rec.location} · Pressure: ${rec.pressureStatus} · Seal: ${rec.sealIntact ? 'OK' : 'Broken'}',
                  if (rec.notes.isNotEmpty) rec.notes,
                  '${rec.inspectorName} (${rec.inspectorRole}) · ${formatFireDate(rec.inspectedAt)}',
                ].join('\n'),
              ),
              isThreeLine: true,
              trailing: FireStatusBadge(
                label: rec.result.label,
                color: inspectionResultColor(context, rec.result),
              ),
            ),
          ),
        )
        .toList(growable: false);
  }
}

class _FireKpiCard extends StatelessWidget {
  const _FireKpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      value,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: color,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
