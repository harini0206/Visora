import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/visora_api_client.dart';
import 'complaint_management_screen.dart';
import 'dashboard_screen.dart';
import 'emergency_sos_screen.dart';
import 'fire_safety_screen.dart';
import 'help_and_support_screen.dart';
import 'incident_management_screen.dart';
import 'notifications_screen.dart';
import 'parking_management_screen.dart';
import 'patrol_management_screen.dart';
import 'visitor_history_reports_screen.dart';
import 'visitor_pre_registration_screen.dart';
import 'visitor_qr_scanner_screen.dart';
import 'visitor_security_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.authService, required this.user});

  final AuthService authService;
  final AuthUser user;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  final GlobalKey<NotificationsScreenState> _notificationsKey =
      GlobalKey<NotificationsScreenState>();
  late final NotificationService _notificationService = NotificationService(
    widget.authService.apiClient,
  );
  int _unreadNotificationCount = 0;
  String? _notificationCountError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadUnreadNotificationCount());
  }

  List<_AppNavigationItem> get _items => <_AppNavigationItem>[
    _AppNavigationItem(
      label: 'Dashboard',
      icon: Icons.space_dashboard_outlined,
      selectedIcon: Icons.space_dashboard_rounded,
      page: DashboardScreen(
        authService: widget.authService,
        role: widget.user.role,
      ),
    ),
    _AppNavigationItem(
      label: 'History',
      icon: Icons.history_outlined,
      selectedIcon: Icons.history_rounded,
      page: VisitorHistoryReportsScreen(authService: widget.authService),
    ),
    _AppNavigationItem(
      label: 'Parking',
      icon: Icons.local_parking_outlined,
      selectedIcon: Icons.local_parking_rounded,
      page: ParkingManagementScreen(
        authService: widget.authService,
        user: widget.user,
      ),
    ),
    _AppNavigationItem(
      label: 'Incidents',
      icon: Icons.warning_amber_outlined,
      selectedIcon: Icons.warning_amber_rounded,
      page: IncidentManagementScreen(
        authService: widget.authService,
        user: widget.user,
      ),
    ),
    _AppNavigationItem(
      label: 'SOS',
      icon: Icons.emergency_outlined,
      selectedIcon: Icons.emergency_rounded,
      page: EmergencySosScreen(
        authService: widget.authService,
        user: widget.user,
      ),
    ),
    _AppNavigationItem(
      label: 'Notifications',
      icon: Icons.notifications_none_rounded,
      selectedIcon: Icons.notifications_rounded,
      showUnreadBadge: true,
      page: NotificationsScreen(
        key: _notificationsKey,
        notificationService: _notificationService,
        onUnreadCountChanged: _onUnreadCountChanged,
      ),
    ),
    if (widget.user.role == UserRole.admin ||
        widget.user.role == UserRole.security)
      _AppNavigationItem(
        label: 'Security',
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
        page: VisitorSecurityScreen(
          authService: widget.authService,
          user: widget.user,
        ),
      ),
    if (widget.user.role == UserRole.admin ||
        widget.user.role == UserRole.security)
      _AppNavigationItem(
        label: 'Patrols',
        icon: Icons.route_outlined,
        selectedIcon: Icons.route_rounded,
        page: PatrolManagementScreen(
          authService: widget.authService,
          user: widget.user,
        ),
      ),
    if (widget.user.role == UserRole.admin ||
        widget.user.role == UserRole.security)
      _AppNavigationItem(
        label: 'Fire Safety',
        icon: Icons.fire_extinguisher_outlined,
        selectedIcon: Icons.fire_extinguisher_rounded,
        page: FireSafetyScreen(
          authService: widget.authService,
          user: widget.user,
        ),
      ),
    if (widget.user.role == UserRole.admin ||
        widget.user.role == UserRole.security)
      _AppNavigationItem(
        label: 'Scan QR',
        icon: Icons.qr_code_scanner_outlined,
        selectedIcon: Icons.qr_code_scanner_rounded,
        page: VisitorQrScannerScreen(
          authService: widget.authService,
          user: widget.user,
        ),
      ),
    if (widget.user.role == UserRole.admin ||
        widget.user.role == UserRole.resident)
      _AppNavigationItem(
        label: widget.user.role == UserRole.admin ? 'Approvals' : 'Visitors',
        icon: Icons.event_available_outlined,
        selectedIcon: Icons.event_available_rounded,
        page: VisitorPreRegistrationScreen(
          authService: widget.authService,
          user: widget.user,
        ),
      ),
    _AppNavigationItem(
      label: widget.user.role == UserRole.admin ? 'Support' : 'Help',
      icon: Icons.support_agent_outlined,
      selectedIcon: Icons.support_agent_rounded,
      page: HelpAndSupportScreen(
        tokenProvider: widget.authService.readAccessToken,
        showAdminQueue: widget.user.role == UserRole.admin,
      ),
    ),
    _AppNavigationItem(
      label: 'Complaints',
      icon: Icons.feedback_outlined,
      selectedIcon: Icons.feedback_rounded,
      page: ComplaintManagementScreen(
        authService: widget.authService,
        user: widget.user,
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bool wide = MediaQuery.sizeOf(context).width >= 760;
    final List<_AppNavigationItem> items = _items;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Image.asset(
              'assets/icons/visora_logo.png',
              width: 32,
              height: 32,
              errorBuilder: (_, _, _) => Icon(
                Icons.verified_user_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 9),
            const Text('Visora'),
          ],
        ),
        actions: <Widget>[
          if (wide)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      widget.user.name,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      widget.user.role.displayName,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Account options',
            onSelected: _onMenuSelected,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              if (!wide)
                PopupMenuItem<String>(
                  enabled: false,
                  child: Text(
                    '${widget.user.name} · ${widget.user.role.displayName}',
                  ),
                ),
              const PopupMenuItem<String>(
                value: 'logo',
                child: ListTile(
                  leading: Icon(Icons.image_outlined),
                  title: Text('Logo preview'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem<String>(
                value: 'sign-out',
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Sign out'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: <Widget>[
          if (wide) ...<Widget>[
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _selectDestination,
              labelType: NavigationRailLabelType.all,
              destinations: items
                  .map(
                    (_AppNavigationItem item) => NavigationRailDestination(
                      icon: _navigationIcon(item, item.icon),
                      selectedIcon: _navigationIcon(item, item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(growable: false),
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: items
                  .map((_AppNavigationItem item) => item.page)
                  .toList(growable: false),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              selectedIndex: _selectedIndex,
              onDestinationSelected: _selectDestination,
              destinations: items
                  .map(
                    (_AppNavigationItem item) => NavigationDestination(
                      icon: _navigationIcon(item, item.icon),
                      selectedIcon: _navigationIcon(item, item.selectedIcon),
                      label: item.label,
                    ),
                  )
                  .toList(growable: false),
            ),
    );
  }

  void _selectDestination(int index) {
    final List<_AppNavigationItem> items = _items;
    setState(() => _selectedIndex = index);
    if (items[index].showUnreadBadge) {
      final NotificationsScreenState? screen = _notificationsKey.currentState;
      if (screen != null) unawaited(screen.refresh());
    }
  }

  Widget _navigationIcon(_AppNavigationItem item, IconData icon) {
    final Widget child = Icon(icon);
    if (!item.showUnreadBadge) return child;
    if (_unreadNotificationCount > 0) {
      final String label = _unreadNotificationCount > 99
          ? '99+'
          : '$_unreadNotificationCount';
      return Tooltip(
        message: '$_unreadNotificationCount unread notifications',
        child: Badge(label: Text(label), child: child),
      );
    }
    if (_notificationCountError != null) {
      return Tooltip(
        message: 'Notification count unavailable: $_notificationCountError',
        child: Badge(
          smallSize: 8,
          backgroundColor: Theme.of(context).colorScheme.error,
          child: child,
        ),
      );
    }
    return child;
  }

  Future<void> _loadUnreadNotificationCount() async {
    try {
      final int count = await _notificationService.loadUnreadCount();
      _onUnreadCountChanged(count);
    } on VisoraApiException catch (error) {
      if (mounted) {
        setState(() => _notificationCountError = error.message);
      }
    } on AuthServiceException catch (error) {
      if (mounted) {
        setState(() => _notificationCountError = error.message);
      }
    }
  }

  void _onUnreadCountChanged(int count) {
    if (!mounted) return;
    setState(() {
      _unreadNotificationCount = count;
      _notificationCountError = null;
    });
  }

  Future<void> _onMenuSelected(String value) async {
    if (value == 'logo') {
      await Navigator.of(context).pushNamed('/logo-preview');
      return;
    }
    if (value == 'sign-out') {
      try {
        await widget.authService.signOut();
      } on AuthServiceException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _AppNavigationItem {
  const _AppNavigationItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
    this.showUnreadBadge = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
  final bool showUnreadBadge;
}
