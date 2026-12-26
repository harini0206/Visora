import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/incident.dart';
import '../services/auth_service.dart';
import '../services/incident_service.dart';
import '../services/visora_api_client.dart';

class IncidentManagementScreen extends StatefulWidget {
  const IncidentManagementScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<IncidentManagementScreen> createState() =>
      _IncidentManagementScreenState();
}

class _IncidentManagementScreenState extends State<IncidentManagementScreen>
    with SingleTickerProviderStateMixin {
  static const int _pageSize = 20;
  late final TabController _tabController;
  late final IncidentService _service = IncidentService(
    widget.authService.apiClient,
  );
  final ImagePicker _imagePicker = ImagePicker();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();

  List<IncidentRecord> _incidents = <IncidentRecord>[];
  IncidentCategory? _category;
  String _categoryFilter = 'all';
  String _statusFilter = 'all';
  DateTimeRange? _dateRange;
  Uint8List? _attachmentBytes;
  String? _attachmentData;
  String? _error;
  String? _formError;
  String? _busyIncidentId;
  bool _loading = true;
  bool _submitting = false;
  int _page = 1;
  int _totalIncidents = 0;
  int _totalPages = 0;
  int _loadVersion = 0;
  Timer? _searchTimer;

  bool get _canUpdate =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    unawaited(_loadIncidents());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _loadIncidents() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final DateTime? from = _dateRange == null
          ? null
          : DateTime(
              _dateRange!.start.year,
              _dateRange!.start.month,
              _dateRange!.start.day,
            );
      final DateTime? to = _dateRange == null
          ? null
          : DateTime(
              _dateRange!.end.year,
              _dateRange!.end.month,
              _dateRange!.end.day,
              23,
              59,
              59,
              999,
            );
      final IncidentPage incidentPage = await _service.loadIncidents(
        category: _categoryFilter,
        status: _statusFilter,
        search: _searchController.text,
        from: from,
        to: to,
        page: _page,
        limit: _pageSize,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _incidents = incidentPage.incidents;
        _totalIncidents = incidentPage.total;
        _totalPages = incidentPage.totalPages;
        _loading = false;
      });
    } on VisoraApiException catch (error) {
      _setLoadError(error.message, version);
    } on AuthServiceException catch (error) {
      _setLoadError(error.message, version);
    }
  }

  void _setLoadError(String message, int version) {
    if (!mounted || version != _loadVersion) return;
    setState(() {
      _error = message;
      _loading = false;
    });
  }

  Future<void> _changePage(int page) async {
    if (page < 1 || page > _totalPages || page == _page) return;
    setState(() => _page = page);
    await _loadIncidents();
  }

  Future<void> _pickImage() async {
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 75,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 2200000) {
        setState(() {
          _formError = 'Choose an image no larger than 2.2 MB.';
        });
        return;
      }
      final String? mimeType = _imageMimeType(file);
      if (mimeType == null) {
        setState(() {
          _formError = 'Choose a JPEG, PNG or WebP image.';
        });
        return;
      }
      setState(() {
        _attachmentBytes = bytes;
        _attachmentData = 'data:$mimeType;base64,${base64Encode(bytes)}';
        _formError = null;
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _formError = error.message ?? 'The image could not be selected.';
        });
      }
    }
  }

  String? _imageMimeType(XFile file) {
    final String? mimeType = file.mimeType?.toLowerCase();
    if (mimeType == 'image/jpeg' ||
        mimeType == 'image/png' ||
        mimeType == 'image/webp') {
      return mimeType;
    }
    final String path = file.name.toLowerCase();
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.webp')) return 'image/webp';
    return null;
  }

  Future<void> _submitIncident() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final IncidentCategory? category = _category;
    if (category == null) {
      setState(() => _formError = 'Choose an incident category.');
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      final IncidentRecord incident = await _service.reportIncident(
        title: _titleController.text,
        description: _descriptionController.text,
        category: category.value,
        location: _locationController.text,
        attachment: _attachmentData,
      );
      if (!mounted) return;
      _titleController.clear();
      _descriptionController.clear();
      _locationController.clear();
      setState(() {
        _category = null;
        _attachmentBytes = null;
        _attachmentData = null;
        _page = 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Incident reported: ${incident.reference}')),
      );
      await _loadIncidents();
      if (!mounted) return;
      _tabController.animateTo(0);
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _formError = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _chooseDateRange() async {
    final DateTime today = DateTime.now();
    final DateTimeRange? range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year, today.month, today.day),
      initialDateRange: _dateRange,
      helpText: 'Filter incident report dates',
    );
    if (range == null || !mounted) return;
    setState(() {
      _dateRange = range;
      _page = 1;
    });
    await _loadIncidents();
  }

  Future<void> _openIncident(IncidentRecord incident) async {
    setState(() => _busyIncidentId = incident.id);
    try {
      final IncidentRecord details = await _service.loadIncident(incident.id);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext context) => _IncidentDetailsSheet(
          incident: details,
          service: _service,
          canUpdate: _canUpdate,
        ),
      );
      await _loadIncidents();
    } on VisoraApiException catch (error) {
      if (mounted) _showError(error.message);
    } on AuthServiceException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _busyIncidentId = null);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Emergency & incident management',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  const _EmergencyDisclaimer(),
                  const SizedBox(height: 10),
                  TabBar(
                    controller: _tabController,
                    tabs: const <Widget>[
                      Tab(
                        icon: Icon(Icons.list_alt_rounded),
                        text: 'Incident log',
                      ),
                      Tab(
                        icon: Icon(Icons.add_alert_outlined),
                        text: 'Report incident',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: <Widget>[_buildIncidentLog(), _buildReportForm()],
          ),
        ),
      ],
    );
  }

  Widget _buildIncidentLog() {
    return RefreshIndicator(
      onRefresh: _loadIncidents,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    controller: _searchController,
                    onChanged: (_) {
                      setState(() => _page = 1);
                      _searchTimer?.cancel();
                      _searchTimer = Timer(
                        const Duration(milliseconds: 350),
                        () => unawaited(_loadIncidents()),
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Search reference or title',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                                unawaited(_loadIncidents());
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _IncidentFilterDropdown(
                        label: 'Category',
                        value: _categoryFilter,
                        values: <(String, String)>[
                          ('all', 'All categories'),
                          ...IncidentCategory.values.map(
                            (IncidentCategory item) => (item.value, item.label),
                          ),
                        ],
                        onChanged: (String value) {
                          setState(() {
                            _categoryFilter = value;
                            _page = 1;
                          });
                          unawaited(_loadIncidents());
                        },
                      ),
                      _IncidentFilterDropdown(
                        label: 'Status',
                        value: _statusFilter,
                        values: <(String, String)>[
                          ('all', 'All statuses'),
                          ...IncidentStatus.values.map(
                            (IncidentStatus item) => (item.value, item.label),
                          ),
                        ],
                        onChanged: (String value) {
                          setState(() {
                            _statusFilter = value;
                            _page = 1;
                          });
                          unawaited(_loadIncidents());
                        },
                      ),
                      OutlinedButton.icon(
                        onPressed: _chooseDateRange,
                        icon: const Icon(Icons.date_range_rounded),
                        label: Text(
                          _dateRange == null
                              ? 'Date range'
                              : '${_formatDay(_dateRange!.start)} – ${_formatDay(_dateRange!.end)}',
                        ),
                      ),
                      if (_dateRange != null)
                        IconButton(
                          tooltip: 'Clear date filter',
                          onPressed: () {
                            setState(() {
                              _dateRange = null;
                              _page = 1;
                            });
                            unawaited(_loadIncidents());
                          },
                          icon: const Icon(Icons.clear_rounded),
                        ),
                    ],
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    _IncidentError(message: _error!, onRetry: _loadIncidents),
                  ],
                  const SizedBox(height: 10),
                  if (_loading && _incidents.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 52),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_incidents.isEmpty)
                    const _IncidentEmpty()
                  else ...<Widget>[
                    Text(
                      '${_incidents.length} incident${_incidents.length == 1 ? '' : 's'}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    ..._incidents.map(
                      (IncidentRecord incident) => _IncidentCard(
                        incident: incident,
                        loading: _busyIncidentId == incident.id,
                        onTap: () => unawaited(_openIncident(incident)),
                      ),
                    ),
                  ],
                  if (_totalIncidents > 0) ...<Widget>[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          'Page $_page of $_totalPages · $_totalIncidents incidents',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Previous page',
                          onPressed: _loading || _page <= 1
                              ? null
                              : () => unawaited(_changePage(_page - 1)),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        IconButton(
                          tooltip: 'Next page',
                          onPressed: _loading || _page >= _totalPages
                              ? null
                              : () => unawaited(_changePage(_page + 1)),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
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

  Widget _buildReportForm() {
    final ThemeData theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Report an incident',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Report time is recorded by the Visora server when submitted.',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<IncidentCategory>(
                        key: ValueKey<IncidentCategory?>(_category),
                        initialValue: _category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: IncidentCategory.values
                            .map(
                              (IncidentCategory category) =>
                                  DropdownMenuItem<IncidentCategory>(
                                    value: category,
                                    child: Text(category.label),
                                  ),
                            )
                            .toList(growable: false),
                        onChanged: _submitting
                            ? null
                            : (IncidentCategory? value) =>
                                  setState(() => _category = value),
                        validator: (IncidentCategory? value) =>
                            value == null ? 'Choose a category.' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _titleController,
                        maxLength: 120,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Incident title',
                          prefixIcon: Icon(Icons.title_rounded),
                        ),
                        validator: (String? value) {
                          final String title = value?.trim() ?? '';
                          return title.length < 5
                              ? 'Enter at least 5 characters.'
                              : null;
                        },
                      ),
                      TextFormField(
                        controller: _descriptionController,
                        minLines: 3,
                        maxLines: 6,
                        maxLength: 3000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          alignLabelWithHint: true,
                          prefixIcon: Icon(Icons.notes_rounded),
                        ),
                        validator: (String? value) {
                          final String description = value?.trim() ?? '';
                          return description.length < 10
                              ? 'Enter at least 10 characters.'
                              : null;
                        },
                      ),
                      TextFormField(
                        controller: _locationController,
                        maxLength: 160,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Location',
                          hintText: 'Building, floor or community area',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                        validator: (String? value) {
                          final String location = value?.trim() ?? '';
                          return location.length < 2
                              ? 'Enter a location.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 8),
                      if (_attachmentBytes != null) ...<Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.memory(
                            _attachmentBytes!,
                            height: 180,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _submitting
                                ? null
                                : () => setState(() {
                                    _attachmentBytes = null;
                                    _attachmentData = null;
                                  }),
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('Remove image'),
                          ),
                        ),
                      ] else
                        OutlinedButton.icon(
                          onPressed: _submitting ? null : _pickImage,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: const Text('Attach image (optional)'),
                        ),
                      if (_formError != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _formError!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submitIncident,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          _submitting
                              ? 'Submitting…'
                              : 'Submit incident report',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmergencyDisclaimer extends StatelessWidget {
  const _EmergencyDisclaimer();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline_rounded, color: colors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Visora records incidents; it is not an emergency-response service. '
              'If someone is in immediate danger, contact local emergency services directly.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentFilterDropdown extends StatelessWidget {
  const _IncidentFilterDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<(String, String)> values;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 205,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            items: values
                .map(
                  ((String, String) item) => DropdownMenuItem<String>(
                    value: item.$1,
                    child: Text(item.$2, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(growable: false),
            onChanged: (String? next) {
              if (next != null) onChanged(next);
            },
          ),
        ),
      ),
    );
  }
}

class _IncidentCard extends StatelessWidget {
  const _IncidentCard({
    required this.incident,
    required this.loading,
    required this.onTap,
  });

  final IncidentRecord incident;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      incident.reference,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _IncidentStatusPill(status: incident.status),
                  if (loading) ...<Widget>[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(incident.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                '${incident.category.label} · ${incident.location}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 5),
              Text(
                'Reported by ${incident.reportedBy.name} · ${_formatIncidentDate(incident.reportedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncidentDetailsSheet extends StatefulWidget {
  const _IncidentDetailsSheet({
    required this.incident,
    required this.service,
    required this.canUpdate,
  });

  final IncidentRecord incident;
  final IncidentService service;
  final bool canUpdate;

  @override
  State<_IncidentDetailsSheet> createState() => _IncidentDetailsSheetState();
}

class _IncidentDetailsSheetState extends State<_IncidentDetailsSheet> {
  late IncidentRecord _incident = widget.incident;
  final TextEditingController _noteController = TextEditingController();
  IncidentStatus? _nextStatus;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _update() async {
    final IncidentStatus? status = _nextStatus;
    if (status == null) {
      setState(() => _error = 'Choose a new status.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final IncidentRecord updated = await widget.service.updateIncident(
        id: _incident.id,
        status: status.value,
        note: _noteController.text,
      );
      if (!mounted) return;
      setState(() {
        _incident = updated;
        _nextStatus = null;
        _noteController.clear();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${updated.reference} updated.')));
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<IncidentStatus> nextStatuses = _incident.status.nextStatuses;
    final Uint8List? imageBytes = _decodeAttachment(_incident.attachment);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      maxChildSize: 0.96,
      builder: (BuildContext context, ScrollController scrollController) =>
          ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _incident.reference,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  _IncidentStatusPill(status: _incident.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(_incident.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 12),
              _IncidentDetailLine(
                icon: Icons.category_outlined,
                label: 'Category',
                value: _incident.category.label,
              ),
              _IncidentDetailLine(
                icon: Icons.location_on_outlined,
                label: 'Location',
                value: _incident.location,
              ),
              _IncidentDetailLine(
                icon: Icons.person_outline_rounded,
                label: 'Reported by',
                value:
                    '${_incident.reportedBy.name} · ${_incident.reportedBy.role}',
              ),
              _IncidentDetailLine(
                icon: Icons.schedule_rounded,
                label: 'Reported',
                value: _formatIncidentDate(_incident.reportedAt),
              ),
              const SizedBox(height: 10),
              Text('Description', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(_incident.description),
              if (imageBytes != null) ...<Widget>[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    imageBytes,
                    height: 240,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Text('Incident history', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              ..._incident.history.map(
                (IncidentHistoryEntry entry) => _IncidentHistoryLine(
                  entry: entry,
                  isLast: entry == _incident.history.last,
                ),
              ),
              if (widget.canUpdate && nextStatuses.isNotEmpty) ...<Widget>[
                const Divider(height: 28),
                Text('Update incident', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                DropdownButtonFormField<IncidentStatus>(
                  key: ValueKey<IncidentStatus?>(_nextStatus),
                  initialValue: _nextStatus,
                  decoration: const InputDecoration(labelText: 'New status'),
                  items: nextStatuses
                      .map(
                        (IncidentStatus status) =>
                            DropdownMenuItem<IncidentStatus>(
                              value: status,
                              child: Text(status.label),
                            ),
                      )
                      .toList(growable: false),
                  onChanged: _saving
                      ? null
                      : (IncidentStatus? value) =>
                            setState(() => _nextStatus = value),
                  validator: (IncidentStatus? value) =>
                      value == null ? 'Choose a new status.' : null,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Update note (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: _saving ? null : _update,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Save status update'),
                ),
              ],
            ],
          ),
    );
  }
}

class _IncidentHistoryLine extends StatelessWidget {
  const _IncidentHistoryLine({required this.entry, required this.isLast});

  final IncidentHistoryEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final Color color = _incidentStatusColor(context, entry.status);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Column(
            children: <Widget>[
              Icon(Icons.circle, size: 11, color: color),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: color.withValues(alpha: 0.25),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${entry.status.label} · ${entry.changedByName}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    '${entry.changedByRole} · ${_formatIncidentDate(entry.createdAt)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  if (entry.note.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(entry.note),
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

class _IncidentDetailLine extends StatelessWidget {
  const _IncidentDetailLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 9),
          SizedBox(
            width: 92,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _IncidentStatusPill extends StatelessWidget {
  const _IncidentStatusPill({required this.status});

  final IncidentStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color = _incidentStatusColor(context, status);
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

class _IncidentError extends StatelessWidget {
  const _IncidentError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).colorScheme.error;
    return Card(
      color: color.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline_rounded, color: color),
            const SizedBox(width: 9),
            Expanded(child: Text(message)),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _IncidentEmpty extends StatelessWidget {
  const _IncidentEmpty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 54),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.assignment_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No incident reports match these filters.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

Color _incidentStatusColor(BuildContext context, IncidentStatus status) =>
    switch (status) {
      IncidentStatus.reported => const Color(0xFFB87916),
      IncidentStatus.underReview => const Color(0xFF2563EB),
      IncidentStatus.inProgress => const Color(0xFF7C3AED),
      IncidentStatus.resolved => const Color(0xFF16845B),
      IncidentStatus.closed => Theme.of(context).colorScheme.onSurfaceVariant,
    };

Uint8List? _decodeAttachment(String? data) {
  if (data == null) return null;
  final int comma = data.indexOf(',');
  if (comma < 0 || !data.startsWith('data:image/')) return null;
  try {
    return base64Decode(data.substring(comma + 1));
  } on FormatException {
    return null;
  }
}

String _formatIncidentDate(DateTime value) {
  final DateTime local = value.toLocal();
  final String day = local.day.toString().padLeft(2, '0');
  final String month = local.month.toString().padLeft(2, '0');
  final int hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final String minute = local.minute.toString().padLeft(2, '0');
  final String period = local.hour < 12 ? 'AM' : 'PM';
  return '$day/$month/${local.year} · $hour:$minute $period';
}

String _formatDay(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
