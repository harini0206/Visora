import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/complaint.dart';
import '../services/auth_service.dart';
import '../services/complaint_service.dart';
import '../services/visora_api_client.dart';
import 'complaint_dialogs.dart';

class ComplaintManagementScreen extends StatefulWidget {
  const ComplaintManagementScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<ComplaintManagementScreen> createState() =>
      _ComplaintManagementScreenState();
}

class _ComplaintManagementScreenState extends State<ComplaintManagementScreen> {
  late final ComplaintService _service =
      ComplaintService(widget.authService.apiClient);
  final TextEditingController _search = TextEditingController();

  ComplaintSummary _summary = ComplaintSummary.empty;
  List<ComplaintRecord> _complaints = <ComplaintRecord>[];
  List<ComplaintStaffOption> _staff = <ComplaintStaffOption>[];

  String _scope = 'open';
  String _categoryFilter = 'all';
  String _priorityFilter = 'all';
  String _statusFilter = 'all';
  bool _loading = true;
  String? _error;
  int _loadVersion = 0;
  Timer? _searchTimer;

  bool get _isAdmin => widget.user.role == UserRole.admin;
  bool get _isSecurity => widget.user.role == UserRole.security;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Future<ComplaintSummary> summaryFuture = _service.loadSummary();
      final Future<List<ComplaintRecord>> listFuture = _service.loadComplaints(
        search: _search.text,
        category: _categoryFilter,
        priority: _priorityFilter,
        status: _statusFilter,
        scope: _scope,
      );
      final Future<List<ComplaintStaffOption>> staffFuture = _isAdmin
          ? _service.loadStaff()
          : Future<List<ComplaintStaffOption>>.value(
              const <ComplaintStaffOption>[],
            );

      final ComplaintSummary summary = await summaryFuture;
      final List<ComplaintRecord> list = await listFuture;
      final List<ComplaintStaffOption> staff = await staffFuture;

      if (!mounted || version != _loadVersion) return;
      setState(() {
        _summary = summary;
        _complaints = list;
        _staff = staff;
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

  Future<void> _submitComplaint() async {
    final ComplaintRecord? created = await showDialog<ComplaintRecord>(
      context: context,
      builder: (_) => SubmitComplaintDialog(
        service: _service,
        user: widget.user,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Complaint ${created.reference} submitted.'),
        ),
      );
      setState(() {
        _scope = 'open';
        _statusFilter = 'all';
      });
      await _load();
    }
  }

  Future<void> _openComplaint(ComplaintRecord record) async {
    ComplaintRecord detail = record;
    try {
      detail = await _service.loadComplaint(record.id);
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
      builder: (_) => ComplaintDetailDialog(
        service: _service,
        initialComplaint: detail,
        user: widget.user,
        staffOptions: _staff,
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
                  'Complaints & feedback',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  _isAdmin
                      ? 'Assign staff, track resolutions, respond and review resident feedback.'
                      : _isSecurity
                          ? 'Respond to assigned complaints and update resolution status.'
                          : 'Submit issues with photos, track progress and rate resolutions.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: _submitComplaint,
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('New complaint'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            _ComplaintKpiCard(
              label: 'Open',
              value: '${_summary.openTotal}',
              icon: Icons.inbox_outlined,
              color: colors.primary,
            ),
            _ComplaintKpiCard(
              label: 'Urgent open',
              value: '${_summary.urgentOpen}',
              icon: Icons.priority_high_rounded,
              color: colors.error,
            ),
            _ComplaintKpiCard(
              label: 'In progress',
              value: '${_summary.inProgress + _summary.assigned}',
              icon: Icons.pending_actions_rounded,
              color: const Color(0xFFB87916),
            ),
            _ComplaintKpiCard(
              label: 'Resolved',
              value: '${_summary.resolved + _summary.closed}',
              icon: Icons.task_alt_rounded,
              color: const Color(0xFF16845B),
            ),
            _ComplaintKpiCard(
              label: 'Avg. rating',
              value: _summary.feedbackCount == 0
                  ? '—'
                  : '${_summary.averageRating.toStringAsFixed(1)}★',
              icon: Icons.star_rounded,
              color: const Color(0xFFB87916),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<String>(
            segments: <ButtonSegment<String>>[
              const ButtonSegment<String>(
                value: 'open',
                icon: Icon(Icons.pending_outlined),
                label: Text('Active'),
              ),
              const ButtonSegment<String>(
                value: 'history',
                icon: Icon(Icons.history_rounded),
                label: Text('History'),
              ),
              if (_isAdmin || _isSecurity)
                const ButtonSegment<String>(
                  value: 'assigned',
                  icon: Icon(Icons.assignment_ind_outlined),
                  label: Text('Assigned'),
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
                  labelText: 'Search ref, title, unit or assignee',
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
              width: 190,
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(_categoryFilter),
                initialValue: _categoryFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: 'all',
                    child: Text('All categories'),
                  ),
                  ...ComplaintCategory.values.map(
                    (ComplaintCategory c) => DropdownMenuItem<String>(
                      value: c.value,
                      child: Text(c.label),
                    ),
                  ),
                ],
                onChanged: (String? value) {
                  if (value != null) {
                    setState(() => _categoryFilter = value);
                    unawaited(_load());
                  }
                },
              ),
            ),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(_priorityFilter),
                initialValue: _priorityFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: 'all',
                    child: Text('All priorities'),
                  ),
                  ...ComplaintPriority.values.map(
                    (ComplaintPriority p) => DropdownMenuItem<String>(
                      value: p.value,
                      child: Text(p.label),
                    ),
                  ),
                ],
                onChanged: (String? value) {
                  if (value != null) {
                    setState(() => _priorityFilter = value);
                    unawaited(_load());
                  }
                },
              ),
            ),
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(_statusFilter),
                initialValue: _statusFilter,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Status'),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: 'all',
                    child: Text('All statuses'),
                  ),
                  ...ComplaintStatus.values.map(
                    (ComplaintStatus s) => DropdownMenuItem<String>(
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
            IconButton(
              onPressed: _load,
              tooltip: 'Refresh complaints',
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
        else if (_complaints.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(30),
              child: Center(
                child: Text(
                  _scope == 'history'
                      ? 'No resolved or closed complaints match these filters.'
                      : 'No complaints match these filters.',
                ),
              ),
            ),
          )
        else
          ..._complaints.map(
            (ComplaintRecord item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => _openComplaint(item),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: complaintPriorityColor(context, item.priority)
                      .withValues(alpha: 0.12),
                  child: Icon(
                    item.hasAttachment
                        ? Icons.photo_outlined
                        : Icons.feedback_outlined,
                    color: complaintPriorityColor(context, item.priority),
                  ),
                ),
                title: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ComplaintBadge(
                      label: item.status.label,
                      color: complaintStatusColor(context, item.status),
                    ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    <String>[
                      '${item.reference} · ${item.category.label} · ${item.priority.label} priority',
                      'By ${item.submittedByName}'
                          '${item.submittedByUnit.isNotEmpty ? ' (${item.submittedByUnit})' : ''}'
                          '${item.assignedToName != null ? ' · Assigned: ${item.assignedToName}' : ''}',
                      '${formatComplaintDateTime(item.createdAt)}'
                          ' · ${item.responseCount} replies'
                          '${item.feedback != null ? ' · Rated ${item.feedback!.rating}/5★' : ''}',
                    ].join('\n'),
                  ),
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ),
      ],
    );
  }
}

class _ComplaintKpiCard extends StatelessWidget {
  const _ComplaintKpiCard({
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
