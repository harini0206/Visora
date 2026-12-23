import 'package:material_ui/material_ui.dart';

import '../models/auth_user.dart';
import '../services/auth_service.dart';
import 'dashboard_screen.dart';
import 'help_and_support_screen.dart';
import 'visitor_pre_registration_screen.dart';
import 'visitor_qr_scanner_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.authService, required this.user});

  final AuthService authService;
  final AuthUser user;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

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
              onDestinationSelected: (int index) {
                setState(() => _selectedIndex = index);
              },
              labelType: NavigationRailLabelType.all,
              destinations: items
                  .map(
                    (_AppNavigationItem item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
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
              selectedIndex: _selectedIndex,
              onDestinationSelected: (int index) {
                setState(() => _selectedIndex = index);
              },
              destinations: items
                  .map(
                    (_AppNavigationItem item) => NavigationDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: item.label,
                    ),
                  )
                  .toList(growable: false),
            ),
    );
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
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}
