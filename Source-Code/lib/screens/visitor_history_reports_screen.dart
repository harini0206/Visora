import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/visitor_history_report.dart';
import '../models/visitor_pre_registration.dart';
import '../services/auth_service.dart';
import '../services/visora_api_client.dart';
import '../services/visitor_history_service.dart';
import '../themes/themes.dart';

class VisitorHistoryReportsScreen extends StatefulWidget {
  const VisitorHistoryReportsScreen({
    super.key,
    required this.authService,
  });

  final AuthService authService;

  @override
  State<VisitorHistoryReportsScreen> createState() =>
      _VisitorHistoryReportsScreenState();
}

class _VisitorHistoryReportsScreenState
    extends State<VisitorHistoryReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late final VisitorHistoryService _service = VisitorHistoryService(
    widget.authService.apiClient,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                decoration: BoxDecoration(
                  gradient:
                      theme.extension<VisoraGradients>()?.brand ??
                      VisoraGradients.light.brand,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.history_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Visitor history & reports',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Search authorized records and review real visitor activity.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TabBar(
                      controller: _tabs,
                      tabs: const <Widget>[
                        Tab(text: 'History'),
                        Tab(text: 'Reports'),
                      ],
                      indicatorColor: Colors.white,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white.withValues(
                        alpha: 0.78,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              _VisitorHistoryTab(service: _service),
              _VisitorReportsTab(service: _service),
            ],
          ),
        ),
      ],
    );
  }
}

enum _HistoryDateFilter {
  all('All dates'),
  today('Today'),
  week('This week'),
  month('This month'),
  custom('Custom');

  const _HistoryDateFilter(this.label);

  final String label;
}

class _VisitorHistoryTab extends StatefulWidget {
  const _VisitorHistoryTab({required this.service});

  final VisitorHistoryService service;

  @override
  State<_VisitorHistoryTab> createState() => _VisitorHistoryTabState();
}

