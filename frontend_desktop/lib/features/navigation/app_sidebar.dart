import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/state/auth_state.dart';

/// Élément de navigation dans la sidebar
class NavItem {
  final IconData icon;
  final String label;
  final String route;

  const NavItem({required this.icon, required this.label, required this.route});
}

/// Sidebar moderne repliable (dynamique : mode étendu 220px ou compact 72px)
class AppSidebar extends StatefulWidget {
  final String selectedRoute;
  final Function(String route) onRouteChanged;

  const AppSidebar({
    super.key,
    required this.selectedRoute,
    required this.onRouteChanged,
  });

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  bool _isCollapsed = false;

  List<NavItem> _itemsForRole(String role) {
    switch (role) {
      case 'secretary':
        return const [
          NavItem(
            icon: Icons.point_of_sale_rounded,
            label: 'Caisse (POS)',
            route: 'secretary.pos',
          ),
          NavItem(
            icon: Icons.receipt_long_rounded,
            label: 'Documents',
            route: 'secretary.orders',
          ),
          NavItem(
            icon: Icons.people_alt_rounded,
            label: 'Clients',
            route: 'secretary.customers',
          ),
        ];
      case 'accounting':
        return const [
          NavItem(
            icon: Icons.analytics_outlined,
            label: 'Tableau de bord',
            route: 'accounting.dashboard',
          ),
          NavItem(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Journal Trésorerie',
            route: 'accounting.cashflows',
          ),
          NavItem(
            icon: Icons.inventory_2_outlined,
            label: 'Consommables & Stocks',
            route: 'accounting.expenses',
          ),
          NavItem(
            icon: Icons.pending_actions_rounded,
            label: 'Créances clients',
            route: 'accounting.receivables',
          ),
          NavItem(
            icon: Icons.lock_clock_rounded,
            label: 'Clôture de caisse (Z)',
            route: 'accounting.daily_register',
          ),
        ];
      case 'admin':
        return const [
          NavItem(
            icon: Icons.dashboard_outlined,
            label: 'Tableau de bord',
            route: 'admin.dashboard',
          ),
          NavItem(
            icon: Icons.receipt_long_rounded,
            label: 'Documents',
            route: 'admin.documents',
          ),
          NavItem(
            icon: Icons.inventory_2_outlined,
            label: 'Produits',
            route: 'admin.products',
          ),
          NavItem(
            icon: Icons.layers_outlined,
            label: 'Stock',
            route: 'admin.stock',
          ),
          NavItem(
            icon: Icons.bar_chart_outlined,
            label: 'Rapports',
            route: 'admin.reporting',
          ),
          NavItem(
            icon: Icons.people_outline,
            label: 'Clients',
            route: 'admin.customers',
          ),
          NavItem(
            icon: Icons.shield_outlined,
            label: 'Utilisateurs',
            route: 'admin.users',
          ),
          NavItem(
            icon: Icons.settings_outlined,
            label: 'Paramètres',
            route: 'admin.settings',
          ),
        ];
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthState();
    final role = auth.currentUser?.role ?? 'secretary';
    final items = _itemsForRole(role);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeInOut,
      width: _isCollapsed ? 72 : 230,
      decoration: const BoxDecoration(
        color: AppColors.bleu,
        border: Border(right: BorderSide(color: Color(0x1AFFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0x1AFFFFFF))),
            ),
            child: Align(
              alignment: _isCollapsed ? Alignment.center : Alignment.centerLeft,
              child: Image.asset(
                'assets/logoneg.png',
                width: _isCollapsed ? 40 : 140,
                height: 34,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.print_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              children: items
                  .map(
                    (item) => _NavTile(
                      item: item,
                      isCollapsed: _isCollapsed,
                      isSelected: widget.selectedRoute == item.route,
                      onTap: () => widget.onRouteChanged(item.route),
                    ),
                  )
                  .toList(),
            ),
          ),

          Container(
            height: 44,
            alignment: _isCollapsed ? Alignment.center : Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0x1AFFFFFF))),
            ),
            child: IconButton(
              tooltip: _isCollapsed ? 'Déplier le menu' : 'Replier le menu',
              onPressed: () => setState(() => _isCollapsed = !_isCollapsed),
              icon: Icon(
                _isCollapsed ? Icons.chevron_right : Icons.chevron_left,
                color: const Color(0xFFB8C9DC),
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  final NavItem item;
  final bool isCollapsed;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavTile({
    required this.item,
    required this.isCollapsed,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = isSelected;
    return Tooltip(
      message: isCollapsed ? item.label : '',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 40,
          padding: EdgeInsets.only(left: isCollapsed ? 0 : 12, right: 6),
          decoration: BoxDecoration(
            color: active
                ? AppColors.orange.withOpacity(0.15)
                : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: active ? AppColors.orange : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: isCollapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                item.icon,
                size: 16,
                color: active ? Colors.white : const Color(0xFFB8C9DC),
              ),
              if (!isCollapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      color: active ? Colors.white : const Color(0xFFB8C9DC),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
