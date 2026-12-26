import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/parking_management.dart';
import '../services/auth_service.dart';
import '../services/parking_management_service.dart';
import '../services/visora_api_client.dart';

class ParkingManagementScreen extends StatefulWidget {
  const ParkingManagementScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<ParkingManagementScreen> createState() =>
      _ParkingManagementScreenState();
}

class _ParkingManagementScreenState extends State<ParkingManagementScreen> {
  late final ParkingManagementService _service = ParkingManagementService(
    widget.authService.apiClient,
  );
  final TextEditingController _searchController = TextEditingController();
  List<ParkingSlot> _slots = <ParkingSlot>[];
  List<ParkingAssignmentRecord> _history = <ParkingAssignmentRecord>[];
  String _slotFilter = 'all';
  String _historyFilter = 'all';
  String? _error;
  bool _loading = true;
  String? _busySlotId;
  int _loadVersion = 0;

  bool get _isAdmin => widget.user.role == UserRole.admin;
  bool get _canAssign =>
      widget.user.role == UserRole.admin ||
      widget.user.role == UserRole.security;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final int version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<ParkingSlot> slots = await _service.loadSlots();
      final List<ParkingAssignmentRecord> history = await _service
          .loadHistory();
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _slots = slots;
        _history = history;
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
      _loading = false;
    });
  }

  Future<void> _createSlot() async {
    final String? slotNumber = await _showSlotDialog();
    if (slotNumber == null || !mounted) return;
    setState(() {
      _busySlotId = 'new';
      _error = null;
    });
    try {
      await _service.createSlot(slotNumber);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Parking slot ${slotNumber.trim()} added.')),
      );
      await _load();
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<void> _editSlot(ParkingSlot slot) async {
    final String? slotNumber = await _showSlotDialog(
      initialValue: slot.slotNumber,
      title: 'Update parking slot',
    );
    if (slotNumber == null || !mounted) return;
    setState(() {
      _busySlotId = slot.id;
      _error = null;
    });
    try {
      await _service.updateSlot(slot.id, slotNumber: slotNumber);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Parking slot updated.')));
      await _load();
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<String?> _showSlotDialog({
    String initialValue = '',
    String title = 'Add parking slot',
  }) async {
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final TextEditingController controller = TextEditingController(
      text: initialValue,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            maxLength: 20,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Slot number',
              hintText: 'e.g. A-12',
              prefixIcon: Icon(Icons.local_parking_rounded),
            ),
            validator: (String? value) {
              final String normalized = value?.trim() ?? '';
              if (normalized.isEmpty ||
                  !RegExp(r'^[A-Za-z0-9][A-Za-z0-9 -]{0,19}$')
                      .hasMatch(normalized)) {
                return 'Use up to 20 letters, numbers, spaces or hyphens.';
              }
              return null;
            },
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, controller.text.trim());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _setSlotActive(ParkingSlot slot, bool active) async {
    final bool confirmed =
        active ||
        await _confirm(
          title: 'Deactivate ${slot.slotNumber}?',
          message: 'This slot can be reactivated later. Assigned slots cannot be deactivated.',
        );
    if (!confirmed || !mounted) return;
    setState(() {
      _busySlotId = slot.id;
      _error = null;
    });
    try {
      await _service.updateSlot(slot.id, active: active);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            active
                ? 'Parking slot ${slot.slotNumber} activated.'
                : 'Parking slot ${slot.slotNumber} deactivated.',
          ),
        ),
      );
      await _load();
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _assignVisitor(ParkingSlot slot) async {
    setState(() {
      _busySlotId = slot.id;
      _error = null;
    });
    try {
      final List<AssignableVisitor> visitors = await _service
          .loadAssignableVisitors();
      if (!mounted) return;
      final bool? assigned = await _showAssignmentDialog(slot, visitors);
      if (assigned != true || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Visitor assigned to ${slot.slotNumber}.')),
      );
      await _load();
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busySlotId = null);
    }
  }

  Future<bool?> _showAssignmentDialog(
    ParkingSlot slot,
    List<AssignableVisitor> visitors,
  ) async {
    if (visitors.isEmpty) {
      return showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          title: const Text('Assign parking'),
          content: const Text(
            'There are no approved visitors available for a parking assignment.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }

    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final AssignableVisitor first = visitors.first;
    final TextEditingController registrationController = TextEditingController(
      text: first.vehicleRegistration,
    );
    final TextEditingController modelController = TextEditingController(
      text: first.vehicleModel,
    );
    String selectedType = vehicleTypes.contains(first.vehicleType)
        ? first.vehicleType
        : 'car';
    AssignableVisitor selectedVisitor = first;
    bool saving = false;
    String? dialogError;
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) =>
            AlertDialog(
              title: Text('Assign ${slot.slotNumber}'),
              content: SizedBox(
                width: 440,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        DropdownButtonFormField<AssignableVisitor>(
                          initialValue: selectedVisitor,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Approved visitor',
                          ),
                          items: visitors
                              .map(
                                (AssignableVisitor visitor) =>
                                    DropdownMenuItem<AssignableVisitor>(
                                      value: visitor,
                                      child: Text(
                                        '${visitor.name} · ${visitor.unit}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                              )
                              .toList(growable: false),
                          onChanged: saving
                              ? null
                              : (AssignableVisitor? visitor) {
                                  if (visitor == null) return;
                                  setDialogState(() {
                                    selectedVisitor = visitor;
                                    registrationController.text =
                                        visitor.vehicleRegistration;
                                    modelController.text = visitor.vehicleModel;
                                    selectedType =
                                        vehicleTypes.contains(
                                          visitor.vehicleType,
                                        )
                                        ? visitor.vehicleType
                                        : 'car';
                                  });
                                },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: registrationController,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 20,
                          decoration: const InputDecoration(
                            labelText: 'Vehicle registration',
                            prefixIcon: Icon(Icons.directions_car_outlined),
                          ),
                          validator: (String? value) {
                            final String normalized = value?.trim() ?? '';
                            return RegExp(r'^[A-Za-z0-9][A-Za-z0-9 -]{1,19}$')
                                    .hasMatch(normalized)
                                ? null
                                : 'Enter a valid registration (2–20 characters).';
                          },
                        ),
                        DropdownButtonFormField<String>(
                          key: ValueKey<String>(selectedType),
                          initialValue: selectedType,
                          decoration: const InputDecoration(
                            labelText: 'Vehicle type',
                          ),
                          items: vehicleTypes
                              .map(
                                (String type) => DropdownMenuItem<String>(
                                  value: type,
                                  child: Text(_vehicleTypeLabel(type)),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: saving
                              ? null
                              : (String? value) {
                                  if (value != null) {
                                    setDialogState(() => selectedType = value);
                                  }
                                },
                        ),
                        TextFormField(
                          controller: modelController,
                          maxLength: 60,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Vehicle model (optional)',
                            prefixIcon: Icon(Icons.car_rental_outlined),
                          ),
                        ),
                        if (dialogError != null) ...<Widget>[
                          const SizedBox(height: 8),
                          Text(
                            dialogError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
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
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!(formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          setDialogState(() {
                            saving = true;
                            dialogError = null;
                          });
                          try {
                            await _service.assignVisitor(
                              slotId: slot.id,
                              visitorId: selectedVisitor.id,
                              vehicleRegistration: registrationController.text
                                  .trim(),
                              vehicleType: selectedType,
                              vehicleModel: modelController.text.trim(),
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext, true);
                            }
                          } on VisoraApiException catch (error) {
                            setDialogState(() {
                              saving = false;
                              dialogError = error.message;
                            });
                          } on AuthServiceException catch (error) {
                            setDialogState(() {
                              saving = false;
                              dialogError = error.message;
                            });
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Assign slot'),
                ),
              ],
            ),
      ),
    );
    registrationController.dispose();
    modelController.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String search = _searchController.text.trim().toLowerCase();
    final List<ParkingSlot> visibleSlots = _slots
        .where((ParkingSlot slot) {
          final bool matchesStatus =
              _slotFilter == 'all' || slot.status.name == _slotFilter;
          final ParkingAssignmentSummary? assignment = slot.assignment;
          final bool matchesSearch =
              search.isEmpty ||
              slot.slotNumber.toLowerCase().contains(search) ||
              (assignment != null &&
                  <String>[
                    assignment.visitorName,
                    assignment.residentName,
                    assignment.unit,
                    assignment.vehicleRegistration,
                    assignment.vehicleModel,
                  ].any(
                    (String value) => value.toLowerCase().contains(search),
                  ));
          return matchesStatus && matchesSearch;
        })
        .toList(growable: false);
    final List<ParkingAssignmentRecord> visibleHistory = _history
        .where((ParkingAssignmentRecord record) {
          final bool matchesStatus =
              _historyFilter == 'all' || record.status == _historyFilter;
          final bool matchesSearch =
              search.isEmpty ||
              <String>[
                record.slotNumber,
                record.visitorName,
                record.residentName,
                record.unit,
                record.vehicleRegistration,
                record.vehicleModel,
              ].any((String value) => value.toLowerCase().contains(search));
          return matchesStatus && matchesSearch;
        })
        .toList(growable: false);

    return DefaultTabController(
      length: 2,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Parking management',
                                style: theme.textTheme.headlineSmall,
                              ),
                              Text(
                                _isAdmin
                                    ? 'Manage community slots and visitor assignments.'
                                    : widget.user.role == UserRole.security
                                    ? 'View availability and assign approved visitors.'
                                    : 'View current parking availability.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (_isAdmin)
                          FilledButton.icon(
                            onPressed: _busySlotId == null ? _createSlot : null,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add slot'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search slot, visitor, unit or vehicle',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TabBar(
                      tabs: <Widget>[
                        const Tab(
                          icon: Icon(Icons.local_parking_rounded),
                          text: 'Slots',
                        ),
                        const Tab(
                          icon: Icon(Icons.history_rounded),
                          text: 'Assignment history',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _ParkingError(message: _error!, onRetry: _load),
            ),
          Expanded(
            child: _loading && _slots.isEmpty && _history.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    children: <Widget>[
                      _buildSlotsList(visibleSlots),
                      _buildHistoryList(visibleHistory),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotsList(List<ParkingSlot> slots) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          _ParkingCounts(slots: _slots),
          const SizedBox(height: 10),
          _buildSlotFilters(),
          const SizedBox(height: 10),
          if (slots.isEmpty)
            const _ParkingEmpty(
              message: 'No parking slots match the selected filter.',
            )
          else
            ...slots.map(
              (ParkingSlot slot) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: _ParkingSlotCard(
                    slot: slot,
                    isAdmin: _isAdmin,
                    canAssign: _canAssign,
                    busy: _busySlotId == slot.id,
                    onEdit: () => unawaited(_editSlot(slot)),
                    onSetActive: (bool active) =>
                        unawaited(_setSlotActive(slot, active)),
                    onAssign: () => unawaited(_assignVisitor(slot)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHistoryList(List<ParkingAssignmentRecord> records) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: <Widget>[
          _buildHistoryFilters(),
          const SizedBox(height: 10),
          if (records.isEmpty)
            const _ParkingEmpty(
              message: 'No parking assignments match the selected filter.',
            )
          else
            ...records.map(
              (ParkingAssignmentRecord record) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: _ParkingHistoryCard(record: record),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotFilters() {
    final List<(String, String)> filters = <(String, String)>[
      ('all', 'All'),
      ('available', 'Available'),
      ('reserved', 'Reserved'),
      ('occupied', 'Occupied'),
      if (_isAdmin) ('inactive', 'Inactive'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters
            .map(
              ((String, String) item) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(item.$2),
                  selected: _slotFilter == item.$1,
                  onSelected: (_) => setState(() => _slotFilter = item.$1),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }

  Widget _buildHistoryFilters() {
    const List<(String, String)> filters = <(String, String)>[
      ('all', 'All'),
      ('reserved', 'Reserved'),
      ('occupied', 'Occupied'),
      ('released', 'Released'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters
            .map(
              ((String, String) item) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(item.$2),
                  selected: _historyFilter == item.$1,
                  onSelected: (_) => setState(() => _historyFilter = item.$1),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}

class _ParkingCounts extends StatelessWidget {
  const _ParkingCounts({required this.slots});

  final List<ParkingSlot> slots;

  @override
  Widget build(BuildContext context) {
    final List<(String, int, Color)> counts = <(String, int, Color)>[
      (
        'Available',
        slots
            .where(
              (ParkingSlot slot) => slot.status == ParkingSlotStatus.available,
            )
            .length,
        const Color(0xFF16845B),
      ),
      (
        'Reserved',
        slots
            .where(
              (ParkingSlot slot) => slot.status == ParkingSlotStatus.reserved,
            )
            .length,
        const Color(0xFFB87916),
      ),
      (
        'Occupied',
        slots
            .where(
              (ParkingSlot slot) => slot.status == ParkingSlotStatus.occupied,
            )
            .length,
        const Color(0xFF7C3AED),
      ),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: counts
          .map(
            ((String, int, Color) item) => SizedBox(
              width: 135,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.$2.toString(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: item.$3,
                          fontWeight: FontWeight.w700,
                        ),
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
  }
}

class _ParkingSlotCard extends StatelessWidget {
  const _ParkingSlotCard({
    required this.slot,
    required this.isAdmin,
    required this.canAssign,
    required this.busy,
    required this.onEdit,
    required this.onSetActive,
    required this.onAssign,
  });

  final ParkingSlot slot;
  final bool isAdmin;
  final bool canAssign;
  final bool busy;
  final VoidCallback onEdit;
  final ValueChanged<bool> onSetActive;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ParkingAssignmentSummary? assignment = slot.assignment;
    final Color statusColor = _parkingStatusColor(context, slot.status.name);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  backgroundColor: statusColor.withValues(alpha: 0.12),
                  foregroundColor: statusColor,
                  child: const Icon(Icons.local_parking_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    slot.slotNumber,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                _ParkingStatusPill(
                  label: slot.status.label,
                  color: statusColor,
                ),
              ],
            ),
            if (assignment != null) ...<Widget>[
              const Divider(height: 24),
              Wrap(
                spacing: 22,
                runSpacing: 10,
                children: <Widget>[
                  _ParkingDetail(
                    icon: Icons.person_outline_rounded,
                    label: 'Visitor',
                    value: assignment.visitorName,
                  ),
                  _ParkingDetail(
                    icon: Icons.home_outlined,
                    label: 'Host / unit',
                    value: '${assignment.residentName} · ${assignment.unit}',
                  ),
                  _ParkingDetail(
                    icon: Icons.directions_car_outlined,
                    label: 'Vehicle',
                    value:
                        '${assignment.vehicleRegistration} · ${_vehicleTypeLabel(assignment.vehicleType)}${assignment.vehicleModel.isEmpty ? '' : ' · ${assignment.vehicleModel}'}',
                  ),
                  _ParkingDetail(
                    icon: Icons.schedule_rounded,
                    label: 'Assigned',
                    value: _formatParkingDate(assignment.assignedAt),
                  ),
                ],
              ),
            ],
            if (isAdmin ||
                (canAssign &&
                    slot.status == ParkingSlotStatus.available)) ...<Widget>[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  if (canAssign && slot.status == ParkingSlotStatus.available)
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : onAssign,
                      icon: const Icon(Icons.directions_car_filled_outlined),
                      label: const Text('Assign visitor'),
                    ),
                  if (isAdmin && slot.status == ParkingSlotStatus.inactive)
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => onSetActive(true),
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: const Text('Reactivate'),
                    ),
                  if (isAdmin &&
                      slot.status == ParkingSlotStatus.available) ...<Widget>[
                    OutlinedButton.icon(
                      onPressed: busy ? null : onEdit,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => onSetActive(false),
                      icon: const Icon(Icons.block_outlined),
                      label: const Text('Deactivate'),
                    ),
                  ],
                  if (busy)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ParkingHistoryCard extends StatelessWidget {
  const _ParkingHistoryCard({required this.record});

  final ParkingAssignmentRecord record;

  @override
  Widget build(BuildContext context) {
    final Color color = _parkingStatusColor(context, record.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Slot ${record.slotNumber} · ${record.visitorName}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                _ParkingStatusPill(
                  label: _parkingStatusLabel(record.status),
                  color: color,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 22,
              runSpacing: 10,
              children: <Widget>[
                _ParkingDetail(
                  icon: Icons.home_outlined,
                  label: 'Host / unit',
                  value: '${record.residentName} · ${record.unit}',
                ),
                _ParkingDetail(
                  icon: Icons.directions_car_outlined,
                  label: 'Vehicle',
                  value:
                      '${record.vehicleRegistration} · ${_vehicleTypeLabel(record.vehicleType)}${record.vehicleModel.isEmpty ? '' : ' · ${record.vehicleModel}'}',
                ),
                _ParkingDetail(
                  icon: Icons.event_available_outlined,
                  label: 'Assigned',
                  value: _formatParkingDate(record.assignedAt),
                ),
                if (record.checkedInAt != null)
                  _ParkingDetail(
                    icon: Icons.login_rounded,
                    label: 'Checked in',
                    value: _formatParkingDate(record.checkedInAt!),
                  ),
                if (record.releasedAt != null)
                  _ParkingDetail(
                    icon: Icons.logout_rounded,
                    label: 'Released',
                    value: _formatParkingDate(record.releasedAt!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ParkingDetail extends StatelessWidget {
  const _ParkingDetail({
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
      width: 240,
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

class _ParkingStatusPill extends StatelessWidget {
  const _ParkingStatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ParkingError extends StatelessWidget {
  const _ParkingError({required this.message, required this.onRetry});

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
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: color)),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _ParkingEmpty extends StatelessWidget {
  const _ParkingEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.local_parking_outlined,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

const List<String> vehicleTypes = <String>[
  'car',
  'motorcycle',
  'van',
  'truck',
  'other',
];

String _vehicleTypeLabel(String type) => switch (type) {
  'car' => 'Car',
  'motorcycle' => 'Motorcycle',
  'van' => 'Van',
  'truck' => 'Truck',
  _ => 'Other',
};

Color _parkingStatusColor(BuildContext context, String status) =>
    switch (status) {
      'available' || 'released' => const Color(0xFF16845B),
      'reserved' => const Color(0xFFB87916),
      'occupied' => const Color(0xFF7C3AED),
      'inactive' => Theme.of(context).colorScheme.onSurfaceVariant,
      _ => Theme.of(context).colorScheme.error,
    };

String _parkingStatusLabel(String status) => switch (status) {
  'reserved' => 'Reserved',
  'occupied' => 'Occupied',
  'released' => 'Released',
  _ => status,
};

String _formatParkingDate(DateTime value) {
  final DateTime local = value.toLocal();
  final String day = local.day.toString().padLeft(2, '0');
  final String month = local.month.toString().padLeft(2, '0');
  final String hour = (local.hour % 12 == 0 ? 12 : local.hour % 12)
      .toString()
      .padLeft(2, '0');
  final String minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/${local.year} · $hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
}
