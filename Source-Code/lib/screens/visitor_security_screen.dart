import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/visitor_security_record.dart';
import '../services/auth_service.dart';
import '../services/visitor_security_service.dart';
import '../services/visora_api_client.dart';

class VisitorSecurityScreen extends StatefulWidget {
  const VisitorSecurityScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<VisitorSecurityScreen> createState() => _VisitorSecurityScreenState();
}

class _VisitorSecurityScreenState extends State<VisitorSecurityScreen> {
  late final VisitorSecurityService _service =
      VisitorSecurityService(widget.authService.apiClient);
  final TextEditingController _search = TextEditingController();
  final TextEditingController _auditSearch = TextEditingController();

  List<VisitorSecurityRecord> _records = <VisitorSecurityRecord>[];
  List<VisitorSecurityAudit> _audit = <VisitorSecurityAudit>[];
  VisitorSecuritySummary _summary = VisitorSecuritySummary.empty;
  bool _showAudit = false;
  String _status = 'all';
  String _auditAction = 'all';
  String? _error;
  bool _loading = true;
  int _loadVersion = 0;
  Timer? _searchTimer;

  bool get _hasAccess =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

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
    _auditSearch.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_showAudit) {
        unawaited(_loadAudit());
      } else {
        unawaited(_load());
      }
    });
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final VisitorSecurityListResult result = await _service.loadWithSummary(
        search: _search.text,
        status: _status,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _records = result.records;
        _summary = result.summary;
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

  Future<void> _loadAudit() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<VisitorSecurityAudit> entries = await _service.loadAudit(
        search: _auditSearch.text,
        action: _auditAction,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() => _audit = entries);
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

  void _selectView(bool audit) {
    if (_showAudit == audit) return;
    _searchTimer?.cancel();
    setState(() => _showAudit = audit);
    if (audit) {
      unawaited(_loadAudit());
    } else {
      unawaited(_load());
    }
  }

  Future<void> _edit([VisitorSecurityRecord? record]) async {
    VisitorSecurityRecord? fullRecord = record;
    if (record != null && record.hasPhoto && record.photo == null) {
      try {
        fullRecord = await _service.loadRecord(record.id);
      } on VisoraApiException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      } on AuthServiceException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      }
    }
    if (!mounted) return;
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (_) => _VisitorSecurityEditor(
        service: _service,
        record: fullRecord,
      ),
    );
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record == null
                ? 'Visitor security record added.'
                : 'Visitor security record updated.',
          ),
        ),
      );
      await _load();
    }
  }

  Future<void> _remove(VisitorSecurityRecord record) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Remove security record?'),
        content: Text(
          'Remove the ${record.statusLabel.toLowerCase()} record for '
          '${record.visitorName}? This action will be permanently recorded '
          'in the audit log.',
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
      await _service.remove(record.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Removed record for ${record.visitorName}.'),
          ),
        );
      }
      await _load();
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _review(VisitorSecurityRecord record) async {
    try {
      final VisitorSecurityRecord detailed =
          await _service.loadRecord(record.id);
      if (!mounted) return;
      final bool? changed = await showDialog<bool>(
        context: context,
        builder: (_) => _VisitorSecurityReviewDialog(
          service: _service,
          record: detailed,
          onEdit: () => _edit(detailed),
        ),
      );
      if (changed == true && mounted) {
        await _load();
      }
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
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
                      'Only Admin and Security staff can view or manage '
                      'flagged and blacklisted visitor records.',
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
                  'Visitor security',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  'Flag, blacklist, review visitors and inspect audit logs.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
            if (!_showAudit)
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Add record'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (!_showAudit) ...<Widget>[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              _CountCard(
                label: 'Flagged',
                count: _summary.flagged,
                icon: Icons.flag_outlined,
                color: const Color(0xFFB87916),
              ),
              _CountCard(
                label: 'Blacklisted',
                count: _summary.blacklisted,
                icon: Icons.block_rounded,
                color: colors.error,
              ),
              _CountCard(
                label: 'Cleared',
                count: _summary.cleared,
                icon: Icons.verified_user_outlined,
                color: const Color(0xFF16845B),
              ),
              _CountCard(
                label: 'Total records',
                count: _summary.total,
                icon: Icons.fact_check_outlined,
                color: colors.primary,
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.people_outline_rounded),
                label: Text('Visitor records'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: Icon(Icons.history_rounded),
                label: Text('Audit log'),
              ),
            ],
            selected: <bool>{_showAudit},
            onSelectionChanged: (Set<bool> value) => _selectView(value.first),
          ),
        ),
        const SizedBox(height: 12),
        if (!_showAudit)
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _search,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _load(),
                  decoration: InputDecoration(
                    labelText: 'Search name, phone, reason or staff',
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
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: _status,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Security status'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'all',
                      child: Text('All statuses'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'flagged',
                      child: Text('Flagged'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'blacklisted',
                      child: Text('Blacklisted'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'cleared',
                      child: Text('Cleared'),
                    ),
                  ],
                  onChanged: (String? value) {
                    if (value != null) {
                      setState(() => _status = value);
                      unawaited(_load());
                    }
                  },
                ),
              ),
              IconButton(
                onPressed: _load,
                tooltip: 'Refresh records',
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _auditSearch,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _loadAudit(),
                  decoration: InputDecoration(
                    labelText: 'Search audit log',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _auditSearch.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _auditSearch.clear();
                              unawaited(_loadAudit());
                            },
                            icon: const Icon(Icons.clear_rounded),
                          ),
                  ),
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: _auditAction,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Action filter'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'all',
                      child: Text('All actions'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'created',
                      child: Text('Created'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'reviewed',
                      child: Text('Reviewed'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'updated',
                      child: Text('Updated'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'removed',
                      child: Text('Removed'),
                    ),
                  ],
                  onChanged: (String? value) {
                    if (value != null) {
                      setState(() => _auditAction = value);
                      unawaited(_loadAudit());
                    }
                  },
                ),
              ),
              IconButton(
                onPressed: _loadAudit,
                tooltip: 'Refresh audit log',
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
                  onPressed: _showAudit ? _loadAudit : _load,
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
        else if (_showAudit && _audit.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: Text('No visitor security audit entries match these filters.'),
              ),
            ),
          )
        else if (_showAudit)
          ..._audit.map((VisitorSecurityAudit entry) => _AuditCard(entry: entry))
        else if (_records.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: Text('No visitor security records match these filters.'),
              ),
            ),
          )
        else
          ..._records.map(
            (VisitorSecurityRecord record) => _SecurityCard(
              record: record,
              onReview: () => _review(record),
              onEdit: () => _edit(record),
              onRemove: () => _remove(record),
            ),
          ),
      ],
    );
  }
}

