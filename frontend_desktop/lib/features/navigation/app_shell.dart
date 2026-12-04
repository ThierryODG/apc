import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/state/auth_state.dart';
import '../../core/state/app_preferences.dart';
import '../communications/data/local_communications_service.dart';
import 'app_sidebar.dart';
import '../secretary/presentation/secretary_workspace_screen.dart';
import '../secretary/presentation/orders_screen.dart';
import '../secretary/presentation/customers_screen.dart';
import '../secretary/presentation/inquiries_screen.dart';
import '../accounting/presentation/accounting_dashboard_screen.dart';
import '../accounting/presentation/cash_flows_screen.dart';
import '../accounting/presentation/expenses_screen.dart';
import '../accounting/presentation/receivables_screen.dart';
import '../accounting/presentation/daily_register_screen.dart';
import '../admin/presentation/admin_workspace_screen.dart';
import '../admin/presentation/reports_screen.dart';
import '../admin/presentation/dashboard_screen.dart';
import '../admin/presentation/stock_screen.dart';
import '../admin/presentation/company_settings_screen.dart';
import '../admin/presentation/fiscal_years_screen.dart';
import '../admin/presentation/users_screen.dart';
import '../admin/presentation/catalog_screen.dart';
import '../admin/presentation/settings_screen.dart';
import '../admin/presentation/settings_access_gate.dart';
import '../secretary/presentation/widgets/pos_topbar.dart';

/// Shell principal de l'application.
/// Compose : Sidebar (220px) | Zone principale (topbar + contenu routé)
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late String _currentRoute;
  final _communications = LocalCommunicationsService.instance;

  Future<void> _selectRoute(String route) async {
    if (route == 'admin.settings' &&
        !await SettingsAccessGate.request(context)) {
      return;
    }
    if (!mounted) return;
    if (route != 'admin.settings') AuthState().lockSettings();
    setState(() => _currentRoute = route);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppPreferences.localCommunicationsEnabled.addListener(
      _configureCommunications,
    );
    final role = AuthState().currentUser?.role ?? 'secretary';
    _currentRoute = _defaultRouteForRole(role);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppPreferences.localCommunicationsEnabled.removeListener(
      _configureCommunications,
    );
    unawaited(_communications.stopAutomaticConnection(resetSession: true));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      unawaited(_communications.stopAutomaticConnection(resetSession: true));
    } else if (state == AppLifecycleState.resumed &&
        AppPreferences.localCommunicationsEnabled.value &&
        _communications.sessionActivated) {
      unawaited(_configureCommunications());
    }
  }

  Future<void> _configureCommunications() async {
    final user = AuthState().currentUser;
    if (user == null) {
      await _communications.stopAutomaticConnection(resetSession: true);
      return;
    }
    if (!AppPreferences.localCommunicationsEnabled.value) {
      await _communications.stopAutomaticConnection();
      return;
    }
    if (!_communications.sessionActivated) {
      return;
    }
    try {
      await _communications.initialize(
        ChatIdentity(id: user.id, name: user.name, role: user.role),
      );
      await _communications.startAutomaticConnection();
    } on Object catch (error, stackTrace) {
      debugPrint('Impossible de démarrer la communication locale : $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  String _defaultRouteForRole(String role) {
    switch (role) {
      case 'accounting':
        return 'accounting.dashboard';
      case 'admin':
        return 'admin.dashboard';
      default:
        return 'secretary.pos';
    }
  }

  Widget _buildContent() {
    switch (_currentRoute) {
      // ── Secrétariat ──────────────────────────────────────────
      case 'secretary.pos':
        return const SecretaryWorkspaceScreen();
      case 'secretary.orders':
        return const OrdersScreen();
      case 'secretary.customers':
        return const CustomersScreen();
      case 'secretary.inquiries':
        return const InquiriesScreen();

      // ── Comptabilité ─────────────────────────────────────────
      case 'accounting.dashboard':
        return const AccountingDashboardScreen();
      case 'accounting.cashflows':
        return const CashFlowsScreen();
      case 'accounting.expenses':
        return const ExpensesScreen();
      case 'accounting.receivables':
        return const ReceivablesScreen();
      case 'accounting.daily_register':
        return const DailyRegisterScreen();

      // ── Admin ────────────────────────────────────────────────
      case 'admin.dashboard':
        return const AdminDashboardScreen();
      case 'admin.documents':
        return const OrdersScreen();
      case 'admin.products':
        return const CatalogScreen();
      case 'admin.stock':
        return const StockScreen();
      case 'admin.reporting':
        return const ReportsScreen();
      case 'admin.customers':
        return const CustomersScreen();
      case 'admin.company':
        return const CompanySettingsScreen();
      case 'admin.fiscal_years':
        return const FiscalYearsScreen();
      case 'admin.users':
        return const UsersScreen();
      case 'admin.catalog':
        return const CatalogScreen();
      case 'admin.settings':
        return const SettingsScreen();

      default:
        return const Center(child: Text('Page introuvable.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = AuthState().currentUser?.role;
    if (role == 'admin' ||
        (role != null && role != 'secretary' && role != 'accounting')) {
      return const AdminWorkspaceScreen();
    }

    if (role == 'secretary') {
      return const SecretaryWorkspaceScreen();
    }

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final content = Row(
            children: [
              AppSidebar(
                selectedRoute: _currentRoute,
                onRouteChanged: _selectRoute,
              ),
              Expanded(
                child: Column(
                  children: [
                    const PosTopbar(),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) =>
                            SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0.08, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                        child: KeyedSubtree(
                          key: ValueKey(_currentRoute),
                          child: _buildContent(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          // Si la fenêtre est réduite en-dessous de 1080px de large, on offre un défilement horizontal fluide
          // évitant tout overflow jaune/noir désagréable
          if (constraints.maxWidth < 1080) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: 1080,
                height: constraints.maxHeight,
                child: content,
              ),
            );
          }

          return content;
        },
      ),
    );
  }
}
