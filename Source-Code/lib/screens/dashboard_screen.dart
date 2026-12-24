import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/dashboard_snapshot.dart';
import '../models/incident.dart';
import '../services/auth_service.dart';
import '../services/dashboard_service.dart';
import '../services/visora_api_client.dart';
import '../themes/themes.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.authService,
    required this.role,
  });

  final AuthService authService;
  final UserRole role;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardService _dashboardService = DashboardService(
    widget.authService.apiClient,
  );
  DashboardSnapshot? _snapshot;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final DashboardSnapshot snapshot = await _dashboardService.load();
      if (!mounted) return;
      setState(() => _snapshot = snapshot);
    } on VisoraApiException catch (error) {
      if (error.statusCode == 401) {
        try {
          await widget.authService.signOut();
        } on AuthServiceException catch (storageError) {
          if (mounted) {
            setState(() => _error = storageError.message);
          }
        }
        return;
      }
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final VisoraGradients gradients =
        theme.extension<VisoraGradients>() ?? VisoraGradients.light;
    final String subtitle = switch (widget.role) {
      UserRole.resident => 'Visitor activity for your household',
      UserRole.security => 'Visitor activity at your community gate',
      UserRole.admin => 'Visitor activity across your community',
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: gradients.brand,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Good to see you',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '$subtitle · ${widget.role.displayName}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh dashboard',
                        onPressed: _loading ? null : _load,
                        color: Colors.white,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (_loading && _snapshot == null)
                  const _DashboardLoading()
                else if (_error != null && _snapshot == null)
                  _DashboardError(message: _error!, onRetry: _load)
                else if (_snapshot != null) ...<Widget>[
                  if (_error != null) ...<Widget>[
                    _DashboardError(message: _error!, onRetry: _load),
                    const SizedBox(height: 14),
                  ],
                  _buildStats(context, _snapshot!.stats),
                  const SizedBox(height: 16),
                  _ParkingStatsCard(stats: _snapshot!.parking),
                  const SizedBox(height: 16),
                  if (widget.role == UserRole.admin &&
                      _snapshot!.incidentStats != null) ...<Widget>[
                    _IncidentStatsCard(stats: _snapshot!.incidentStats!),
                    const SizedBox(height: 16),
                  ],
                  LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final bool wide = constraints.maxWidth >= 760;
                          final Widget activity = _ActivityCard(
                            daily: _snapshot!.daily,
                          );
                          final Widget recent = _RecentVisitorsCard(
                            visitors: _snapshot!.recentVisitors,
                          );
                          if (!wide) {
                            return Column(
                              children: <Widget>[
                                activity,
                                const SizedBox(height: 14),
                                recent,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(flex: 5, child: activity),
                              const SizedBox(width: 14),
                              Expanded(flex: 4, child: recent),
                            ],
                          );
                        },
                  ),
                ] else
                  _DashboardError(
                    message: 'Visitor statistics are unavailable.',
                    onRetry: _load,
                  ),
                const SizedBox(height: 20),
                Text(
                  'Dashboard data is loaded from the Visora server.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStats(BuildContext context, VisitorStats stats) {
    final double availableWidth = MediaQuery.sizeOf(context).width - 40;
    final int columns = availableWidth >= 1080
        ? 5
        : availableWidth >= 700
        ? 3
        : 2;
    final double width = (availableWidth - (columns - 1) * 12) / columns;
    final List<_StatDefinition> definitions = <_StatDefinition>[
      _StatDefinition('Total visitors', stats.total, Icons.groups_rounded),
      _StatDefinition('Today', stats.today, Icons.today_rounded),
      _StatDefinition(
        'Checked in',
        stats.checkedIn,
        Icons.login_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
      _StatDefinition(
        'Checked out',
        stats.checkedOut,
        Icons.logout_rounded,
        color: const Color(0xFF16845B),
      ),
      _StatDefinition(
        'Pending',
        stats.pending,
        Icons.hourglass_top_rounded,
        color: const Color(0xFFB87916),
      ),
    ];
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: definitions
          .map(
            (_StatDefinition item) => SizedBox(
              width: width,
              child: _StatCard(definition: item),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _StatDefinition {
  const _StatDefinition(this.label, this.value, this.icon, {this.color});

  final String label;
  final int value;
  final IconData icon;
  final Color? color;
}

class _ParkingStatsCard extends StatelessWidget {
  const _ParkingStatsCard({required this.stats});

  final ParkingStats stats;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<(String, int, Color)> values = <(String, int, Color)>[
      ('Available slots', stats.available, const Color(0xFF16845B)),
      ('Reserved slots', stats.reserved, const Color(0xFFB87916)),
      ('Occupied slots', stats.occupied, const Color(0xFF7C3AED)),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Parking overview', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: values
                  .map(
                    ((String, int, Color) item) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          children: <Widget>[
                            Text(
                              item.$2.toString(),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: item.$3,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              item.$1,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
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

class _IncidentStatsCard extends StatelessWidget {
  const _IncidentStatsCard({required this.stats});

  final IncidentStats stats;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<(String, int, Color)> values = <(String, int, Color)>[
      ('Reported', stats.reported, const Color(0xFFB87916)),
      ('Under review', stats.underReview, const Color(0xFF2563EB)),
      ('In progress', stats.inProgress, const Color(0xFF7C3AED)),
      ('Resolved', stats.resolved, const Color(0xFF16845B)),
      ('Closed', stats.closed, const Color(0xFF475569)),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Incident overview',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text('${stats.total} total', style: theme.textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: values
                  .map(
                    ((String, int, Color) item) => SizedBox(
                      width: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.$2.toString(),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: item.$3,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(item.$1, style: theme.textTheme.bodySmall),
                        ],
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

class _StatCard extends StatelessWidget {
  const _StatCard({required this.definition});

  final _StatDefinition definition;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color accent = definition.color ?? colors.secondary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(definition.icon, color: accent),
            const SizedBox(height: 12),
            Text(
              definition.value.toString(),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 3),
            Text(
              definition.label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.daily});

  final List<DailyVisitorCount> daily;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int maxCount = daily.fold<int>(
      0,
      (int maximum, DailyVisitorCount item) => math.max(maximum, item.count),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Visitor activity', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Daily visits · last 7 days',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            if (daily.isEmpty)
              const _EmptyDashboardMessage(
                message: 'No visitor trend data was returned by the server.',
              )
            else
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: daily
                      .map(
                        (DailyVisitorCount item) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: <Widget>[
                                Text(
                                  item.count.toString(),
                                  style: theme.textTheme.labelSmall,
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  height: maxCount == 0
                                      ? 3
                                      : math
                                            .max(3, 82 * item.count / maxCount)
                                            .toDouble(),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    borderRadius: BorderRadius.circular(8),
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
          ],
        ),
      ),
    );
  }
}

class _RecentVisitorsCard extends StatelessWidget {
  const _RecentVisitorsCard({required this.visitors});

  final List<RecentVisitor> visitors;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Recent visitor activity', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Latest records from the server',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (visitors.isEmpty)
              const _EmptyDashboardMessage(
                message: 'No visitor records were returned.',
              )
            else
              ...visitors.map(
                (RecentVisitor visitor) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  title: Text(visitor.name),
                  subtitle: Text(_formatDate(visitor.scheduledAt)),
                  trailing: _StatusPill(status: visitor.status),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime value) {
    final DateTime date = value.toLocal();
    final String day = date.day.toString().padLeft(2, '0');
    final String month = date.month.toString().padLeft(2, '0');
    final String hour = date.hour.toString().padLeft(2, '0');
    final String minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} · $hour:$minute';
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color color = switch (status) {
      'approved' || 'checked-in' => const Color(0xFF16845B),
      'checked-out' => colors.primary,
      'rejected' => colors.error,
      _ => const Color(0xFFB87916),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        status.replaceAll('-', ' '),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DashboardLoading extends StatelessWidget {
  const _DashboardLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 52),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _DashboardError extends StatelessWidget {
  const _DashboardError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: <Widget>[
            Icon(Icons.cloud_off_rounded, color: colors.error, size: 34),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyDashboardMessage extends StatelessWidget {
  const _EmptyDashboardMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}