class _VisitorHistoryTabState extends State<_VisitorHistoryTab> {
  final TextEditingController _searchController = TextEditingController();
  List<VisitorRecord> _records = <VisitorRecord>[];
  _HistoryDateFilter _dateFilter = _HistoryDateFilter.all;
  DateTimeRange? _customRange;
  VisitorRequestStatus? _statusFilter;
  Timer? _searchTimer;
  String _search = '';
  String? _error;
  bool _loading = true;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?) _dateBounds() {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    DateTime? start;
    DateTime? end;
    switch (_dateFilter) {
      case _HistoryDateFilter.all:
        return (null, null);
      case _HistoryDateFilter.today:
        start = today;
        end = today;
      case _HistoryDateFilter.week:
        start = today.subtract(Duration(days: today.weekday - 1));
        end = today;
      case _HistoryDateFilter.month:
        start = DateTime(today.year, today.month);
        end = today;
      case _HistoryDateFilter.custom:
        final DateTimeRange? range = _customRange;
        if (range == null) return (null, null);
        start = DateTime(range.start.year, range.start.month, range.start.day);
        end = DateTime(range.end.year, range.end.month, range.end.day);
    }
    final DateTime endOfDay = DateTime(
      end.year,
      end.month,
      end.day,
      23,
      59,
      59,
      999,
    );
    return (start, endOfDay);
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    final (DateTime?, DateTime?) bounds = _dateBounds();
    setState(() {
      _loading = true;
      _error = null;
      _records = <VisitorRecord>[];
    });
    try {
      final List<VisitorRecord> records = await widget.service.loadVisitors(
        from: bounds.$1,
        to: bounds.$2,
        status: _statusFilter,
        search: _search,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } on VisoraApiException catch (error) {
      _setError(error.message, version);
    } on AuthServiceException catch (error) {
      _setError(error.message, version);
    }
  }

  void _setError(String message, int version) {
    if (!mounted || version != _loadVersion) return;
    setState(() {
      _error = message;
      _records = <VisitorRecord>[];
      _loading = false;
    });
  }

  void _onSearchChanged(String value) {
    _search = value;
    _searchTimer?.cancel();
    _searchTimer = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_load()),
    );
  }

  Future<void> _setDateFilter(_HistoryDateFilter filter) async {
    if (filter == _HistoryDateFilter.custom) {
      final DateTime now = DateTime.now();
      final DateTimeRange? picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(2099, 12, 31),
        initialDateRange:
            _customRange ??
            DateTimeRange(
              start: DateTime(now.year, now.month, now.day),
              end: DateTime(now.year, now.month, now.day),
            ),
      );
      if (picked == null || !mounted) return;
      setState(() {
        _customRange = picked;
        _dateFilter = filter;
      });
    } else {
      setState(() => _dateFilter = filter);
    }
    unawaited(_load());
  }

  Future<void> _setStatusFilter(VisitorRequestStatus? status) async {
    if (_statusFilter == status) return;
    setState(() => _statusFilter = status);
    await _load();
  }

  Future<void> _exportCsv() async {
    if (_records.isEmpty) return;
    final List<List<String>> rows = <List<String>>[
      <String>[
        'Visitor',
        'Phone',
        'Resident',
        'Unit',
        'Visit date',
        'Check-in time',
        'Check-out time',
        'Status',
        'Purpose',
        'Vehicle',
      ],
      ..._records.map(
        (VisitorRecord record) => <String>[
          record.name,
          record.phone ?? '',
          record.residentName,
          record.unit,
          _formatDateTime(record.scheduledAt),
          _formatDateTime(record.checkedInAt),
          _formatDateTime(record.checkedOutAt),
          record.status.label,
          record.purpose,
          record.vehicle,
        ],
      ),
    ];
    final String csv = rows
        .map((List<String> row) => row.map(_csvValue).join(','))
        .join('\r\n');
    final String fileDate = DateTime.now().toIso8601String().substring(0, 10);
    final String fileName = 'visora-visitor-history-$fileDate.csv';
    try {
      final RenderObject? renderObject = context.findRenderObject();
      final Rect? shareOrigin =
          renderObject is RenderBox && renderObject.hasSize
          ? renderObject.localToGlobal(Offset.zero) & renderObject.size
          : null;
      final ShareResult result = await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(
              Uint8List.fromList(utf8.encode('\uFEFF$csv')),
              mimeType: 'text/csv',
              name: fileName,
            ),
          ],
          fileNameOverrides: <String>[fileName],
          subject: 'Visora visitor history',
          sharePositionOrigin: shareOrigin,
          downloadFallbackEnabled: true,
        ),
      );
      if (result.status == ShareResultStatus.unavailable && mounted) {
        _showExportError('CSV export is unavailable on this platform.');
      }
    } on PlatformException catch (error) {
      _showExportError(
        error.message ?? 'The visitor report could not be exported.',
      );
    } on MissingPluginException {
      _showExportError('CSV export is unavailable on this platform.');
    } on FormatException catch (error) {
      _showExportError(error.message);
    }
  }

  String _csvValue(String value) => '"${value.replaceAll('"', '""')}"';

  void _showExportError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Visitor history',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh visitor history',
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      OutlinedButton.icon(
                        onPressed: _records.isEmpty || _loading
                            ? null
                            : _exportCsv,
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Export CSV'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText:
                          'Search visitor, phone, purpose, unit or vehicle',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _HistoryDateFilter.values
                          .map(
                            (_HistoryDateFilter filter) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  filter == _HistoryDateFilter.custom &&
                                          _dateFilter == filter &&
                                          _customRange != null
                                      ? '${_formatDate(_customRange!.start)}–${_formatDate(_customRange!.end)}'
                                      : filter.label,
                                ),
                                selected: _dateFilter == filter,
                                onSelected: (_) =>
                                    unawaited(_setDateFilter(filter)),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children:
                          <VisitorRequestStatus?>[
                                null,
                                VisitorRequestStatus.checkedIn,
                                VisitorRequestStatus.checkedOut,
                                VisitorRequestStatus.pending,
                                VisitorRequestStatus.rejected,
                                VisitorRequestStatus.approved,
                              ]
                              .map((VisitorRequestStatus? status) {
                                final String label =
                                    status?.label ?? 'All statuses';
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(label),
                                    selected: _statusFilter == status,
                                    onSelected: (_) =>
                                        unawaited(_setStatusFilter(status)),
                                  ),
                                );
                              })
                              .toList(growable: false),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_error != null) ...<Widget>[
                    _HistoryError(message: _error!, onRetry: _load),
                    const SizedBox(height: 12),
                  ],
                  if (_loading && _records.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 52),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_records.isEmpty)
                    const _HistoryEmpty()
                  else ...<Widget>[
                    Text(
                      '${_records.length} visitor ${_records.length == 1 ? 'record' : 'records'}',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    ..._records.map(
                      (VisitorRecord record) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _VisitorHistoryCard(record: record),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'History is loaded from records authorized for your account.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VisitorHistoryCard extends StatelessWidget {
  const _VisitorHistoryCard({required this.record});

  final VisitorRecord record;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final String phone = record.phone?.trim() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(record.name, style: theme.textTheme.titleMedium),
                      if (phone.isNotEmpty)
                        Text(
                          phone,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                _VisitorStatusPill(status: record.status),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 18,
              runSpacing: 10,
              children: <Widget>[
                _HistoryDetail(
                  icon: Icons.home_outlined,
                  label: 'Host / unit',
                  value: '${record.residentName} · ${record.unit}',
                ),
                _HistoryDetail(
                  icon: Icons.calendar_month_outlined,
                  label: 'Visit date',
                  value: _formatDateTime(record.scheduledAt),
                ),
                _HistoryDetail(
                  icon: Icons.login_rounded,
                  label: 'Check-in',
                  value: _formatDateTime(record.checkedInAt),
                ),
                _HistoryDetail(
                  icon: Icons.logout_rounded,
                  label: 'Check-out',
                  value: _formatDateTime(record.checkedOutAt),
                ),
                _HistoryDetail(
                  icon: Icons.notes_rounded,
                  label: 'Purpose',
                  value: record.purpose,
                ),
                if (record.vehicle.trim().isNotEmpty)
                  _HistoryDetail(
                    icon: Icons.directions_car_outlined,
                    label: 'Vehicle',
                    value: record.vehicle,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryDetail extends StatelessWidget {
  const _HistoryDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 235,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(value, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VisitorStatusPill extends StatelessWidget {
  const _VisitorStatusPill({required this.status});

  final VisitorRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color color = switch (status) {
      VisitorRequestStatus.approved ||
      VisitorRequestStatus.checkedIn => const Color(0xFF16845B),
      VisitorRequestStatus.checkedOut => colors.primary,
      VisitorRequestStatus.rejected => colors.error,
      VisitorRequestStatus.pending => const Color(0xFFB87916),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        status.label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.history_toggle_off_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No visitor records match these filters.',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Color error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: error)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _VisitorReportsTab extends StatefulWidget {
  const _VisitorReportsTab({required this.service});

  final VisitorHistoryService service;

  @override
  State<_VisitorReportsTab> createState() => _VisitorReportsTabState();
}

class _VisitorReportsTabState extends State<_VisitorReportsTab> {
  String _period = 'week';
  VisitorReport? _report;
  String? _error;
  bool _loading = true;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final VisitorReport report = await widget.service.loadReport(_period);
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } on VisoraApiException catch (error) {
      _setError(error.message, version);
    } on AuthServiceException catch (error) {
      _setError(error.message, version);
    }
  }

  void _setError(String message, int version) {
    if (!mounted || version != _loadVersion) return;
    setState(() {
      _error = message;
      _report = null;
      _loading = false;
    });
  }

  Future<void> _selectPeriod(String period) async {
    if (period == _period) return;
    setState(() {
      _period = period;
      _report = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Visitor reports',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh report',
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children:
                        <(String, String)>[
                              ('day', 'Today'),
                              ('week', 'This week'),
                              ('month', 'This month'),
                            ]
                            .map(
                              ((String, String) item) => ChoiceChip(
                                label: Text(item.$2),
                                selected: _period == item.$1,
                                onSelected: (_) =>
                                    unawaited(_selectPeriod(item.$1)),
                              ),
                            )
                            .toList(growable: false),
                  ),
                  const SizedBox(height: 14),
                  if (_error != null)
                    _HistoryError(message: _error!, onRetry: _load)
                  else if (_loading && _report == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 54),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_report != null) ...<Widget>[
                    _ReportMetrics(metrics: _report!.metrics),
                    const SizedBox(height: 14),
                    _DailyVisitorChart(daily: _report!.daily, period: _period),
                    const SizedBox(height: 14),
                    _StatusBreakdown(report: _report!),
                    const SizedBox(height: 12),
                    Text(
                      'Approved visits include approved, checked-in and checked-out records. Counts are calculated from authorized server records.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportMetrics extends StatelessWidget {
  const _ReportMetrics({required this.metrics});

  final VisitorReportMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final List<(String, int, IconData, Color)> values =
        <(String, int, IconData, Color)>[
          (
            'Total visitors',
            metrics.totalVisitors,
            Icons.groups_rounded,
            const Color(0xFF2563EB),
          ),
          (
            'Approved visits',
            metrics.approvedVisits,
            Icons.verified_outlined,
            const Color(0xFF16845B),
          ),
          (
            'Rejected',
            metrics.rejectedRequests,
            Icons.block_outlined,
            const Color(0xFFB42318),
          ),
          (
            'Currently checked in',
            metrics.currentlyCheckedIn,
            Icons.login_rounded,
            const Color(0xFF7C3AED),
          ),
          (
            'Completed visits',
            metrics.completedVisits,
            Icons.task_alt_rounded,
            const Color(0xFF475569),
          ),
        ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= 1000
            ? 5
            : constraints.maxWidth >= 650
            ? 3
            : 2;
        final double width =
            (constraints.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: values
              .map(
                ((String, int, IconData, Color) item) => SizedBox(
                  width: width,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(item.$3, color: item.$4),
                          const SizedBox(height: 9),
                          Text(
                            item.$2.toString(),
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            item.$1,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        );
      },
    );
  }
}

class _DailyVisitorChart extends StatelessWidget {
  const _DailyVisitorChart({required this.daily, required this.period});

  final List<VisitorDayCount> daily;
  final String period;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int maxCount = daily.fold<int>(
      0,
      (int maximum, VisitorDayCount item) => math.max(maximum, item.visitors),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Visits by scheduled date',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(switch (period) {
              'day' => 'Daily visitor total',
              'month' => 'Daily totals for this month',
              _ => 'Daily totals for the last seven days',
            }, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            if (daily.isEmpty)
              const _HistoryEmpty()
            else
              SizedBox(
                height: 180,
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final double chartWidth = math.max(
                      constraints.maxWidth,
                      daily.length * 48.0,
                    );
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: chartWidth,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: daily
                              .map(
                                (VisitorDayCount item) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: <Widget>[
                                        Text(
                                          item.visitors.toString(),
                                          style: theme.textTheme.labelSmall,
                                        ),
                                        const SizedBox(height: 5),
                                        Container(
                                          height: maxCount == 0
                                              ? 3
                                              : math
                                                    .max(
                                                      3,
                                                      100 *
                                                          item.visitors /
                                                          maxCount,
                                                    )
                                                    .toDouble(),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary,
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 7),
                                        Text(
                                          item.day,
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusBreakdown extends StatelessWidget {
  const _StatusBreakdown({required this.report});

  final VisitorReport report;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int maximum = report.statusCounts.values.fold<int>(0, math.max);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Status breakdown', style: theme.textTheme.titleMedium),
            const SizedBox(height: 14),
            ...VisitorRequestStatus.values.map((VisitorRequestStatus status) {
              final int count = report.statusCounts[status] ?? 0;
              final Color color = switch (status) {
                VisitorRequestStatus.approved ||
                VisitorRequestStatus.checkedIn => const Color(0xFF16845B),
                VisitorRequestStatus.checkedOut => theme.colorScheme.primary,
                VisitorRequestStatus.rejected => theme.colorScheme.error,
                VisitorRequestStatus.pending => const Color(0xFFB87916),
              };
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 110,
                      child: Text(
                        status.label,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: maximum == 0 ? 0 : count / maximum,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.12),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 28,
                      child: Text(
                        count.toString(),
                        textAlign: TextAlign.end,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

String _formatDateTime(DateTime? value) {
  if (value == null) return 'Not recorded';
  final DateTime local = value.toLocal();
  final String day = local.day.toString().padLeft(2, '0');
  final String month = local.month.toString().padLeft(2, '0');
  final int hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final String minute = local.minute.toString().padLeft(2, '0');
  final String period = local.hour < 12 ? 'AM' : 'PM';
  return '$day/$month/${local.year} · $hour12:$minute $period';
}

String _formatDate(DateTime value) {
  final String day = value.day.toString().padLeft(2, '0');
  final String month = value.month.toString().padLeft(2, '0');
  return '$day/$month/${value.year}';
}
