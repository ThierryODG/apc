import 'package:flutter/material.dart';

import '../../accounting/presentation/accounting_dashboard_screen.dart';
import '../../accounting/presentation/cash_flows_screen.dart';
import '../../accounting/presentation/daily_register_screen.dart';
import '../../accounting/presentation/expenses_screen.dart';
import '../../accounting/presentation/receivables_screen.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/state/auth_state.dart';
import 'company_settings_screen.dart';
import 'catalog_screen.dart';
import 'dashboard_screen.dart';
import 'fiscal_years_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';
import 'users_screen.dart';
import '../../secretary/presentation/customers_screen.dart';
import '../../production/presentation/production_workspace_screen.dart';
import '../../communications/presentation/communications_entry_button.dart';
import 'admin_production_monitor_screen.dart';
import 'admin_sales_screen.dart';
import 'settings_access_gate.dart';

class AdminWorkspaceScreen extends StatefulWidget {
  const AdminWorkspaceScreen({super.key});

  @override
  State<AdminWorkspaceScreen> createState() => _AdminWorkspaceScreenState();
}

class _AdminWorkspaceScreenState extends State<AdminWorkspaceScreen> {
  String _section = 'dashboard';
  int _contentVersion = 0;
  bool _moreModulesExpanded = false;

  static const _sections = <_AdminSection>[
    _AdminSection('dashboard', 'Tableau de bord', Icons.dashboard_outlined),
    _AdminSection('users', 'Utilisateurs', Icons.manage_accounts_outlined),
    _AdminSection('documents', 'Ventes', Icons.receipt_long_outlined),
    _AdminSection('reports', 'Rapports', Icons.bar_chart_outlined),
  ];

  static const _moreSections = <_AdminSection>[
    _AdminSection('catalog', 'Catalogue', Icons.inventory_2_outlined),
    _AdminSection('stock', 'Stocks', Icons.layers_outlined),
    _AdminSection('customers', 'Clients', Icons.people_outline),
    _AdminSection(
      'production',
      'Production / Atelier',
      Icons.precision_manufacturing_outlined,
    ),
    _AdminSection(
      'accounting-dashboard',
      'Comptabilité',
      Icons.account_balance_outlined,
    ),
    _AdminSection('cash-flows', 'Journal trésorerie', Icons.wallet_outlined),
    _AdminSection('expenses', 'Dépenses', Icons.payments_outlined),
    _AdminSection('receivables', 'Créances', Icons.pending_actions_outlined),
    _AdminSection('daily-register', 'Clôture de caisse', Icons.lock_clock),
    _AdminSection('company', 'Entreprise', Icons.business_outlined),
    _AdminSection(
      'fiscal-years',
      'Exercices fiscaux',
      Icons.calendar_month_outlined,
    ),
    _AdminSection('settings', 'Paramètres', Icons.settings_outlined),
  ];

  static const _dashboardModuleIds = <String>{
    'catalog',
    'stock',
    'customers',
    'accounting-dashboard',
  };

