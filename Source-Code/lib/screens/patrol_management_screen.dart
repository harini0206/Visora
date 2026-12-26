import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/patrol.dart';
import '../services/auth_service.dart';
import '../services/patrol_service.dart';
import '../services/visora_api_client.dart';
import 'patrol_dialogs.dart';

enum _PatrolView { patrols, checkpoints, myTasks }

class PatrolManagementScreen extends StatefulWidget {
  const PatrolManagementScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<PatrolManagementScreen> createState() => _PatrolManagementScreenState();
}

class _PatrolManagementScreenState extends State<PatrolManagementScreen> {
  late final PatrolService _service =
      PatrolService(widget.authService.apiClient);
  final TextEditingController _search = TextEditingController();
  final TextEditingController _checkpointSearch = TextEditingController();

  _PatrolView _view = _PatrolView.patrols;
  PatrolDashboardSummary _summary = PatrolDashboardSummary.empty;
  List<PatrolSchedule> _patrols = <PatrolSchedule>[];
  List<PatrolCheckpoint> _checkpoints = <PatrolCheckpoint>[];
  List<PatrolGuardOption> _guards = <PatrolGuardOption>[];

  String _statusFilter = 'all';
  String _guardFilter = 'all';
  String _zoneFilter = 'all';
  String _activeFilter = 'all';
  DateTimeRange? _dateRange;
  bool _liveMonitoring = true;
  bool _loading = true;
  String? _error;
  int _loadVersion = 0;
  Timer? _searchTimer;
  Timer? _liveTimer;

  bool get _hasAccess =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  bool get _isAdmin => widget.user.role == UserRole.admin;