class _VisitorSecurityReviewDialog extends StatefulWidget {
  const _VisitorSecurityReviewDialog({
    required this.service,
    required this.record,
    required this.onEdit,
  });

  final VisitorSecurityService service;
  final VisitorSecurityRecord record;
  final VoidCallback onEdit;

  @override
  State<_VisitorSecurityReviewDialog> createState() =>
      _VisitorSecurityReviewDialogState();
}

class _VisitorSecurityReviewDialogState
    extends State<_VisitorSecurityReviewDialog> {
  final TextEditingController _noteController = TextEditingController();
  late VisitorSecurityRecord _record = widget.record;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _markReviewed() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.review(
        _record.id,
        reviewNote: _noteController.text,
      );
      final VisitorSecurityRecord refreshed =
          await widget.service.loadRecord(_record.id);
      if (!mounted) return;
      _noteController.clear();
      setState(() {
        _record = refreshed;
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

  Future<void> _changeStatus(String nextStatus) async {
    if (nextStatus == _record.status) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.updateStatus(
        _record.id,
        nextStatus,
        reviewNote: _noteController.text,
      );
      final VisitorSecurityRecord refreshed =
          await widget.service.loadRecord(_record.id);
      if (!mounted) return;
      _noteController.clear();
      setState(() {
        _record = refreshed;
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
    final TextTheme textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Expanded(child: Text(_record.visitorName)),
          const SizedBox(width: 8),
          _StatusBadge(_record.status),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_record.photo != null) ...<Widget>[
                _Photo(data: _record.photo!, size: 160),
                const SizedBox(height: 12),
              ],
              Text('Phone: ${_record.phone}'),
              Text(
                'Added: ${_dateTime(_record.createdAt)}'
                '${_record.createdByName.isNotEmpty ? ' by ${_record.createdByName}' : ''}',
              ),
              if (_record.lastReviewedAt != null)
                Text(
                  'Last reviewed: ${_dateTime(_record.lastReviewedAt!)}'
                  '${_record.lastReviewedByName != null ? ' by ${_record.lastReviewedByName}' : ''}',
                ),
              const SizedBox(height: 10),
              Text('Reason', style: textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(_record.reason),
              const SizedBox(height: 14),
              Text('Quick status update', style: textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Flagged'),
                    selected: _record.status == 'flagged',
                    onSelected: _busy ? null : (_) => _changeStatus('flagged'),
                  ),
                  ChoiceChip(
                    label: const Text('Blacklisted'),
                    selected: _record.status == 'blacklisted',
                    onSelected:
                        _busy ? null : (_) => _changeStatus('blacklisted'),
                  ),
                  ChoiceChip(
                    label: const Text('Cleared'),
                    selected: _record.status == 'cleared',
                    onSelected: _busy ? null : (_) => _changeStatus('cleared'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                enabled: !_busy,
                maxLength: 400,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Review note (optional)',
                  hintText: 'Add context for this review or status change',
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              Text('Audit trail', style: textTheme.titleSmall),
              const SizedBox(height: 4),
              if (_record.audit.isEmpty)
                Text(
                  'No audit entries yet.',
                  style: textTheme.bodySmall,
                )
              else
                ..._record.audit.reversed.map(
                  (VisitorSecurityAudit entry) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _auditIcon(entry.action),
                      color: _auditColor(context, entry.action),
                    ),
                    title: Text(entry.summary),
                    subtitle: Text(
                      '${entry.actorName} · ${entry.actorRole} · '
                      '${_dateTime(entry.createdAt)}',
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
        OutlinedButton.icon(
          onPressed: _busy ? null : _markReviewed,
          icon: const Icon(Icons.task_alt_rounded),
          label: const Text('Mark reviewed'),
        ),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () {
                  Navigator.pop(context, _changed);
                  widget.onEdit();
                },
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit details'),
        ),
      ],
    );
  }
}

class _VisitorSecurityEditor extends StatefulWidget {
  const _VisitorSecurityEditor({required this.service, this.record});

  final VisitorSecurityService service;
  final VisitorSecurityRecord? record;

  @override
  State<_VisitorSecurityEditor> createState() => _VisitorSecurityEditorState();
}

class _VisitorSecurityEditorState extends State<_VisitorSecurityEditor> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.record?.visitorName ?? '');
  late final TextEditingController _phone =
      TextEditingController(text: widget.record?.phone ?? '');
  late final TextEditingController _reason =
      TextEditingController(text: widget.record?.reason ?? '');
  late final TextEditingController _note = TextEditingController();
  late String _status = widget.record?.status ?? 'flagged';
  String? _photo;
  bool _photoChanged = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _photo = widget.record?.photo;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final XFile? file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1400,
    );
    if (file == null) return;
    final Uint8List bytes = await file.readAsBytes();
    final String ext = file.name.toLowerCase().split('.').last;
    final String mime = ext == 'png'
        ? 'png'
        : ext == 'webp'
            ? 'webp'
            : 'jpeg';
    if (bytes.length > 2200000) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a photo smaller than 2.2 MB.')),
        );
      }
      return;
    }
    setState(() {
      _photo = 'data:image/$mime;base64,${base64Encode(bytes)}';
      _photoChanged = true;
    });
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.service.save(
        id: widget.record?.id,
        visitorName: _name.text,
        phone: _phone.text,
        reason: _reason.text,
        status: _status,
        photo: _photo,
        includePhoto: widget.record == null ? _photo != null : _photoChanged,
        reviewNote: widget.record == null ? null : _note.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on VisoraApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } on AuthServiceException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isEditing = widget.record != null;
    return AlertDialog(
      title: Text(
        isEditing
            ? 'Update visitor security record'
            : 'Add visitor security record',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (_photo != null)
                      _Photo(data: _photo!, size: 68)
                    else
                      const CircleAvatar(
                        radius: 34,
                        child: Icon(Icons.person_outline_rounded),
                      ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _pickPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(_photo == null ? 'Add photo' : 'Change photo'),
                    ),
                    if (_photo != null)
                      IconButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                  _photo = null;
                                  _photoChanged = true;
                                }),
                        tooltip: 'Remove photo',
                        icon: const Icon(Icons.close_rounded),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Visitor name'),
                  validator: (String? v) => v == null || v.trim().length < 2
                      ? 'Enter the visitor name.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone number'),
                  validator: (String? v) => v == null || v.trim().length < 5
                      ? 'Enter a valid phone number.'
                      : null,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Security status'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'flagged',
                      child: Text('Flagged for review'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'blacklisted',
                      child: Text('Blacklisted'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'cleared',
                      child: Text('Cleared'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (String? v) {
                          if (v != null) setState(() => _status = v);
                        },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reason,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Reason for flagging',
                    alignLabelWithHint: true,
                  ),
                  validator: (String? v) => v == null || v.trim().length < 5
                      ? 'Enter a reason (at least 5 characters).'
                      : null,
                ),
                if (isEditing) ...<Widget>[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _note,
                    maxLength: 400,
                    minLines: 1,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Update note (optional)',
                      hintText: 'Logged in the audit trail',
                    ),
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
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : 'Save record'),
        ),
      ],
    );
  }
}

