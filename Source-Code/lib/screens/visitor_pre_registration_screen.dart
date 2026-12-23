import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../models/visitor_pre_registration.dart';
import '../models/visitor_qr_pass.dart';
import '../services/auth_service.dart';
import '../services/visora_api_client.dart';
import '../services/visitor_pre_registration_service.dart';
import '../services/visitor_qr_pass_service.dart';
import '../themes/themes.dart';
import 'visitor_qr_pass_screen.dart';

class VisitorPreRegistrationScreen extends StatefulWidget {
  const VisitorPreRegistrationScreen({
    super.key,
    required this.authService,
    required this.user,
  });

  final AuthService authService;
  final AuthUser user;

  @override
  State<VisitorPreRegistrationScreen> createState() =>
      _VisitorPreRegistrationScreenState();
}

class _VisitorPreRegistrationScreenState
    extends State<VisitorPreRegistrationScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _purposeController = TextEditingController();

  late final VisitorPreRegistrationService _service =
      VisitorPreRegistrationService(widget.authService.apiClient);
  late final VisitorQrPassService _qrPassService = VisitorQrPassService(
    widget.authService.apiClient,
  );

  List<VisitorPreRegistration> _requests = <VisitorPreRegistration>[];
  final Map<String, VisitorQrPass> _issuedPasses = <String, VisitorQrPass>{};
  DateTime? _arrivalDate;
  TimeOfDay? _arrivalTime;
  DateTime? _departureDate;
  TimeOfDay? _departureTime;
  String _statusFilter = 'all';
  String? _error;
  String? _scheduleError;
  String? _busyRequestId;
  bool _loading = true;
  bool _submitting = false;

  bool get _isResident => widget.user.role == UserRole.resident;
  bool get _isAdmin => widget.user.role == UserRole.admin;

  @override
  void initState() {
    super.initState();
    if (_isResident || _isAdmin) unawaited(_loadRequests());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _purposeController.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<VisitorPreRegistration> requests = await _service
          .loadRequests();
      if (mounted) setState(() => _requests = requests);
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final bool valid = _formKey.currentState?.validate() ?? false;
    final DateTime? arrivalAt = _combine(_arrivalDate, _arrivalTime);
    final DateTime? departureAt = _combine(_departureDate, _departureTime);
    String? scheduleError;
    if (arrivalAt == null || departureAt == null) {
      scheduleError = 'Choose an arrival and expected departure date and time.';
    } else if (!arrivalAt.isAfter(DateTime.now())) {
      scheduleError = 'Arrival must be scheduled for a future time.';
    } else if (!departureAt.isAfter(arrivalAt)) {
      scheduleError = 'Expected departure must be later than arrival.';
    }
    setState(() {
      _scheduleError = scheduleError;
      _error = null;
    });
    if (!valid || scheduleError != null) return;
    if (widget.user.unit.trim().isEmpty) {
      setState(() {
        _error = 'Your account has no home or flat number. Ask an administrator to update your resident profile before scheduling a visitor.';
      });
      return;
    }

    setState(() => _submitting = true);
    try {
      final VisitorPreRegistration request = await _service.createRequest(
        name: _nameController.text,
        phone: _phoneController.text,
        purpose: _purposeController.text,
        arrivalAt: arrivalAt!,
        departureAt: departureAt!,
      );
      if (!mounted) return;
      setState(() {
        _requests = <VisitorPreRegistration>[request, ..._requests];
        _statusFilter = 'all';
        _nameController.clear();
        _phoneController.clear();
        _purposeController.clear();
        _arrivalDate = null;
        _arrivalTime = null;
        _departureDate = null;
        _departureTime = null;
        _scheduleError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Visitor request submitted for Admin review.'),
        ),
      );
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _decide(
    VisitorPreRegistration request,
    VisitorRequestStatus status,
  ) async {
    setState(() {
      _busyRequestId = request.id;
      _error = null;
    });
    try {
      final VisitorPreRegistration updated = await _service.decideRequest(
        requestId: request.id,
        status: status,
      );
      if (!mounted) return;
      setState(() {
        _requests = _requests
            .map(
              (VisitorPreRegistration item) =>
                  item.id == updated.id ? updated : item,
            )
            .toList(growable: false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Request ${status.label.toLowerCase()}.')),
      );
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busyRequestId = null);
    }
  }

  Future<void> _generatePass(VisitorPreRegistration request) async {
    final VisitorQrPass? existingPass = _issuedPasses[request.id];
    if (existingPass != null) {
      await _openPass(existingPass);
      return;
    }
    setState(() {
      _busyRequestId = request.id;
      _error = null;
    });
    try {
      final VisitorQrPass pass = await _qrPassService.generatePass(request.id);
      if (!mounted) return;
      _issuedPasses[request.id] = pass;
      await _openPass(pass);
    } on VisoraApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on AuthServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busyRequestId = null);
    }
  }

  Future<void> _openPass(VisitorQrPass pass) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => VisitorQrPassScreen(
          pass: pass,
          passService: _qrPassService,
          canViewContactDetails: _isAdmin || _isResident,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isResident && !_isAdmin) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Visitor pre-registration is not available for this role.',
          ),
        ),
      );
    }
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final List<VisitorPreRegistration> visibleRequests = _requests
        .where(
          (VisitorPreRegistration request) =>
              _statusFilter == 'all' || request.status.value == _statusFilter,
        )
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: _loadRequests,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _PageHeading(isAdmin: _isAdmin),
                const SizedBox(height: 18),
                if (_isResident) ...<Widget>[
                  _buildRegistrationForm(context),
                  const SizedBox(height: 24),
                ],
                if (_error != null) ...<Widget>[
                  _ErrorCard(message: _error!, onRetry: _loadRequests),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _isAdmin ? 'Visitor requests' : 'Your requests',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh requests',
                      onPressed: _loading ? null : _loadRequests,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      <(String, String)>[
                            ('all', 'All'),
                            ('pending', 'Pending'),
                            ('approved', 'Approved'),
                            ('rejected', 'Rejected'),
                          ]
                          .map(
                            ((String, String) item) => ChoiceChip(
                              label: Text(item.$2),
                              selected: _statusFilter == item.$1,
                              onSelected: (_) =>
                                  setState(() => _statusFilter = item.$1),
                            ),
                          )
                          .toList(growable: false),
                ),
                const SizedBox(height: 14),
                if (_loading && _requests.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 52),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (visibleRequests.isEmpty)
                  _EmptyRequests(isAdmin: _isAdmin, filter: _statusFilter)
                else
                  ...visibleRequests.map(
                    (VisitorPreRegistration request) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _RequestCard(
                        request: request,
                        isAdmin: _isAdmin,
                        isBusy: _busyRequestId == request.id,
                        hasPass: _issuedPasses.containsKey(request.id),
                        onGeneratePass: () => _generatePass(request),
                        onApprove: () =>
                            _decide(request, VisitorRequestStatus.approved),
                        onReject: () =>
                            _decide(request, VisitorRequestStatus.rejected),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Request status is retrieved from the Visora server.',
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

  Widget _buildRegistrationForm(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Pre-register a visitor', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                widget.user.unit.trim().isEmpty
                    ? 'Your resident profile needs a home or flat number before a request can be submitted.'
                    : 'Requests are sent to an Administrator for approval.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double fieldWidth = constraints.maxWidth >= 680
                      ? (constraints.maxWidth - 14) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: <Widget>[
                      SizedBox(
                        width: fieldWidth,
                        child: TextFormField(
                          key: const ValueKey<String>('pre-register-name'),
                          controller: _nameController,
                          textCapitalization: TextCapitalization.words,
                          maxLength: 80,
                          decoration: const InputDecoration(
                            labelText: 'Visitor name',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            counterText: '',
                          ),
                          validator: (String? value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter the visitor name.'
                              : null,
                        ),
                      ),
                      SizedBox(
                        width: fieldWidth,
                        child: TextFormField(
                          key: const ValueKey<String>('pre-register-phone'),
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          maxLength: 20,
                          decoration: const InputDecoration(
                            labelText: 'Phone number',
                            prefixIcon: Icon(Icons.phone_outlined),
                            counterText: '',
                          ),
                          validator: (String? value) {
                            final String phone = value?.trim() ?? '';
                            if (!RegExp(r'^[+\d\s().-]{7,20}$')
                                .hasMatch(phone)) {
                              return 'Enter a valid phone number.';
                            }
                            return null;
                          },
                        ),
                      ),
                      SizedBox(
                        width: fieldWidth,
                        child: TextFormField(
                          key: const ValueKey<String>('pre-register-purpose'),
                          controller: _purposeController,
                          maxLength: 160,
                          decoration: const InputDecoration(
                            labelText: 'Purpose of visit',
                            prefixIcon: Icon(Icons.notes_rounded),
                            counterText: '',
                          ),
                          validator: (String? value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter the purpose of the visit.'
                              : null,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Text('Arrival', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              _buildScheduleControls(context, arrival: true),
              const SizedBox(height: 16),
              Text('Expected departure', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              _buildScheduleControls(context, arrival: false),
              if (_scheduleError != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _scheduleError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const ValueKey<String>('submit-pre-registration'),
                  onPressed: _submitting ? null : _submit,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    _submitting ? 'Submitting…' : 'Submit for approval',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleControls(BuildContext context, {required bool arrival}) {
    final DateTime? date = arrival ? _arrivalDate : _departureDate;
    final TimeOfDay? time = arrival ? _arrivalTime : _departureTime;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        OutlinedButton.icon(
          onPressed: () => _pickDate(arrival: arrival),
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(date == null ? 'Select date' : _formatDate(date)),
        ),
        OutlinedButton.icon(
          onPressed: () => _pickTime(arrival: arrival),
          icon: const Icon(Icons.schedule_rounded),
          label: Text(time == null ? 'Select time' : time.format(context)),
        ),
      ],
    );
  }

  Future<void> _pickDate({required bool arrival}) async {
    final DateTime now = DateTime.now();
    final DateTime firstDate = arrival
        ? DateTime(now.year, now.month, now.day)
        : (_arrivalDate ?? DateTime(now.year, now.month, now.day));
    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: (arrival ? _arrivalDate : _departureDate) ?? firstDate,
      firstDate: firstDate,
      lastDate: DateTime(2099, 12, 31),
    );
    if (selected == null || !mounted) return;
    final DateTime date = DateTime(selected.year, selected.month, selected.day);
    setState(() {
      if (arrival) {
        _arrivalDate = date;
        if (_departureDate == null || _departureDate!.isBefore(date)) {
          _departureDate = date;
        }
      } else {
        _departureDate = date;
      }
      _scheduleError = null;
    });
  }

  Future<void> _pickTime({required bool arrival}) async {
    final TimeOfDay? selected = await showTimePicker(
      context: context,
      initialTime: (arrival ? _arrivalTime : _departureTime) ?? TimeOfDay.now(),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (arrival) {
        _arrivalTime = selected;
      } else {
        _departureTime = selected;
      }
      _scheduleError = null;
    });
  }

  DateTime? _combine(DateTime? date, TimeOfDay? time) {
    if (date == null || time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _formatDate(DateTime value) {
    final String month = value.month.toString().padLeft(2, '0');
    final String day = value.day.toString().padLeft(2, '0');
    return '$day/$month/${value.year}';
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({required this.isAdmin});

  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient:
            theme.extension<VisoraGradients>()?.brand ??
            VisoraGradients.light.brand,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.event_available_rounded,
            color: Colors.white,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isAdmin ? 'Visitor approvals' : 'Plan a visitor’s arrival',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isAdmin ? 'Review requests submitted by residents.' : 'Send a visit schedule to your community Administrator.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onPrimary.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.isAdmin,
    required this.isBusy,
    required this.hasPass,
    required this.onGeneratePass,
    required this.onApprove,
    required this.onReject,
  });

  final VisitorPreRegistration request;
  final bool isAdmin;
  final bool isBusy;
  final bool hasPass;
  final VoidCallback onGeneratePass;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final Color statusColor = switch (request.status) {
      VisitorRequestStatus.approved ||
      VisitorRequestStatus.checkedIn => const Color(0xFF16845B),
      VisitorRequestStatus.rejected => colors.error,
      VisitorRequestStatus.checkedOut => colors.primary,
      VisitorRequestStatus.pending => const Color(0xFFB87916),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                      Text(request.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 3),
                      Text(
                        '${request.purpose} · ${request.phone}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    request.status.label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: <Widget>[
                _DetailLine(
                  icon: Icons.login_rounded,
                  text: 'Arrival: ${_formatDateTime(request.arrivalAt)}',
                ),
                _DetailLine(
                  icon: Icons.logout_rounded,
                  text: 'Departure: ${_formatDateTime(request.departureAt)}',
                ),
                _DetailLine(
                  icon: Icons.home_outlined,
                  text: 'Unit ${request.unit}',
                ),
                if (isAdmin)
                  _DetailLine(
                    icon: Icons.person_outline_rounded,
                    text: request.residentName,
                  ),
              ],
            ),
            if (request.status == VisitorRequestStatus.approved ||
                hasPass) ...<Widget>[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: isBusy ? null : onGeneratePass,
                icon: const Icon(Icons.qr_code_2_rounded),
                label: Text(
                  hasPass
                      ? 'View / share digital pass'
                      : 'Issue visitor QR pass',
                ),
              ),
            ],
            if (isAdmin &&
                request.status == VisitorRequestStatus.pending) ...<Widget>[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: isBusy ? null : onReject,
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('Reject'),
                  ),
                  FilledButton.icon(
                    onPressed: isBusy ? null : onApprove,
                    icon: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: const Text('Approve'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime value) {
    final DateTime local = value.toLocal();
    final String day = local.day.toString().padLeft(2, '0');
    final String month = local.month.toString().padLeft(2, '0');
    final String hour = local.hour.toString().padLeft(2, '0');
    final String minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.isAdmin, required this.filter});

  final bool isAdmin;
  final String filter;

  @override
  Widget build(BuildContext context) {
    final String message = switch (filter) {
      'pending' => 'No pending visitor requests.',
      'approved' => 'No approved visitor requests.',
      'rejected' => 'No rejected visitor requests.',
      _ =>
        isAdmin
            ? 'No visitor pre-registration requests have been submitted.'
            : 'Your visitor requests will appear here after submission.',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: <Widget>[
            Icon(
              Icons.event_note_rounded,
              size: 36,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(message, style: TextStyle(color: colors.error)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