  static const _dashboardModules = <_AdminSection>[
    _AdminSection('catalog', 'Catalogue', Icons.inventory_2_outlined),
    _AdminSection('stock', 'Stocks', Icons.layers_outlined),
    _AdminSection('customers', 'Clients', Icons.people_outline),
    _AdminSection(
      'accounting-dashboard',
      'Comptabilité',
      Icons.account_balance_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    final sections = _availableSections;
    if (sections.isNotEmpty &&
        !sections.any((section) => section.id == _section)) {
      _section = sections.first.id;
    }
  }

  bool _canOpen(_AdminSection section) {
    final auth = AuthState();
    if (section.id == 'users') return auth.isAdmin;
    if (section.id == 'settings') return auth.currentUser != null;
    final module = switch (section.id) {
      'dashboard' => 'dashboard',
      'documents' => 'sales',
      'reports' => 'reports',
      'catalog' => 'catalog',
      'stock' => 'stock',
      'customers' => 'customers',
      'production' => 'production',
      'accounting-dashboard' ||
      'cash-flows' ||
      'expenses' ||
      'receivables' ||
      'daily-register' => 'accounting',
      'company' => 'company',
      'fiscal-years' => 'fiscal_years',
      'settings' => 'settings',
      _ => '',
    };
    return auth.hasPermission(module, 'view');
  }

  List<_AdminSection> get _availableSections =>
      [..._sections, ..._moreSections].where(_canOpen).toList();

  List<_AdminSection> get _topbarSections {
    if (AuthState().currentUser?.role == 'production') {
      return _moreSections
          .where(
            (section) =>
                (section.id == 'production' || section.id == 'settings') &&
                _canOpen(section),
          )
          .toList();
    }
    return _sections.where(_canOpen).toList();
  }

  Future<void> _selectSection(String section) async {
    if (section == 'profile') {
      AuthState().lockSettings();
      setState(() {
        _section = section;
        _contentVersion++;
      });
      return;
    }
    if (!_availableSections.any((item) => item.id == section)) return;
    final auth = AuthState();
    if (section == 'settings' && !await SettingsAccessGate.request(context)) {
      return;
    }
    if (section != 'settings') auth.lockSettings();
    setState(() {
      _section = section;
      _contentVersion++;
    });
  }

  Widget _buildContent() {
    switch (_section) {
      case 'dashboard':
        return _buildDashboard();
      case 'users':
        return const UsersScreen();
      case 'documents':
        return const AdminSalesScreen();
      case 'catalog':
        return const CatalogScreen();
      case 'stock':
        return const StockScreen();
      case 'reports':
        return const ReportsScreen();
      case 'customers':
        return const CustomersScreen();
      case 'production':
        return AuthState().currentUser?.role == 'admin'
            ? const AdminProductionMonitorScreen()
            : const ProductionWorkspaceScreen();
      case 'accounting-dashboard':
        return const AccountingDashboardScreen();
      case 'cash-flows':
        return const CashFlowsScreen();
      case 'expenses':
        return const ExpensesScreen();
      case 'receivables':
        return const ReceivablesScreen();
      case 'daily-register':
        return const DailyRegisterScreen();
      case 'company':
        return const CompanySettingsScreen();
      case 'fiscal-years':
        return const FiscalYearsScreen();
      case 'settings':
        return const SettingsScreen();
      case 'profile':
        return const _AdminProfile();
      default:
        return const Center(
          child: Text('Aucun module ne vous a été attribué.'),
        );
    }
  }

  Widget _buildDashboard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final drawerWidth = constraints.maxWidth < 480
            ? constraints.maxWidth * 0.82
            : 280.0;
        final moduleActions = _dashboardModules
            .where(_canOpen)
            .map(
              (section) => IconButton(
                tooltip: section.label,
                onPressed: () => _selectSection(section.id),
                icon: Icon(section.icon, size: 25, color: AppColors.bleu),
              ),
            )
            .toList();
        final drawerSections = _moreSections
            .where(
              (section) =>
                  !_dashboardModuleIds.contains(section.id) &&
                  _canOpen(section),
            )
            .toList();
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: AdminDashboardScreen(
                moduleActions: moduleActions,
                moreModulesExpanded: _moreModulesExpanded,
                onToggleMoreModules: drawerSections.isEmpty
                    ? null
                    : () => setState(
                        () => _moreModulesExpanded = !_moreModulesExpanded,
                      ),
              ),
            ),
            if (_moreModulesExpanded)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _moreModulesExpanded = false),
                  child: const ColoredBox(color: Color(0x260B1F33)),
                ),
              ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              right: _moreModulesExpanded ? 0 : -drawerWidth,
              width: drawerWidth,
              child: _MoreModulesDrawer(
                sections: drawerSections,
                onClose: () => setState(() => _moreModulesExpanded = false),
                onSelect: (section) {
                  _selectSection(section);
                  setState(() => _moreModulesExpanded = false);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final workspace = Column(
              children: [
                _buildTopbar(theme),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: KeyedSubtree(
                      key: ValueKey('$_section-$_contentVersion'),
                      child: _buildContent(),
                    ),
                  ),
                ),
              ],
            );

            if (constraints.maxWidth < 1040) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: 1040,
                  height: constraints.maxHeight,
                  child: workspace,
                ),
              );
            }
            return workspace;
          },
        ),
      ),
    );
  }

  Widget _buildTopbar(ThemeData theme) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/brand/logo.png',
            width: 138,
            height: 38,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Icon(
              Icons.print_rounded,
              size: 28,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          for (final section in _topbarSections)
            _TopSectionButton(
              section: section,
              selected: section.id == _section,
              onPressed: () => _selectSection(section.id),
            ),
          const Spacer(),
          const CommunicationsEntryButton(),
          PopupMenuButton<void>(
            tooltip: 'Notifications',
            itemBuilder: (context) => const [
              PopupMenuItem<void>(
                enabled: false,
                child: Text('Aucune notification pour le moment'),
              ),
            ],
            icon: const Icon(Icons.notifications_none_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'Profil utilisateur',
            onSelected: (value) {
              if (value == 'profile') {
                _selectSection('profile');
              } else {
                AuthState().logout();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'profile', child: Text('Voir le profil')),
              PopupMenuItem(value: 'logout', child: Text('Se déconnecter')),
            ],
            child: Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.bleu,
                  child: Text(
                    _initial(AuthState().currentUser?.name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 130),
                  child: Text(
                    AuthState().currentUser?.name ?? 'Administrateur',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _initial(String? name) {
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? 'A' : trimmed[0].toUpperCase();
  }
}

class _AdminSection {
  const _AdminSection(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

class _TopSectionButton extends StatelessWidget {
  const _TopSectionButton({
    required this.section,
    required this.selected,
    required this.onPressed,
  });

  final _AdminSection section;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(section.icon, size: 22),
      label: Text(section.label, maxLines: 1),
      style: TextButton.styleFrom(
        foregroundColor: foreground,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

class _MoreModulesDrawer extends StatelessWidget {
  const _MoreModulesDrawer({
    required this.sections,
    required this.onSelect,
    required this.onClose,
  });

  final List<_AdminSection> sections;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 16,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.dividerColor),
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Autres modules',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fermer les autres modules',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final section in sections)
                  ListTile(
                    leading: Icon(
                      section.icon,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(section.label),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => onSelect(section.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminProfile extends StatelessWidget {
  const _AdminProfile();

  @override
  Widget build(BuildContext context) {
    final user = AuthState().currentUser;
    if (user == null) {
      return const Center(child: Text('Profil utilisateur indisponible.'));
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.bleu,
                  child: Text(
                    user.name.trim().isEmpty
                        ? 'A'
                        : user.name.trim()[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 22),
                  ),
                ),
                const SizedBox(height: 16),
                Text(user.name, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(user.roleName ?? 'Administrateur'),
                const Divider(height: 32),
                _ProfileRow(label: 'E-mail', value: user.email),
                _ProfileRow(label: 'Téléphone', value: user.phone ?? '—'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
