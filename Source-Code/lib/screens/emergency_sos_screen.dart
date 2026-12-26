import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/emergency_alert.dart';
import '../services/auth_service.dart';
import '../services/emergency_alert_service.dart';
import '../services/visora_api_client.dart';
import 'emergency_sos_dialogs.dart';

class EmergencySosScreen extends StatefulWidget {
  const EmergencySosScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<EmergencySosScreen> createState() => _EmergencySosScreenState();
}

class _EmergencySosScreenState extends State<EmergencySosScreen> {
  late final EmergencyAlertService _service =
      EmergencyAlertService(widget.authService.apiClient);
  final TextEditingController _search = TextEditingController();

  EmergencyAlertSummary _summary = EmergencyAlertSummary.empty;
  List<EmergencyAlert> _alerts = <EmergencyAlert>[];
  String _scope = 'active';
  String _statusFilter = 'all';
  String _typeFilter = 'all';
  bool _liveMonitoring = true;
  bool _loading = true;
  String? _error;
  int _loadVersion = 0;
  Timer? _searchTimer;
  Timer? _liveTimer;

  bool get _isStaff =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _startLiveTimer();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _liveTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _startLiveTimer() {
    _liveTimer?.cancel();
    if (!_liveMonitoring) return;
    _liveTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && !_loading) {
        unawaited(_refreshSilently());
      }
    });
  }

  Future<void> _refreshSilently() async {
    try {
      final EmergencyAlertSummary summary = await _service.loadSummary();
      final List<EmergencyAlert> alerts = await _service.loadAlerts(
        search: _search.text,
        status: _statusFilter,
        type: _typeFilter,
        scope: _scope,
      );
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _alerts = alerts;
      });
    } on VisoraApiException {
      // Keep last known live state on transient failures.
    } on AuthServiceException {
      // Ignore transient auth errors during background poll.
    }
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final EmergencyAlertSummary summary = await _service.loadSummary();
      final List<EmergencyAlert> alerts = await _service.loadAlerts(
        search: _search.text,
        status: _statusFilter,
        type: _typeFilter,
        scope: _scope,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _summary = summary;
        _alerts = alerts;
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

  Future<void> _triggerSos() async {
    final EmergencyAlert? created = await showDialog<EmergencyAlert>(
      context: context,
      builder: (_) => TriggerSosDialog(
        service: _service,
        user: widget.user,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'SOS ${created.reference} sent! '
            '${created.notificationsSentCount} staff alerted.',
          ),
        ),
      );
      setState(() {
        _scope = 'active';
        _statusFilter = 'all';
      });
      await _load();
    }
  }

  Future<void> _openAlert(EmergencyAlert alert) async {
    EmergencyAlert detailed = alert;
    try {
      detailed = await _service.loadAlert(alert.id);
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
      builder: (_) => EmergencyAlertDetailDialog(
        service: _service,
        initialAlert: detailed,
        user: widget.user,
      ),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  'Emergency & SOS',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  _isStaff
                      ? 'Respond to live SOS alerts, track locations and review response history.'
                      : 'Trigger an instant SOS alert, share your live location and track response status.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                FilterChip(
                  avatar: Icon(
                    Icons.circle,
                    size: 10,
                    color: _liveMonitoring
                        ? const Color(0xFF16845B)
                        : colors.outline,
                  ),
                  label: Text(_liveMonitoring ? 'Live' : 'Paused'),
                  selected: _liveMonitoring,
                  onSelected: (bool value) {
                    setState(() => _liveMonitoring = value);
                    _startLiveTimer();
                  },
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
                  onPressed: _triggerSos,
                  icon: const Icon(Icons.sos_rounded),
                  label: const Text('Trigger SOS'),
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
            _SummaryCard(
              label: 'Active SOS',
              value: '${_summary.active}',
              icon: Icons.emergency_rounded,
              color: colors.error,
            ),
            _SummaryCard(
              label: 'Acknowledged',
              value: '${_summary.acknowledged}',
              icon: Icons.mark_chat_read_outlined,
              color: const Color(0xFFB87916),
            ),
            _SummaryCard(
              label: 'Responding',
              value: '${_summary.responding}',
              icon: Icons.directions_run_rounded,
              color: colors.primary,
            ),
            _SummaryCard(
              label: 'Resolved',
              value: '${_summary.resolved}',
              icon: Icons.verified_rounded,
              color: const Color(0xFF16845B),
            ),
            _SummaryCard(
              label: 'Critical open',
              value: '${_summary.criticalActive}',
              icon: Icons.priority_high_rounded,
              color: colors.error,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<String>(
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'active',
                icon: Icon(Icons.notifications_active_outlined),
                label: Text('Live alerts'),
              ),
              ButtonSegment<String>(
                value: 'history',
                icon: Icon(Icons.history_rounded),
                label: Text('Response history'),
              ),
            ],
            selected: <String>{_scope},
            onSelectionChanged: (Set<String> value) {
              setState(() {
                _scope = value.first;
                _statusFilter = 'all';
              });
              unawaited(_load());
            },
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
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
                  labelText: 'Search ref, person, unit or location',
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
                decoration: const InputDecoration(labelText: 'Status'),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem<String>(value: 'all', child: Text('All')),
                  DropdownMenuItem<String>(value: 'active', child: Text('Active SOS')),
                  DropdownMenuItem<String>(value: 'acknowledged', child: Text('Acknowledged')),
                  DropdownMenuItem<String>(value: 'responding', child: Text('Responding')),
                  DropdownMenuItem<String>(value: 'resolved', child: Text('Resolved')),
                  DropdownMenuItem<String>(value: 'false_alarm', child: Text('False alarm')),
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
              width: 210,
              child: DropdownButtonFormField<String>(
                initialValue: _typeFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Emergency type'),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: 'all',
                    child: Text('All types'),
                  ),
                  ...EmergencyType.values.map(
                    (EmergencyType t) => DropdownMenuItem<String>(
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
            IconButton(
              onPressed: _load,
              tooltip: 'Refresh alerts',
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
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
        else if (_alerts.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(30),
              child: Center(
                child: Text(
                  _scope == 'active'
                      ? 'No active emergency alerts right now.'
                      : 'No emergency response history matches these filters.',
                ),
              ),
            ),
          )
        else
          ..._alerts.map(
            (EmergencyAlert alert) => _AlertCard(
              alert: alert,
              onTap: () => _openAlert(alert),
            ),
          ),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.alert,
    required this.onTap,
  });

  final EmergencyAlert alert;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = emergencyStatusColor(context, alert.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(emergencyTypeIcon(alert.type), color: color),
        ),
        title: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${alert.type.label} · ${alert.reference}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            EmergencyBadge(label: alert.status.label, color: color),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            <String>[
              '${alert.triggeredByName}'
                  '${alert.triggeredByUnit.isNotEmpty ? ' (${alert.triggeredByUnit})' : ''}'
                  ' · ${alert.currentLocation.label}',
              if (alert.currentLocation.hasCoordinates)
                'GPS: ${alert.currentLocation.coordinatesLabel}',
              'Triggered ${formatEmergencyDateTime(alert.createdAt)}'
                  '${alert.assignedResponderName != null ? ' · Responder: ${alert.assignedResponderName}' : ''}',
            ].join('\n'),
          ),
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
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
