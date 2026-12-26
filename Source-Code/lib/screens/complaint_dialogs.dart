import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/complaint.dart';
import '../services/auth_service.dart';
import '../services/complaint_service.dart';
import '../services/visora_api_client.dart';

String formatComplaintDateTime(DateTime value) {
  final DateTime d = value.toLocal();
  final String day = d.day.toString().padLeft(2, '0');
  final String month = d.month.toString().padLeft(2, '0');
  final String hour = d.hour.toString().padLeft(2, '0');
  final String min = d.minute.toString().padLeft(2, '0');
  return '$day/$month/${d.year} $hour:$min';
}

Color complaintStatusColor(BuildContext context, ComplaintStatus status) =>
    switch (status) {
      ComplaintStatus.submitted => Theme.of(context).colorScheme.secondary,
      ComplaintStatus.assigned => Theme.of(context).colorScheme.primary,
      ComplaintStatus.inProgress => const Color(0xFFB87916),
      ComplaintStatus.resolved => const Color(0xFF16845B),
      ComplaintStatus.closed => Theme.of(context).colorScheme.outline,
      ComplaintStatus.reopened => Theme.of(context).colorScheme.error,
    };

Color complaintPriorityColor(BuildContext context, ComplaintPriority priority) =>
    switch (priority) {
      ComplaintPriority.low => const Color(0xFF16845B),
      ComplaintPriority.medium => Theme.of(context).colorScheme.primary,
      ComplaintPriority.high => const Color(0xFFB87916),
      ComplaintPriority.urgent => Theme.of(context).colorScheme.error,
    };