  @override
  void initState() {
    super.initState();
    if (_hasAccess) {
      unawaited(_refreshAll());
      _startLiveTimer();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _liveTimer?.cancel();
    _search.dispose();
    _checkpointSearch.dispose();
    super.dispose();
  }

  void _startLiveTimer() {
    _liveTimer?.cancel();
    if (!_liveMonitoring) return;
    _liveTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (mounted && _hasAccess && !_loading) {
        unawaited(_refreshSilently());
      }
    });
  }

  Future<void> _refreshSilently() async {
    try {
      final PatrolDashboardSummary summary = await _service.loadDashboard();
      final List<PatrolSchedule> patrols = await _service.loadPatrols(
        search: _search.text,
        status: _statusFilter,
        guardId: _isAdmin ? _guardFilter : 'all',
        from: _dateRange?.start,
        to: _dateRange?.end,
      );
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _patrols = patrols;
      });
    } on VisoraApiException {
      // Silent background refresh keeps last known state.
    } on AuthServiceException {
      // Ignore transient auth failures during background poll.
    }
  }

  Future<void> _refreshAll() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Future<PatrolDashboardSummary> summaryFuture =
          _service.loadDashboard();
      final Future<List<PatrolSchedule>> patrolsFuture = _service.loadPatrols(
        search: _search.text,
        status: _statusFilter,
        guardId: _isAdmin ? _guardFilter : 'all',
        from: _dateRange?.start,
        to: _dateRange?.end,
      );
      final Future<List<PatrolCheckpoint>> checkpointsFuture =
          _service.loadCheckpoints(
        search: _checkpointSearch.text,
        zone: _zoneFilter,
        active: _activeFilter,
      );
      final Future<List<PatrolGuardOption>> guardsFuture = _isAdmin
          ? _service.loadGuards()
          : Future<List<PatrolGuardOption>>.value(const <PatrolGuardOption>[]);

      final PatrolDashboardSummary summary = await summaryFuture;
      final List<PatrolSchedule> patrols = await patrolsFuture;
      final List<PatrolCheckpoint> checkpoints = await checkpointsFuture;
      final List<PatrolGuardOption> guards = await guardsFuture;

      if (!mounted || version != _loadVersion) return;
      setState(() {
        _summary = summary;
        _patrols = patrols;
        _checkpoints = checkpoints;
        _guards = guards;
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
      if (mounted) unawaited(_refreshAll());
    });
  }

  Future<void> _pickDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _dateRange,
    );
    if (picked == null || !mounted) return;
    setState(() => _dateRange = picked);
    unawaited(_refreshAll());
  }

  Future<void> _openSchedulePatrol() async {
    if (_guards.isEmpty) {
      try {
        final List<PatrolGuardOption> guards = await _service.loadGuards();
        if (mounted) setState(() => _guards = guards);
      } on VisoraApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      } on AuthServiceException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      }
    }
    if (!mounted) return;
    final bool? created = await showDialog<bool>(
      context: context,
      builder: (_) => SchedulePatrolDialog(
        service: _service,
        guards: _guards,
        checkpoints: _checkpoints,
      ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Patrol scheduled and assigned.')),
      );
      await _refreshAll();
    }
  }

  Future<void> _openCheckpointEditor([PatrolCheckpoint? checkpoint]) async {
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (_) => CheckpointEditorDialog(
        service: _service,
        checkpoint: checkpoint,
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            checkpoint == null ? 'Checkpoint created.' : 'Checkpoint updated.',
          ),
        ),
      );
      await _refreshAll();
    }
  }

  Future<void> _openCheckpointQr(PatrolCheckpoint checkpoint) async {
    final bool? rotated = await showDialog<bool>(
      context: context,
      builder: (_) => CheckpointQrDialog(
        checkpoint: checkpoint,
        service: _service,
        isAdmin: _isAdmin,
      ),
    );
    if (rotated == true && mounted) {
      await _refreshAll();
    }
  }

  Future<void> _openPatrolDetail(PatrolSchedule patrol) async {
    PatrolSchedule detail = patrol;
    try {
      detail = await _service.loadPatrol(patrol.id);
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
      builder: (_) => PatrolDetailDialog(
        service: _service,
        initialPatrol: detail,
        isAdmin: _isAdmin,
      ),
    );
    if (changed == true && mounted) {
      await _refreshAll();
    }
  }

  List<String> get _availableZones {
    final Set<String> zones = <String>{'all'};
    for (final PatrolCheckpoint cp in _checkpoints) {
      if (cp.zone.trim().isNotEmpty) zones.add(cp.zone.trim());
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
                      'Only Admin and Security staff can access patrol schedules, '
                      'checkpoints and verification tools.',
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
    final List<PatrolSchedule> activeTasks = _patrols
        .where((PatrolSchedule p) => !p.isClosed)
        .toList(growable: false);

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
                  'Security patrols',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  _isAdmin
                      ? 'Schedule rounds, assign guards, monitor checkpoints & QR scans.'
                      : 'View assigned patrols, verify checkpoints via QR and report incidents.',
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
                if (_isAdmin && _view != _PatrolView.checkpoints)
                  FilledButton.icon(
                    onPressed: _openSchedulePatrol,
                    icon: const Icon(Icons.add_task_rounded),
                    label: const Text('Schedule patrol'),
                  ),
                if (_isAdmin && _view == _PatrolView.checkpoints)
                  FilledButton.icon(
                    onPressed: () => _openCheckpointEditor(),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Add checkpoint'),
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
            _MetricCard(
              label: 'In progress',
              value: '${_summary.inProgress}',
              icon: Icons.directions_walk_rounded,
              color: colors.primary,
            ),
            _MetricCard(
              label: 'Scheduled',
              value: '${_summary.scheduled}',
              icon: Icons.schedule_rounded,
              color: colors.secondary,
            ),
            _MetricCard(
              label: 'Completed',
              value: '${_summary.completed}',
              icon: Icons.task_alt_rounded,
              color: const Color(0xFF16845B),
            ),
            _MetricCard(
              label: 'Overdue / Missed',
              value: '${_summary.overdue + _summary.missed}',
              icon: Icons.warning_amber_rounded,
              color: colors.error,
            ),
            _MetricCard(
              label: 'Completion',
              value: '${_summary.completionRate}%',
              icon: Icons.analytics_outlined,
              color: colors.primary,
            ),
            _MetricCard(
              label: 'Checkpoints',
              value: '${_summary.activeCheckpoints}/${_summary.totalCheckpoints}',
              icon: Icons.qr_code_2_rounded,
              color: colors.secondary,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<_PatrolView>(
            segments: const <ButtonSegment<_PatrolView>>[
              ButtonSegment<_PatrolView>(
                value: _PatrolView.patrols,
                icon: Icon(Icons.route_rounded),
                label: Text('Patrols'),
              ),
              ButtonSegment<_PatrolView>(
                value: _PatrolView.checkpoints,
                icon: Icon(Icons.location_on_outlined),
                label: Text('Checkpoints'),
              ),
              ButtonSegment<_PatrolView>(
                value: _PatrolView.myTasks,
                icon: Icon(Icons.assignment_ind_outlined),
                label: Text('Active tasks'),
              ),
            ],
            selected: <_PatrolView>{_view},
            onSelectionChanged: (Set<_PatrolView> value) {
              setState(() => _view = value.first);
            },
          ),
        ),
        const SizedBox(height: 12),
        if (_view == _PatrolView.checkpoints)
          _buildCheckpointFilters()
        else
          _buildPatrolFilters(),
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
                  onPressed: _refreshAll,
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
        else if (_view == _PatrolView.checkpoints)
          ..._buildCheckpointsList()
        else if (_view == _PatrolView.myTasks)
          ..._buildPatrolList(
            activeTasks,
            emptyMessage: 'No active patrol tasks assigned right now.',
          )
        else ...<Widget>[
          if (_isAdmin && _summary.guardWorkload.isNotEmpty) ...<Widget>[
            _GuardWorkloadSection(workload: _summary.guardWorkload),
            const SizedBox(height: 12),
          ],
          ..._buildPatrolList(
            _patrols,
            emptyMessage: 'No patrol schedules match these filters.',
          ),
        ],
      ],
    );
  }

  Widget _buildPatrolFilters() {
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
            onSubmitted: (_) => _refreshAll(),
            decoration: InputDecoration(
              labelText: 'Search patrols, guards, checkpoints',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _search.clear();
                        unawaited(_refreshAll());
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
              DropdownMenuItem<String>(value: 'all', child: Text('All statuses')),
              DropdownMenuItem<String>(value: 'scheduled', child: Text('Scheduled')),
              DropdownMenuItem<String>(value: 'in_progress', child: Text('In progress')),
              DropdownMenuItem<String>(value: 'completed', child: Text('Completed')),
              DropdownMenuItem<String>(value: 'missed', child: Text('Missed')),
              DropdownMenuItem<String>(value: 'cancelled', child: Text('Cancelled')),
            ],
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _statusFilter = value);
                unawaited(_refreshAll());
              }
            },
          ),
        ),
        if (_isAdmin)
          SizedBox(
            width: 210,
            child: DropdownButtonFormField<String>(
              initialValue: _guardFilter,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Assigned guard'),
              items: <DropdownMenuItem<String>>[
                const DropdownMenuItem<String>(
                  value: 'all',
                  child: Text('All guards'),
                ),
                ..._guards.map(
                  (PatrolGuardOption guard) => DropdownMenuItem<String>(
                    value: guard.id,
                    child: Text(guard.name),
                  ),
                ),
              ],
              onChanged: (String? value) {
                if (value != null) {
                  setState(() => _guardFilter = value);
                  unawaited(_refreshAll());
                }
              },
            ),
          ),
        OutlinedButton.icon(
          onPressed: _pickDateRange,
          icon: const Icon(Icons.date_range_rounded),
          label: Text(
            _dateRange == null
                ? 'Date range'
                : '${_dateRange!.start.day}/${_dateRange!.start.month} – '
                    '${_dateRange!.end.day}/${_dateRange!.end.month}',
          ),
        ),
        if (_dateRange != null)
          IconButton(
            tooltip: 'Clear dates',
            onPressed: () {
              setState(() => _dateRange = null);
              unawaited(_refreshAll());
            },
            icon: const Icon(Icons.filter_alt_off_outlined),
          ),
        IconButton(
          onPressed: _refreshAll,
          tooltip: 'Refresh patrols',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _buildCheckpointFilters() {
    final List<String> zones = _availableZones;
    final String safeZone = zones.contains(_zoneFilter) ? _zoneFilter : 'all';
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 280,
          child: TextField(
            controller: _checkpointSearch,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _refreshAll(),
            decoration: InputDecoration(
              labelText: 'Search checkpoint name, code or zone',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _checkpointSearch.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _checkpointSearch.clear();
                        unawaited(_refreshAll());
                      },
                      icon: const Icon(Icons.clear_rounded),
                    ),
            ),
          ),
        ),
        SizedBox(
          width: 190,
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
                unawaited(_refreshAll());
              }
            },
          ),
        ),
        SizedBox(
          width: 180,
          child: DropdownButtonFormField<String>(
            initialValue: _activeFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Availability'),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem<String>(value: 'all', child: Text('All')),
              DropdownMenuItem<String>(value: 'true', child: Text('Active')),
              DropdownMenuItem<String>(value: 'false', child: Text('Inactive')),
            ],
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _activeFilter = value);
                unawaited(_refreshAll());
              }
            },
          ),
        ),
        IconButton(
          onPressed: _refreshAll,
          tooltip: 'Refresh checkpoints',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  List<Widget> _buildPatrolList(
    List<PatrolSchedule> patrols, {
    required String emptyMessage,
  }) {
    if (patrols.isEmpty) {
      return <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Center(child: Text(emptyMessage)),
          ),
        ),
      ];
    }
    return patrols
        .map(
          (PatrolSchedule patrol) => _PatrolCard(
            patrol: patrol,
            onOpen: () => _openPatrolDetail(patrol),
          ),
        )
        .toList(growable: false);
  }

  List<Widget> _buildCheckpointsList() {
    if (_checkpoints.isEmpty) {
      return const <Widget>[
        Card(
          child: Padding(
            padding: EdgeInsets.all(30),
            child: Center(
              child: Text('No checkpoints match these filters.'),
            ),
          ),
        ),
      ];
    }
    return _checkpoints
        .map(
          (PatrolCheckpoint cp) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: CircleAvatar(
                child: Text('#${cp.order}'),
              ),
              title: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${cp.name} (${cp.code})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  PatrolStatusBadge(
                    label: cp.active ? 'Active' : 'Inactive',
                    color: cp.active
                        ? const Color(0xFF16845B)
                        : Theme.of(context).colorScheme.outline,
                  ),
                ],
              ),
              subtitle: Text(
                '${cp.location} · Zone: ${cp.zone}'
                '${cp.description.isNotEmpty ? '\n${cp.description}' : ''}',
              ),
              isThreeLine: cp.description.isNotEmpty,
              trailing: Wrap(
                spacing: 0,
                children: <Widget>[
                  IconButton(
                    tooltip: 'View QR code',
                    onPressed: () => _openCheckpointQr(cp),
                    icon: const Icon(Icons.qr_code_2_rounded),
                  ),
                  if (_isAdmin)
                    IconButton(
                      tooltip: 'Edit checkpoint',
                      onPressed: () => _openCheckpointEditor(cp),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                ],
              ),
            ),
          ),
        )
        .toList(growable: false);
  }
}

