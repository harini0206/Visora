import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/support_api.dart';
import '../themes/themes.dart';

class HelpAndSupportScreen extends StatefulWidget {
  const HelpAndSupportScreen({
    super.key,
    this.tokenProvider,
    this.api,
    this.showAdminQueue = false,
  });

  final SupportTokenProvider? tokenProvider;
  final SupportApi? api;
  final bool showAdminQueue;

  @override
  State<HelpAndSupportScreen> createState() => _HelpAndSupportScreenState();
}

class _HelpAndSupportScreenState extends State<HelpAndSupportScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey _formSectionKey = GlobalKey();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _requestSearchController =
      TextEditingController();
  late final SupportApi _api =
      widget.api ?? SupportApi(authTokenProvider: widget.tokenProvider);

  String _search = '';
  String _requestSearch = '';
  String? _category;
  String _guideRole = 'Resident';
  bool _submitting = false;
  bool _showMyRequests = false;
  bool _loadingMyRequests = false;
  bool _loadingAdminRequests = false;
  String? _myRequestsError;
  String? _adminRequestsError;
  List<SupportRequest> _myRequests = <SupportRequest>[];
  List<SupportRequest> _adminRequests = <SupportRequest>[];

  static const List<String> _categories = <String>[
    'Account access',
    'Visitor management',
    'Security',
    'Other',
  ];

  static const List<_HelpFaq> _faqs = <_HelpFaq>[
    _HelpFaq(
      'How do I create a visitor request?',
      'Open visitor registration, enter your guest and visit details, then submit '
          'the request. Approval options depend on your account and community setup.',
      <String>['visitor', 'request', 'register', 'approval'],
    ),
    _HelpFaq(
      'How can I check whether a guest was approved?',
      'Open your visitor request or visitor history and check the status shown '
          'on that record. If a request is still pending, contact your community team.',
      <String>['visitor', 'approved', 'pending', 'status'],
    ),
    _HelpFaq(
      'What should I do if I cannot sign in?',
      'Check that you are using the email address associated with your account. '
          'If the problem continues, ask your community administrator to verify your access.',
      <String>['login', 'password', 'account', 'access', 'security'],
    ),
    _HelpFaq(
      'How are visitor check-ins recorded?',
      'Authorized security staff record a guest’s arrival and departure. '
          'For a correction, contact your community administrator.',
      <String>['check-in', 'check-out', 'security', 'visitor'],
    ),
    _HelpFaq(
      'Who can help with a community access issue?',
      'Contact your property administrator or security team. You can also submit '
          'a support request below when signed in.',
      <String>['contact', 'admin', 'security', 'support'],
    ),
    _HelpFaq(
      'Where can I see the reply to my support request?',
      'Open My support requests below. The current status and any administrator '
          'response appear there after the support service has processed them.',
      <String>['support', 'request', 'reply', 'status'],
    ),
  ];

  static const Map<String, _RoleGuide> _guides = <String, _RoleGuide>{
    'Admin': _RoleGuide(
      icon: Icons.admin_panel_settings_outlined,
      summary: 'Guidance for community administrators.',
      steps: <String>[
        'Use an administrator account for management actions.',
        'Review support requests in the Admin request queue and keep status '
            'updates factual.',
        'For account access issues, verify the resident or staff member with '
            'your community before changing permissions.',
        'Escalate urgent safety concerns through your community’s established '
            'emergency process.',
      ],
    ),
    'Security Guard': _RoleGuide(
      icon: Icons.shield_outlined,
      summary: 'Guidance for the community security team.',
      steps: <String>[
        'Confirm the visitor and destination with the resident or approved '
            'community records.',
        'Record check-in and check-out actions only after they occur.',
        'Do not share resident contact details outside authorized community use.',
        'For account or app problems, contact your administrator or submit a '
            'support request when signed in.',
      ],
    ),
    'Resident': _RoleGuide(
      icon: Icons.home_outlined,
      summary: 'Guidance for residents and household members.',
      steps: <String>[
        'Provide accurate visitor details and the correct visit time.',
        'Check your visitor request status before your guest arrives.',
        'Contact community security if a visitor’s plans change unexpectedly.',
        'Submit a support request for app problems and check My support requests '
            'for updates.',
      ],
    ),
  };

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    _searchController.dispose();
    _subjectController.dispose();
    _descriptionController.dispose();
    _requestSearchController.dispose();
    super.dispose();
  }

  List<_HelpFaq> get _matchingFaqs {
    final String query = _search.trim().toLowerCase();
    if (query.isEmpty) return _faqs;
    return _faqs
        .where((_HelpFaq faq) {
          final String searchable =
              '${faq.question} ${faq.answer} ${faq.keywords.join(' ')}'
                  .toLowerCase();
          return searchable.contains(query);
        })
        .toList(growable: false);
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    final ColorScheme colors = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colors.error : colors.primary,
        ),
      );
  }

  Future<void> _scrollToForm() async {
    final BuildContext? sectionContext = _formSectionKey.currentContext;
    if (sectionContext == null) return;
    await Scrollable.ensureVisible(
      sectionContext,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;
    final String? category = _category;
    if (category == null) {
      _showMessage('Choose a support category.', isError: true);
      return;
    }

    setState(() {
      _submitting = true;
    });
    try {
      final SupportRequest request = await _api.submit(
        subject: _subjectController.text,
        category: category,
        description: _descriptionController.text,
      );
      if (!mounted) return;
      _subjectController.clear();
      _descriptionController.clear();
      _formKey.currentState?.reset();
      setState(() {
        _category = null;
        _myRequests = <SupportRequest>[request, ..._myRequests];
        _showMyRequests = true;
      });
      _showMessage('Support request submitted: ${request.id}');
    } on SupportApiException catch (error) {
      _showMessage(error.message, isError: true);
    } on AuthServiceException catch (error) {
      _showMessage(error.message, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Future<void> _loadMyRequests() async {
    setState(() {
      _loadingMyRequests = true;
      _myRequestsError = null;
      _showMyRequests = true;
    });
    try {
      final List<SupportRequest> requests = await _api.myRequests(
        search: _requestSearch,
      );
      if (!mounted) return;
      setState(() {
        _myRequests = requests;
      });
    } on SupportApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _myRequestsError = error.message;
      });
    } on AuthServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _myRequestsError = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingMyRequests = false;
        });
      }
    }
  }

  Future<void> _loadAdminRequests() async {
    setState(() {
      _loadingAdminRequests = true;
      _adminRequestsError = null;
    });
    try {
      final List<SupportRequest> requests = await _api.adminRequests();
      if (!mounted) return;
      setState(() {
        _adminRequests = requests;
      });
    } on SupportApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _adminRequestsError = error.message;
      });
    } on AuthServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _adminRequestsError = error.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingAdminRequests = false;
        });
      }
    }
  }

  Future<void> _editRequest(SupportRequest request) async {
    final Map<String, String>? update = await showDialog<Map<String, String>>(
      context: context,
      builder: (BuildContext context) => _AdminResponseDialog(request: request),
    );
    if (update == null || !mounted) return;
    try {
      await _api.update(
        id: request.id,
        status: update['status']!,
        adminResponse: update['adminResponse']!,
      );
      await _loadAdminRequests();
      _showMessage('Support request updated.');
    } on SupportApiException catch (error) {
      _showMessage(error.message, isError: true);
    } on AuthServiceException catch (error) {
      _showMessage(error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final VisoraGradients gradients =
        theme.extension<VisoraGradients>() ?? VisoraGradients.light;
    final List<String> matchingRoles = _guides.keys
        .where((String role) {
          if (_search.trim().isEmpty) return true;
          final _RoleGuide guide = _guides[role]!;
          return '$role ${guide.summary} ${guide.steps.join(' ')}'
              .toLowerCase()
              .contains(_search.trim().toLowerCase());
        })
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Image.asset(
              'assets/icons/visora_logo.png',
              width: 30,
              height: 30,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.verified_user_rounded, color: colors.primary),
            ),
            const SizedBox(width: 10),
            const Text('Help & Support'),
          ],
        ),
      ),
      body: Container(
        decoration: BoxDecoration(gradient: gradients.background),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints _) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _buildWelcomeCard(theme, gradients),
                        const SizedBox(height: 18),
                        _sectionCard(
                          title: 'Search help topics',
                          icon: Icons.search_rounded,
                          child: TextField(
                            key: const ValueKey<String>('help-search'),
                            controller: _searchController,
                            onChanged: (String value) {
                              setState(() {
                                _search = value;
                              });
                            },
                            decoration: const InputDecoration(
                              hintText: 'Try “visitor approval” or “sign in”',
                              prefixIcon: Icon(Icons.search_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildFaqs(theme),
                        const SizedBox(height: 14),
                        _buildGuides(theme, matchingRoles),
                        const SizedBox(height: 14),
                        _buildContactCard(theme),
                        const SizedBox(height: 14),
                        KeyedSubtree(
                          key: _formSectionKey,
                          child: _buildRequestForm(theme),
                        ),
                        const SizedBox(height: 14),
                        _buildMyRequests(theme),
                        if (widget.showAdminQueue) ...<Widget>[
                          const SizedBox(height: 14),
                          _buildAdminQueue(theme),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'Support requests are tied to your signed-in account. '
                          'If you cannot sign in, contact your community '
                          'administrator directly.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeCard(ThemeData theme, VisoraGradients gradients) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: gradients.brand,
        borderRadius: BorderRadius.circular(22),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradients.cardShadowColor,
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.17),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: Colors.white,
              size: 27,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'We’re here to help.',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Find an answer, explore your role guide, or send '
                  'a request to your community team.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaqs(ThemeData theme) {
    final List<_HelpFaq> faqs = _matchingFaqs;
    return _sectionCard(
      title: 'Frequently asked questions',
      icon: Icons.help_outline_rounded,
      subtitle: 'Quick answers to common questions.',
      child: faqs.isEmpty
          ? const _EmptyInline(
              icon: Icons.search_off_rounded,
              message: 'No help topics match your search.',
            )
          : Column(
              children: faqs
                  .map(
                    (_HelpFaq faq) => ExpansionTile(
                      key: PageStorageKey<String>(faq.question),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 14),
                      title: Text(
                        faq.question,
                        style: theme.textTheme.titleSmall,
                      ),
                      children: <Widget>[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            faq.answer,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.55,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(growable: false),
            ),
    );
  }

  Widget _buildGuides(ThemeData theme, List<String> matchingRoles) {
    final _RoleGuide guide = _guides[_guideRole]!;
    final bool roleMatches = matchingRoles.contains(_guideRole);
    return _sectionCard(
      title: 'Quick user guides',
      icon: Icons.menu_book_outlined,
      subtitle: 'Choose the guide that matches your role.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _guides.keys
                .map((String role) {
                  final _RoleGuide option = _guides[role]!;
                  return ChoiceChip(
                    avatar: Icon(option.icon, size: 17),
                    label: Text(role),
                    selected: _guideRole == role,
                    onSelected: (_) {
                      setState(() {
                        _guideRole = role;
                      });
                    },
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 12),
          if (!roleMatches)
            const _EmptyInline(
              icon: Icons.search_off_rounded,
              message: 'The selected guide does not match your search.',
            )
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Column(
                key: ValueKey<String>(_guideRole),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(guide.summary, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  ...guide.steps.asMap().entries.map(
                    (MapEntry<int, String> entry) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _StepNumber(number: entry.key + 1),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.value,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContactCard(ThemeData theme) {
    return _sectionCard(
      title: 'Contact support',
      icon: Icons.forum_outlined,
      subtitle: 'Reach the people who know your community.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _ContactRow(
            icon: Icons.apartment_rounded,
            title: 'Community administrator',
            description: 'For account access, community rules, or urgent visitor issues.',
          ),
          const SizedBox(height: 12),
          const _ContactRow(
            icon: Icons.shield_outlined,
            title: 'On-site security',
            description:
                'For immediate visitor arrival or access questions, use your '
                'community’s established contact channel.',
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.55,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'No support email or phone number is configured in this project. '
              'You can submit a support request below after signing in.',
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _scrollToForm,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Write a support request'),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestForm(ThemeData theme) {
    return _sectionCard(
      title: 'Submit a support request',
      icon: Icons.mark_email_unread_outlined,
      subtitle:
          'Your account identifies you to the support team. Please do not '
          'include passwords or sensitive identity numbers.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextFormField(
              key: const ValueKey<String>('support-subject'),
              controller: _subjectController,
              maxLength: 120,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Subject',
                hintText: 'Briefly describe what you need help with',
                prefixIcon: Icon(Icons.short_text_rounded),
              ),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a subject.';
                }
                if (value.trim().length < 5) {
                  return 'Subject must be at least 5 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey<String>('support-category'),
              initialValue: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: _categories
                  .map(
                    (String category) => DropdownMenuItem<String>(
                      value: category,
                      child: Text(category),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (String? value) {
                setState(() {
                  _category = value;
                });
              },
              validator: (String? value) =>
                  value == null ? 'Choose a category.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey<String>('support-description'),
              controller: _descriptionController,
              minLines: 4,
              maxLines: 7,
              maxLength: 3000,
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                labelText: 'How can we help?',
                hintText:
                    'Include the steps or details that will help us respond.',
                alignLabelWithHint: true,
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 66),
                  child: Icon(Icons.notes_rounded),
                ),
              ),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a description.';
                }
                if (value.trim().length < 10) {
                  return 'Description must be at least 10 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey<String>('submit-support-request'),
              onPressed: _submitting ? null : _submitRequest,
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _submitting ? 'Submitting…' : 'Submit support request',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Submission requires an authenticated account and a reachable '
              'Visora support API.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyRequests(ThemeData theme) {
    return _sectionCard(
      title: 'My support requests',
      icon: Icons.inbox_outlined,
      subtitle: 'View request statuses and administrator responses.',
      trailing: IconButton(
        tooltip: 'Refresh my requests',
        onPressed: _loadingMyRequests ? null : _loadMyRequests,
        icon: _loadingMyRequests
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh_rounded),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const ValueKey<String>('my-request-search'),
                  controller: _requestSearchController,
                  onChanged: (String value) {
                    _requestSearch = value;
                  },
                  onSubmitted: (_) => _loadMyRequests(),
                  decoration: const InputDecoration(
                    hintText: 'Search your requests',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Search requests',
                onPressed: _loadingMyRequests ? null : _loadMyRequests,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ],
          ),
          if (_showMyRequests) ...<Widget>[
            const SizedBox(height: 12),
            if (_loadingMyRequests)
              const _LoadingInline()
            else if (_myRequestsError != null)
              _ErrorInline(message: _myRequestsError!, onRetry: _loadMyRequests)
            else if (_myRequests.isEmpty)
              const _EmptyInline(
                icon: Icons.inbox_outlined,
                message: 'No submitted support requests were found.',
              )
            else
              ..._myRequests.map(
                (SupportRequest request) =>
                    _RequestCard(request: request, isAdmin: false),
              ),
          ],
          if (!_showMyRequests)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _loadingMyRequests ? null : _loadMyRequests,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Load my requests'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAdminQueue(ThemeData theme) {
    return _sectionCard(
      title: 'Admin request management',
      icon: Icons.admin_panel_settings_outlined,
      subtitle: 'The server restricts this queue to administrator accounts.',
      trailing: IconButton(
        tooltip: 'Refresh admin queue',
        onPressed: _loadingAdminRequests ? null : _loadAdminRequests,
        icon: _loadingAdminRequests
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.refresh_rounded),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_adminRequestsError != null)
            _ErrorInline(
              message: _adminRequestsError!,
              onRetry: _loadAdminRequests,
            )
          else if (_loadingAdminRequests)
            const _LoadingInline()
          else if (_adminRequests.isNotEmpty)
            ..._adminRequests.map(
              (SupportRequest request) => _RequestCard(
                request: request,
                isAdmin: true,
                onUpdate: () => _editRequest(request),
              ),
            )
          else
            const _EmptyInline(
              icon: Icons.admin_panel_settings_outlined,
              message:
                  'Load the queue with an administrator account to manage '
                  'support requests.',
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loadingAdminRequests ? null : _loadAdminRequests,
              icon: const Icon(Icons.lock_open_outlined),
              label: const Text('Load admin queue'),
            ),
          ),
          if (_adminRequests.isNotEmpty)
            Text(
              'Only the backend can authorize request management. '
              'This screen does not grant admin access.',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    String? subtitle,
    Widget? trailing,
  }) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: theme.textTheme.titleMedium),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing case final Widget trailingWidget) trailingWidget,
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _HelpFaq {
  const _HelpFaq(this.question, this.answer, this.keywords);

  final String question;
  final String answer;
  final List<String> keywords;
}

class _RoleGuide {
  const _RoleGuide({
    required this.icon,
    required this.summary,
    required this.steps,
  });

  final IconData icon;
  final String summary;
  final List<String> steps;
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, color: theme.colorScheme.secondary),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 3),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepNumber extends StatelessWidget {
  const _StepNumber({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 12,
      backgroundColor: colors.secondaryContainer,
      child: Text(
        '$number',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSecondaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyInline extends StatelessWidget {
  const _EmptyInline({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

class _LoadingInline extends StatelessWidget {
  const _LoadingInline();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(14),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _ErrorInline extends StatelessWidget {
  const _ErrorInline({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: colors.error),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.isAdmin,
    this.onUpdate,
  });

  final SupportRequest request;
  final bool isAdmin;
  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final Color statusColor = switch (request.status) {
      'resolved' || 'closed' => const Color(0xFF16845B),
      'in-progress' || 'acknowledged' => colors.primary,
      _ => const Color(0xFFB87916),
    };
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(request.subject, style: theme.textTheme.titleSmall),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _statusLabel(request.status),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            '${request.category} · ${_formatDate(request.createdAt)}',
            style: theme.textTheme.bodySmall,
          ),
          if (isAdmin && request.submitterName != null) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              'From ${request.submitterName}'
              '${request.submitterEmail == null ? '' : ' · ${request.submitterEmail}'}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          Text(request.description, style: theme.textTheme.bodyMedium),
          if (request.adminResponse.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text('Administrator response', style: theme.textTheme.labelLarge),
            const SizedBox(height: 3),
            Text(request.adminResponse, style: theme.textTheme.bodySmall),
          ],
          if (request.assigneeName != null) ...<Widget>[
            const SizedBox(height: 7),
            Text(
              'Assigned to ${request.assigneeName}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (onUpdate != null) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onUpdate,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Update request'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AdminResponseDialog extends StatefulWidget {
  const _AdminResponseDialog({required this.request});

  final SupportRequest request;

  @override
  State<_AdminResponseDialog> createState() => _AdminResponseDialogState();
}

class _AdminResponseDialogState extends State<_AdminResponseDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _responseController = TextEditingController(
    text: widget.request.adminResponse,
  );
  late String _status = widget.request.status;

  static const List<String> _statuses = <String>[
    'submitted',
    'acknowledged',
    'in-progress',
    'resolved',
    'closed',
  ];

  @override
  void dispose() {
    _responseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update support request'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: _statuses
                    .map(
                      (String status) => DropdownMenuItem<String>(
                        value: status,
                        child: Text(_statusLabel(status)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (String? value) {
                  if (value != null) setState(() => _status = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _responseController,
                maxLength: 3000,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Response to the user',
                  alignLabelWithHint: true,
                ),
                validator: (String? value) {
                  if (_status == 'resolved' &&
                      (value == null || value.trim().isEmpty)) {
                    return 'Add a response before resolving the request.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(<String, String>{
              'status': _status,
              'adminResponse': _responseController.text.trim(),
            });
          },
          child: const Text('Save update'),
        ),
      ],
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'in-progress' => 'In progress',
  'acknowledged' => 'Acknowledged',
  'resolved' => 'Resolved',
  'closed' => 'Closed',
  _ => 'Submitted',
};

String _formatDate(DateTime? date) {
  if (date == null) return 'Date unavailable';
  final DateTime local = date.toLocal();
  final String month = local.month.toString().padLeft(2, '0');
  final String day = local.day.toString().padLeft(2, '0');
  final String hour = (local.hour % 12 == 0 ? 12 : local.hour % 12)
      .toString()
      .padLeft(2, '0');
  final String minute = local.minute.toString().padLeft(2, '0');
  final String period = local.hour >= 12 ? 'PM' : 'AM';
  return '${local.year}-$month-$day · $hour:$minute $period';
}