class ComplaintBadge extends StatelessWidget {
  const ComplaintBadge({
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

class SubmitComplaintDialog extends StatefulWidget {
  const SubmitComplaintDialog({
    super.key,
    required this.service,
    required this.user,
  });

  final ComplaintService service;
  final AuthUser user;

  @override
  State<SubmitComplaintDialog> createState() => _SubmitComplaintDialogState();
}

class _SubmitComplaintDialogState extends State<SubmitComplaintDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late final TextEditingController _location = TextEditingController(
    text: widget.user.unit.isNotEmpty ? 'Unit ${widget.user.unit}' : '',
  );
  ComplaintCategory _category = ComplaintCategory.maintenance;
  ComplaintPriority _priority = ComplaintPriority.medium;
  String? _attachmentData;
  Uint8List? _attachmentBytes;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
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
    if (bytes.length > 2200000) {
      if (mounted) {
        setState(() => _error = 'Choose a photo smaller than 2.2 MB.');
      }
      return;
    }
    final String ext = file.name.toLowerCase().split('.').last;
    final String mime = ext == 'png'
        ? 'png'
        : ext == 'webp'
            ? 'webp'
            : 'jpeg';
    setState(() {
      _attachmentBytes = bytes;
      _attachmentData = 'data:image/$mime;base64,${base64Encode(bytes)}';
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final ComplaintRecord created = await widget.service.submitComplaint(
        title: _title.text,
        description: _description.text,
        category: _category,
        priority: _priority,
        location: _location.text,
        attachment: _attachmentData,
      );
      if (mounted) Navigator.pop(context, created);
    } on VisoraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on AuthServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Submit complaint'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<ComplaintCategory>(
                        key: ValueKey<ComplaintCategory>(_category),
                        initialValue: _category,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: ComplaintCategory.values
                            .map(
                              (ComplaintCategory c) =>
                                  DropdownMenuItem<ComplaintCategory>(
                                value: c,
                                child: Text(c.label),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _submitting
                            ? null
                            : (ComplaintCategory? value) {
                                if (value != null) {
                                  setState(() => _category = value);
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<ComplaintPriority>(
                        key: ValueKey<ComplaintPriority>(_priority),
                        initialValue: _priority,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Priority'),
                        items: ComplaintPriority.values
                            .map(
                              (ComplaintPriority p) =>
                                  DropdownMenuItem<ComplaintPriority>(
                                value: p,
                                child: Text(p.label),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _submitting
                            ? null
                            : (ComplaintPriority? value) {
                                if (value != null) {
                                  setState(() => _priority = value);
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _title,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Complaint title',
                    hintText: 'e.g. Water leakage near Block B lift',
                  ),
                  validator: (String? v) => v == null || v.trim().length < 5
                      ? 'Enter a title (at least 5 characters).'
                      : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _location,
                  decoration: const InputDecoration(
                    labelText: 'Location / unit (optional)',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 3000,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                  ),
                  validator: (String? v) => v == null || v.trim().length < 10
                      ? 'Describe the issue (at least 10 characters).'
                      : null,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: _submitting ? null : _pickPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(
                        _attachmentBytes == null
                            ? 'Attach photo'
                            : 'Change photo',
                      ),
                    ),
                    if (_attachmentBytes != null) ...<Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          _attachmentBytes!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove photo',
                        onPressed: _submitting
                            ? null
                            : () => setState(() {
                                  _attachmentBytes = null;
                                  _attachmentData = null;
                                }),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ],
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
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: const Icon(Icons.send_rounded),
          label: Text(_submitting ? 'Submitting…' : 'Submit'),
        ),
      ],
    );
  }
}

class ComplaintDetailDialog extends StatefulWidget {
  const ComplaintDetailDialog({
    super.key,
    required this.service,
    required this.initialComplaint,
    required this.user,
    required this.staffOptions,
  });

  final ComplaintService service;
  final ComplaintRecord initialComplaint;
  final AuthUser user;
  final List<ComplaintStaffOption> staffOptions;

  @override
  State<ComplaintDetailDialog> createState() => _ComplaintDetailDialogState();
}

class _ComplaintDetailDialogState extends State<ComplaintDetailDialog> {
  final TextEditingController _responseController = TextEditingController();
  final TextEditingController _feedbackController = TextEditingController();
  late ComplaintRecord _complaint = widget.initialComplaint;
  late String? _selectedAssigneeId = widget.initialComplaint.assignedToId;
  late ComplaintStatus _selectedStatus = widget.initialComplaint.status;
  late ComplaintPriority _selectedPriority = widget.initialComplaint.priority;
  bool _isInternalNote = false;
  int _rating = 5;
  bool _busy = false;
  bool _changed = false;
  String? _error;

  bool get _isAdmin => widget.user.role == UserRole.admin;
  bool get _isSecurity => widget.user.role == UserRole.security;
  bool get _isOwner => _complaint.submittedById == widget.user.id;
  bool get _isAssignedStaff =>
      _isSecurity && _complaint.assignedToId == widget.user.id;
  bool get _canManageStatus => _isAdmin || _isAssignedStaff;
  bool get _canGiveFeedback =>
      _isOwner &&
      (_complaint.status == ComplaintStatus.resolved ||
          _complaint.status == ComplaintStatus.closed);

  @override
  void dispose() {
    _responseController.dispose();
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ComplaintRecord> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ComplaintRecord updated = await action();
      if (!mounted) return;
      setState(() {
        _complaint = updated;
        _selectedAssigneeId = updated.assignedToId;
        _selectedStatus = updated.status;
        _selectedPriority = updated.priority;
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

  Future<void> _sendResponse() async {
    final String msg = _responseController.text.trim();
    if (msg.length < 2) {
      setState(() => _error = 'Enter a response (at least 2 characters).');
      return;
    }
    await _run(
      () => widget.service.addResponse(
        _complaint.id,
        message: msg,
        isInternal: (_isAdmin || _isSecurity) && _isInternalNote,
      ),
    );
    if (_error == null && mounted) {
      _responseController.clear();
      setState(() => _isInternalNote = false);
    }
  }

  Future<void> _submitFeedback() async {
    await _run(
      () => widget.service.submitFeedback(
        _complaint.id,
        rating: _rating,
        comment: _feedbackController.text,
      ),
    );
    if (_error == null && mounted) {
      _feedbackController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color statusColor = complaintStatusColor(context, _complaint.status);
    final Color priorityColor =
        complaintPriorityColor(context, _complaint.priority);

    return AlertDialog(
      title: Row(
        children: <Widget>[
          Expanded(child: Text(_complaint.title)),
          const SizedBox(width: 8),
          ComplaintBadge(label: _complaint.status.label, color: statusColor),
        ],
      ),
      content: SizedBox(
        width: 580,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ComplaintBadge(
                    label: '${_complaint.priority.label} priority',
                    color: priorityColor,
                  ),
                  Chip(label: Text(_complaint.category.label)),
                  Text(_complaint.reference, style: textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Submitted by ${_complaint.submittedByName}'
                '${_complaint.submittedByUnit.isNotEmpty ? ' (${_complaint.submittedByUnit})' : ''}'
                ' · ${formatComplaintDateTime(_complaint.createdAt)}',
                style: textTheme.bodySmall,
              ),
              if (_complaint.location.isNotEmpty)
                Text(
                  'Location: ${_complaint.location}',
                  style: textTheme.bodySmall,
                ),
              if (_complaint.assignedToName != null)
                Text(
                  'Assigned to: ${_complaint.assignedToName} (${_complaint.assignedToRole ?? 'staff'})',
                  style: textTheme.bodySmall,
                ),
              const SizedBox(height: 10),
              Text(_complaint.description),
              if (_complaint.attachment != null) ...<Widget>[
                const SizedBox(height: 12),
                _AttachmentPreview(data: _complaint.attachment!),
              ],
              if (_isAdmin && widget.staffOptions.isNotEmpty) ...<Widget>[
                const Divider(height: 24),
                Text('Assign staff', style: textTheme.titleSmall),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey<String?>(_selectedAssigneeId),
                        initialValue: widget.staffOptions.any(
                          (s) => s.id == _selectedAssigneeId,
                        )
                            ? _selectedAssigneeId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select staff member',
                        ),
                        items: widget.staffOptions
                            .map(
                              (ComplaintStaffOption s) =>
                                  DropdownMenuItem<String>(
                                value: s.id,
                                child: Text('${s.name} (${s.role})'),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _busy
                            ? null
                            : (String? value) =>
                                setState(() => _selectedAssigneeId = value),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _busy || _selectedAssigneeId == null
                          ? null
                          : () => _run(
                                () => widget.service.assignComplaint(
                                  _complaint.id,
                                  assigneeId: _selectedAssigneeId!,
                                ),
                              ),
                      child: const Text('Assign'),
                    ),
                  ],
                ),
              ],
              if (_canManageStatus) ...<Widget>[
                const Divider(height: 24),
                Text('Status & priority', style: textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<ComplaintStatus>(
                        key: ValueKey<ComplaintStatus>(_selectedStatus),
                        initialValue: _selectedStatus,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Status'),
                        items: ComplaintStatus.values
                            .map(
                              (ComplaintStatus s) =>
                                  DropdownMenuItem<ComplaintStatus>(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: _busy
                            ? null
                            : (ComplaintStatus? value) {
                                if (value != null) {
                                  setState(() => _selectedStatus = value);
                                }
                              },
                      ),
                    ),
                    if (_isAdmin)
                      SizedBox(
                        width: 165,
                        child: DropdownButtonFormField<ComplaintPriority>(
                          key: ValueKey<ComplaintPriority>(_selectedPriority),
                          initialValue: _selectedPriority,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Priority'),
                          items: ComplaintPriority.values
                              .map(
                                (ComplaintPriority p) =>
                                    DropdownMenuItem<ComplaintPriority>(
                                  value: p,
                                  child: Text(p.label),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: _busy
                              ? null
                              : (ComplaintPriority? value) {
                                  if (value != null) {
                                    setState(() => _selectedPriority = value);
                                  }
                                },
                        ),
                      ),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => widget.service.updateStatus(
                                  _complaint.id,
                                  status: _selectedStatus,
                                  priority:
                                      _isAdmin ? _selectedPriority : null,
                                ),
                              ),
                      child: const Text('Update'),
                    ),
                  ],
                ),
              ] else if (_isOwner &&
                  (_complaint.status == ComplaintStatus.resolved ||
                      _complaint.status == ComplaintStatus.closed)) ...<Widget>[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _run(
                            () => widget.service.updateStatus(
                              _complaint.id,
                              status: ComplaintStatus.reopened,
                              note: 'Reopened by resident.',
                            ),
                          ),
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Reopen complaint'),
                ),
              ],
              const Divider(height: 24),
              Text(
                'Responses (${_complaint.responses.length})',
                style: textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              if (_complaint.responses.isEmpty)
                Text('No responses yet.', style: textTheme.bodySmall)
              else
                ..._complaint.responses.map(
                  (ComplaintResponse resp) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: resp.isInternal
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : null,
                    child: ListTile(
                      dense: true,
                      title: Text(resp.message),
                      subtitle: Text(
                        '${resp.authorName} (${resp.authorRole})'
                        '${resp.isInternal ? ' · Internal note' : ''} · '
                        '${formatComplaintDateTime(resp.createdAt)}',
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _responseController,
                enabled: !_busy,
                minLines: 2,
                maxLines: 3,
                maxLength: 1500,
                decoration: InputDecoration(
                  labelText: (_isAdmin || _isSecurity)
                      ? 'Add staff response'
                      : 'Add reply',
                ),
              ),
              Row(
                children: <Widget>[
                  if (_isAdmin || _isSecurity)
                    Expanded(
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Internal staff note'),
                        value: _isInternalNote,
                        onChanged: _busy
                            ? null
                            : (bool? v) =>
                                setState(() => _isInternalNote = v ?? false),
                      ),
                    )
                  else
                    const Spacer(),
                  FilledButton.icon(
                    onPressed: _busy ? null : _sendResponse,
                    icon: const Icon(Icons.reply_rounded),
                    label: const Text('Post reply'),
                  ),
                ],
              ),
              if (_complaint.feedback != null) ...<Widget>[
                const Divider(height: 24),
                Text('Resident feedback', style: textTheme.titleSmall),
                const SizedBox(height: 6),
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFB87916),
                    ),
                    title: Text('${_complaint.feedback!.rating}/5 stars'),
                    subtitle: Text(
                      <String>[
                        if (_complaint.feedback!.comment.isNotEmpty)
                          _complaint.feedback!.comment,
                        '${_complaint.feedback!.submittedByName} · '
                            '${formatComplaintDateTime(_complaint.feedback!.submittedAt)}',
                      ].join('\n'),
                    ),
                  ),
                ),
              ] else if (_canGiveFeedback) ...<Widget>[
                const Divider(height: 24),
                Text('Rate resolution feedback', style: textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: List<Widget>.generate(5, (int index) {
                    final int stars = index + 1;
                    return ChoiceChip(
                      label: Text('$stars ★'),
                      selected: _rating == stars,
                      onSelected:
                          _busy ? null : (_) => setState(() => _rating = stars),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _feedbackController,
                  enabled: !_busy,
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Feedback comment (optional)',
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _submitFeedback,
                    icon: const Icon(Icons.rate_review_outlined),
                    label: const Text('Submit feedback'),
                  ),
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const Divider(height: 24),
              Text('Complaint history', style: textTheme.titleSmall),
              const SizedBox(height: 4),
              ..._complaint.history.reversed.map(
                (ComplaintHistoryEntry entry) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: complaintStatusColor(context, entry.status),
                  ),
                  title: Text(entry.note.isNotEmpty ? entry.note : entry.action),
                  subtitle: Text(
                    '${entry.actorName} · ${entry.actorRole} · '
                    '${formatComplaintDateTime(entry.createdAt)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: _busy ? null : () => Navigator.pop(context, _changed),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    try {
      final int index = data.indexOf(',');
      if (index < 0) throw const FormatException();
      final Uint8List bytes = base64Decode(data.substring(index + 1));
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text('Attachment preview unavailable.'),
          ),
        ),
      );
    } on FormatException {
      return const Text('Attachment preview unavailable.');
    }
  }
}
