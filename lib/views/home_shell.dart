import '../models/api_exception.dart';
import '../theme/app_theme.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/gyj_controller.dart';
import 'pages/admin_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/downtime_page.dart';
import 'pages/hours_page.dart';
import 'pages/machines_page.dart';
import 'pages/maintenance_page.dart';
import 'pages/more_page.dart';
import 'pages/parts_page.dart';
import 'pages/works_page.dart';
import 'pages/workflow_requests_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.store,
    required this.userName,
    required this.userRole,
    required this.onLogout,
    required this.onThemeChanged,
  });
  final GyjController store;
  final String userName;
  final String userRole;
  final Future<void> Function() onLogout;
  final VoidCallback onThemeChanged;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  bool _signingOut = false;
  Timer? _requestRefreshTimer;

  @override
  void initState() {
    super.initState();
    _requestRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && widget.store.currentUser != null) {
        widget.store.refresh().catchError((_) {});
      }
    });
  }

  @override
  void dispose() {
    _requestRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    setState(() => _signingOut = true);
    try {
      await widget.onLogout();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo cerrar la sesión. ${formatApiError(error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  void _openPage(String key) {
    if (!widget.store.canOpenModule(key)) return;
    final Widget page = switch (key) {
      'works' => WorksPage(store: widget.store),
      'machines' => MachinesPage(store: widget.store),
      'hours' => HoursPage(store: widget.store),
      'maintenance' => MaintenancePage(store: widget.store),
      'downtimes' => DowntimePage(store: widget.store),
      'parts' => PartsPage(store: widget.store),
      'admin' => AdminPage(store: widget.store),
      'workflowRequests' => WorkflowRequestsPage(store: widget.store),
      _ => const SizedBox.shrink(),
    };
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: RouteSettings(name: '/$key'),
        builder: (_) => page,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final operator = widget.store.isOperator;
    final admin = widget.store.canManageUsers;
    final titles = [
      'GyJ Jardines',
      operator ? 'Mis obras' : 'Obras',
      operator
          ? 'Horas de uso'
          : admin
          ? 'Administración'
          : 'Máquinas',
      'Más opciones',
    ];
    final screens = [
      DashboardPage(
        store: widget.store,
        userName: widget.userName,
        userRole: widget.userRole,
        onOpen: _openPage,
      ),
      WorksPage(store: widget.store, embedded: true),
      if (operator)
        HoursPage(store: widget.store, embedded: true)
      else if (admin)
        AdminPage(store: widget.store, embedded: true)
      else
        MachinesPage(store: widget.store, embedded: true),
      MorePage(store: widget.store, onOpen: _openPage),
    ];
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) => AppBar(
            leading: _selectedIndex == 0
                ? null
                : BackButton(
                    onPressed: () => setState(() => _selectedIndex = 0),
                  ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titles[_selectedIndex],
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (_selectedIndex == 0)
                  Text(
                    'GyJ Jardines S.A.C. · ${widget.userName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: Colors.white70),
                  ),
              ],
            ),
            actions: [
              if (widget.store.pendingWorkflowRequests > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Center(
                    child: Badge(
                      label: Text('${widget.store.pendingWorkflowRequests}'),
                      child: const Icon(Icons.notifications_active_outlined),
                    ),
                  ),
                ),
              ThemeToggle(onPressed: widget.onThemeChanged),
              IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: _signingOut ? null : _logout,
                icon: const Icon(Icons.logout_rounded),
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: IndexedStack(
            sizing: StackFit.expand,
            index: _selectedIndex,
            children: screens,
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (value) =>
            setState(() => _selectedIndex = value),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: const Icon(Icons.work_outline),
            selectedIcon: const Icon(Icons.work),
            label: operator ? 'Mis obras' : 'Obras',
          ),
          if (operator)
            const NavigationDestination(
              icon: Icon(Icons.timer_outlined),
              label: 'Horas',
            )
          else if (admin)
            const NavigationDestination(
              icon: Icon(Icons.manage_accounts_outlined),
              label: 'Gestión',
            )
          else
            const NavigationDestination(
              icon: Icon(Icons.precision_manufacturing_outlined),
              selectedIcon: Icon(Icons.precision_manufacturing),
              label: 'Máquinas',
            ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            selectedIcon: Icon(Icons.grid_view),
            label: 'Más',
          ),
        ],
      ),
    );
  }
}