class _PatrolCard extends StatelessWidget {
  const _PatrolCard({
    required this.patrol,
    required this.onOpen,
  });

  final PatrolSchedule patrol;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final Color color = patrolStatusColor(
      context,
      patrol.status,
      overdue: patrol.overdue,
    );
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(patrol.title, style: textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          '${patrol.reference} · ${patrol.assignedGuardName} · '
                          '${patrol.recurrenceLabel}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PatrolStatusBadge(
                    label: patrol.overdue && !patrol.isClosed
                        ? '${patrol.statusLabel} · Overdue'
                        : patrol.statusLabel,
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: patrol.progressRatio,
                        minHeight: 7,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${patrol.verifiedCount}/${patrol.totalCheckpoints} '
                    '(${patrol.progressPercent}%)',
                    style: textTheme.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: <Widget>[
                  Text(
                    'Window: ${formatPatrolDateTime(patrol.scheduledStart)} → '
                    '${formatPatrolTime(patrol.scheduledEnd)}',
                    style: textTheme.bodySmall,
                  ),
                  if (patrol.startedAt != null)
                    Text(
                      'Started: ${formatPatrolTime(patrol.startedAt!)}',
                      style: textTheme.bodySmall,
                    ),
                  if (patrol.completedAt != null)
                    Text(
                      'Completed: ${formatPatrolTime(patrol.completedAt!)}',
                      style: textTheme.bodySmall,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuardWorkloadSection extends StatelessWidget {
  const _GuardWorkloadSection({required this.workload});

  final List<PatrolGuardWorkload> workload;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Guard progress overview',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: workload
                  .map(
                    (PatrolGuardWorkload row) => Chip(
                      avatar: const Icon(Icons.security_rounded, size: 16),
                      label: Text(
                        '${row.guardName}: ${row.active} active · '
                        '${row.verifiedVisits}/${row.totalVisits} verified',
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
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