class _SecurityCard extends StatelessWidget {
  const _SecurityCard({
    required this.record,
    required this.onReview,
    required this.onEdit,
    required this.onRemove,
  });

  final VisitorSecurityRecord record;
  final VoidCallback onReview;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onReview,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: record.photo != null
            ? _Photo(data: record.photo!, size: 48)
            : CircleAvatar(
                child: Icon(
                  record.hasPhoto
                      ? Icons.badge_outlined
                      : Icons.person_outline_rounded,
                ),
              ),
        title: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                record.visitorName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 8),
            _StatusBadge(record.status),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            '${record.phone}\n'
            '${record.reason}\n'
            'Added ${_date(record.createdAt)}'
            '${record.lastReviewedAt != null ? ' · Reviewed ${_date(record.lastReviewedAt!)}' : ''}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        isThreeLine: true,
        trailing: Wrap(
          spacing: 0,
          children: <Widget>[
            IconButton(
              tooltip: 'Review record',
              onPressed: onReview,
              icon: const Icon(Icons.visibility_outlined),
            ),
            IconButton(
              tooltip: 'Edit record',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Remove record',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  const _AuditCard({required this.entry});

  final VisitorSecurityAudit entry;

  @override
  Widget build(BuildContext context) {
    final Color color = _auditColor(context, entry.action);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(_auditIcon(entry.action), color: color),
        ),
        title: Text(
          entry.visitorName.isNotEmpty
              ? '${entry.visitorName} (${entry.phone})'
              : entry.summary,
        ),
        subtitle: Text(
          '${entry.summary}\n'
          '${entry.actorName} · ${entry.actorRole} · ${_dateTime(entry.createdAt)}',
        ),
        isThreeLine: true,
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(
            entry.action.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 175,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              Icon(icon, color: color),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '$count',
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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      'blacklisted' => Theme.of(context).colorScheme.error,
      'flagged' => const Color(0xFFB87916),
      _ => const Color(0xFF16845B),
    };
    final String label = status.isEmpty
        ? 'Unknown'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

class _Photo extends StatelessWidget {
  const _Photo({required this.data, required this.size});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    try {
      final int index = data.indexOf(',');
      if (index < 0) throw const FormatException();
      final Uint8List bytes = base64Decode(data.substring(index + 1));
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox(
            width: size,
            height: size,
            child: const Icon(Icons.person_outline_rounded),
          ),
        ),
      );
    } on FormatException {
      return SizedBox(
        width: size,
        height: size,
        child: const Icon(Icons.person_outline_rounded),
      );
    }
  }
}

IconData _auditIcon(String action) => switch (action) {
      'created' => Icons.person_add_alt_1_rounded,
      'reviewed' => Icons.task_alt_rounded,
      'removed' => Icons.delete_outline_rounded,
      _ => Icons.edit_note_rounded,
    };

Color _auditColor(BuildContext context, String action) => switch (action) {
      'created' => Theme.of(context).colorScheme.primary,
      'reviewed' => const Color(0xFF16845B),
      'removed' => Theme.of(context).colorScheme.error,
      _ => Theme.of(context).colorScheme.secondary,
    };

String _date(DateTime value) {
  final DateTime d = value.toLocal();
  return '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String _dateTime(DateTime value) {
  final DateTime d = value.toLocal();
  return '${_date(d)} '
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}
