import 'package:flutter/material.dart';

import '../../models/account.dart';
import '../../services/auth_service.dart';
import '../../services/household_service.dart';
import '../../widgets/common.dart';
import '../auth/password_screen.dart';
import '../finance/finance_screen.dart';
import '../management/management_screen.dart';
import '../resident/resident_dashboard.dart';
import 'manager_dashboard.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.account,
    required this.service,
    required this.auth,
    required this.onLogout,
    required this.onAccountChanged,
    required this.onTheme,
  });
  final Account account;
  final HouseholdService service;
  final AuthService auth;
  final Future<void> Function() onLogout;
  final ValueChanged<Account> onAccountChanged;
  final VoidCallback onTheme;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  String page = 'Dashboard';
  bool signingOut = false;
  List<(String, IconData)> get menus => [
    ('Dashboard', Icons.dashboard_outlined),
    if (widget.account.canManage) ...[
      ('Houses', Icons.home_work_outlined),
      ('Rooms', Icons.meeting_room_outlined),
      ('Residents', Icons.groups_outlined),
      if (widget.account.canManageFinance) ...[
        ('Deposits', Icons.account_balance_wallet_outlined),
        ('Expenses', Icons.payments_outlined),
        ('Meals', Icons.restaurant_outlined),
      ],
    ] else ...[
      ('Deposits', Icons.account_balance_wallet_outlined),
      ('Meals', Icons.restaurant_outlined),
      ('Statement', Icons.receipt_long_outlined),
    ],
    ('Profile', Icons.person_outline),
  ];
  List<(String, IconData)> get primaryMenus => widget.account.canManageFinance
      ? [
          ('Dashboard', Icons.dashboard_outlined),
          ('Deposits', Icons.account_balance_wallet_outlined),
          ('Expenses', Icons.payments_outlined),
          ('Meals', Icons.restaurant_outlined),
          ('Profile', Icons.person_outline),
        ]
      : widget.account.canManage
      ? menus
      : menus;
  void go(String destination) {
    if (menus.any((x) => x.$1 == destination))
      setState(() => page = destination);
  }

  Future<void> signOut() async {
    setState(() => signingOut = true);
    try {
      await widget.onLogout();
    } catch (e) {
      if (mounted) notify(context, '$e');
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  void changePassword() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (c) => PasswordScreen(
        service: widget.auth,
        onChanged: (a) {
          widget.onAccountChanged(a);
          Navigator.pop(c);
        },
      ),
    ),
  );
  Widget screen() {
    if (!widget.account.canManage)
      return ResidentDashboard(
        key: ValueKey(page),
        service: widget.service,
        section: page,
      );
    switch (page) {
      case 'Dashboard':
        return ManagerDashboard(
          account: widget.account,
          service: widget.service,
          navigate: go,
        );
      case 'Houses':
      case 'Rooms':
      case 'Residents':
        return ManagementScreen(
          key: ValueKey(page),
          service: widget.service,
          account: widget.account,
          resource: page.toLowerCase(),
        );
      case 'Deposits':
      case 'Expenses':
      case 'Meals':
        return FinanceScreen(
          key: ValueKey(page),
          service: widget.service,
          resource: page.toLowerCase(),
        );
      default:
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const CircleAvatar(radius: 40, child: Icon(Icons.person, size: 40)),
            const SizedBox(height: 16),
            Center(
              child: Text(
                widget.account.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            Center(child: Text(widget.account.roleLabel)),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                title: const Text('Account ID'),
                trailing: Text('${widget.account.id}'),
              ),
            ),
            const Text(
              'Phone and email are not returned by the current manager authentication API.',
            ),
            FilledButton.tonalIcon(
              onPressed: changePassword,
              icon: const Icon(Icons.lock_reset),
              label: const Text('Change password'),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(page, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(
            'BashaHishab · ${widget.account.roleLabel}',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Toggle theme',
          onPressed: widget.onTheme,
          icon: const Icon(Icons.contrast),
        ),
        IconButton(
          tooltip: 'Change password',
          onPressed: changePassword,
          icon: const Icon(Icons.lock_outline),
        ),
      ],
    ),
    drawer: Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.home_work)),
              title: Text(widget.account.name),
              subtitle: Text(widget.account.roleLabel),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  for (final item in menus)
                    ListTile(
                      selected: page == item.$1,
                      leading: Icon(item.$2),
                      title: Text(item.$1),
                      onTap: () {
                        Navigator.pop(context);
                        go(item.$1);
                      },
                    ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(signingOut ? 'Signing out…' : 'Sign out'),
              enabled: !signingOut,
              onTap: signOut,
            ),
          ],
        ),
      ),
    ),
    body: SafeArea(child: screen()),
    bottomNavigationBar: NavigationBar(
      height: 70,
      selectedIndex: primaryMenus.indexWhere((m) => m.$1 == page) >= 0
          ? primaryMenus.indexWhere((m) => m.$1 == page)
          : 0,
      onDestinationSelected: (i) => go(primaryMenus[i].$1),
      destinations: primaryMenus
          .map(
            (m) => NavigationDestination(
              icon: Icon(m.$2),
              label: m.$1 == 'Dashboard' ? 'Home' : m.$1,
            ),
          )
          .toList(),
    ),
  );
}
