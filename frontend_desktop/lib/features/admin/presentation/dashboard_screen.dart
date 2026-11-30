import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    this.moduleActions = const [],
    this.moreModulesExpanded = false,
    this.onToggleMoreModules,
  });

  final List<Widget> moduleActions;
  final bool moreModulesExpanded;
  final VoidCallback? onToggleMoreModules;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  final PageController _overviewController = PageController();
  final PageController _indicatorsController = PageController();
  int _overviewPage = 0;
  int _indicatorsPage = 0;
  int _ordersPage = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _overviewController.dispose();
    _indicatorsController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _ordersPage = 0;
    });
    try {
      final response = await ApiClient().get(ApiEndpoints.adminDashboard);
      if (!mounted) return;
      setState(() {
        _data = response;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  String _formatAmount(dynamic value) {
    final amount = (double.tryParse('$value') ?? 0).round();
    final grouped = amount.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ' ',
    );
    return '$grouped F';
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFE9EAEC),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: widget.moduleActions),
                ),
              ),
              IconButton(
                tooltip: widget.moreModulesExpanded
                    ? 'Fermer les autres modules'
                    : 'Ouvrir les autres modules',
                onPressed: widget.onToggleMoreModules,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  widget.moreModulesExpanded
                      ? Icons.view_sidebar
                      : Icons.view_sidebar_outlined,
                  size: 23,
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : _load,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh, size: 21),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.rouge),
                  ),
                )
              : _buildDashboard(),
        ),
      ],
    );
  }

  Widget _buildDashboard() {
    final metrics = _data['metrics'] is Map
        ? Map<String, dynamic>.from(_data['metrics'])
        : <String, dynamic>{};
    final stock = _data['stock'] is Map
        ? Map<String, dynamic>.from(_data['stock'])
        : <String, dynamic>{};
    final users = _data['users_distribution'] is Map
        ? Map<String, dynamic>.from(_data['users_distribution'])
        : <String, dynamic>{};
    final monthly = _data['monthly_sales'] is Map
        ? Map<String, dynamic>.from(_data['monthly_sales'])
        : <String, dynamic>{};
    final topMonth = monthly['top_month'] is Map
        ? Map<String, dynamic>.from(monthly['top_month'])
        : <String, dynamic>{};
    final months = (monthly['months'] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final fiscalYear = _data['fiscal_year'] is Map
        ? Map<String, dynamic>.from(_data['fiscal_year'])
        : <String, dynamic>{};
    final recentOrders = _data['recent_orders'] as List? ?? const [];
    final notTracked = _data['not_tracked'] as List? ?? const [];

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth - 28;
        final gap = 14.0;
        final mainWidth = (contentWidth - gap) * 0.75;
        final indicatorsWidth = contentWidth - gap - mainWidth;
        final metricWidth = (mainWidth - 3 * 8) / 4;
        final firstOrderIndex = _ordersPage * 5;
        final visibleOrders = recentOrders
            .skip(firstOrderIndex)
            .take(5)
            .toList();
        final orderPageCount = (recentOrders.length + 4) ~/ 5;
        final visibleOrderEnd = (firstOrderIndex + visibleOrders.length);

        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: mainWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (fiscalYear.isEmpty) ...[
                      const _InfoBanner(
                        message: 'Aucun exercice actif : les indicateurs financiers sont à zéro. Activez un exercice pour consulter une période fiable.',
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _MetricCard(
                          width: metricWidth,
                          title: 'Chiffre d’affaires',
                          value: _formatAmount(metrics['total_turnover']),
                          caption: 'Ventes confirmées, hors annulations',
                          icon: Icons.trending_up,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Encaissements nets',
                          value: _formatAmount(metrics['total_collected']),
                          caption:
                              'Paiements enregistrés, remboursements déduits',
                          icon: Icons.payments_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Créances clients',
                          value: _formatAmount(metrics['total_due']),
                          caption:
                              '${metrics['unpaid_orders'] ?? 0} vente(s) avec solde',
                          icon: Icons.request_quote_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Dépenses enregistrées',
                          value: _formatAmount(metrics['total_expenses']),
                          caption: 'Dépenses de l’exercice actif',
                          icon: Icons.receipt_long_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Solde indicatif',
                          value: _formatAmount(metrics['cash_result']),
                          caption: 'Encaissements nets moins dépenses',
                          icon: Icons.account_balance_wallet_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Commandes en cours',
                          value: '${metrics['orders_in_progress'] ?? 0}',
                          caption:
                              '${metrics['orders_to_deliver'] ?? 0} prête(s) à livrer',
                          icon: Icons.precision_manufacturing_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Valeur du stock suivi',
                          value: _formatAmount(stock['stock_value']),
                          caption:
                              '${stock['tracked_products'] ?? 0} produit(s) suivis',
                          icon: Icons.inventory_2_outlined,
                        ),
                        _MetricCard(
                          width: metricWidth,
                          title: 'Clients actifs',
                          value: '${metrics['total_customers'] ?? 0}',
                          caption:
                              'Comptes utilisateurs actifs : ${users['total'] ?? 0}',
                          icon: Icons.groups_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _overviewTab(
                          label:
                              'Évolution des ventes · exercice ${monthly['year'] ?? ''}',
                          selected: _overviewPage == 0,
                          onTap: () => _overviewController.animateToPage(
                            0,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _overviewTab(
                          label: 'Commandes récentes',
                          selected: _overviewPage == 1,
                          onTap: () => _overviewController.animateToPage(
                            1,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: PageView(
                        controller: _overviewController,
                        onPageChanged: (page) =>
                            setState(() => _overviewPage = page),
                        children: [
                          LayoutBuilder(
                            builder: (context, pageConstraints) {
                              final summaryWidth =
                                  pageConstraints.maxWidth < 620
                                  ? pageConstraints.maxWidth * 0.34
                                  : 210.0;
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _MonthlyChart(
                                      months: months,
                                      topMonth: topMonth,
                                      height: pageConstraints.maxHeight,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: summaryWidth,
                                    height: pageConstraints.maxHeight,
                                    child: _SalesSummary(
                                      monthly: monthly,
                                      topMonth: topMonth,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          Column(
                            children: [
                              Expanded(
                                child: _RecentOrders(
                                  orders: visibleOrders,
                                  formatAmount: _formatAmount,
                                  formatDate: _formatDate,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    visibleOrders.isEmpty
                                        ? '0 commande'
                                        : '${firstOrderIndex + 1}–$visibleOrderEnd sur ${recentOrders.length}',
                                    style: const TextStyle(
                                      color: AppColors.gris,
                                      fontSize: 11,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Page précédente',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: _ordersPage > 0
                                        ? () => setState(() => _ordersPage--)
                                        : null,
                                    icon: const Icon(
                                      Icons.chevron_left,
                                      size: 20,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Page suivante',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: _ordersPage + 1 < orderPageCount
                                        ? () => setState(() => _ordersPage++)
                                        : null,
                                    icon: const Icon(
                                      Icons.chevron_right,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: gap),
              SizedBox(
                width: indicatorsWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Indicateurs opérationnels',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.bleu,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${_indicatorsPage + 1}/2',
                          style: const TextStyle(
                            color: AppColors.gris,
                            fontSize: 10,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Afficher les autres indicateurs',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _indicatorsController.animateToPage(
                            _indicatorsPage == 0 ? 1 : 0,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                          ),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: PageView(
                        controller: _indicatorsController,
                        onPageChanged: (page) =>
                            setState(() => _indicatorsPage = page),
                        children: [
                          Column(
                            children: [
                              Expanded(
                                child: _ReportTable(
                                  title: 'Produits les plus vendus',
                                  rows:
                                      _data['top_products'] as List? ??
                                      const [],
                                  nameKey: 'designation',
                                  valueKey: 'total_sales',
                                  formatAmount: _formatAmount,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Expanded(
                                child: _ReportTable(
                                  title: 'Ventes par catégorie',
                                  rows:
                                      _data['top_product_groups'] as List? ??
                                      const [],
                                  nameKey: 'name',
                                  valueKey: 'total_sales',
                                  formatAmount: _formatAmount,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              Expanded(
                                child: _ReportTable(
                                  title: 'Meilleurs clients',
                                  rows:
                                      _data['top_customers'] as List? ??
                                      const [],
                                  nameKey: 'name',
                                  valueKey: 'total_sales',
                                  formatAmount: _formatAmount,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Expanded(
                                child: _CoverageNotice(
                                  zeroStockProducts:
                                      stock['zero_stock_products'] ?? 0,
                                  notTracked: notTracked,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _overviewTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: selected ? AppColors.bleu : AppColors.blanc,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: selected ? AppColors.bleu : AppColors.bord),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: SizedBox(
            height: 38,
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.bleu,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.width,
    required this.title,
    required this.value,
    required this.caption,
    required this.icon,
  });

  final double width;
  final String title;
  final String value;
  final String caption;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    constraints: const BoxConstraints(minHeight: 108),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.blanc,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: AppColors.bleu),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.gris,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              color: AppColors.bleu,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          caption,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.gris, fontSize: 9),
        ),
      ],
    ),
  );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF7ED),
      border: Border.all(color: const Color(0xFFF2C58A)),
    ),
    child: Text(
      message,
      style: const TextStyle(color: Color(0xFF8A4B08), fontSize: 11),
    ),
  );
}

class _RecentOrders extends StatelessWidget {
  const _RecentOrders({
    required this.orders,
    required this.formatAmount,
    required this.formatDate,
  });

  final List<dynamic> orders;
  final String Function(dynamic) formatAmount;
  final String Function(dynamic) formatDate;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.blanc,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      children: [
        _orderHeader(),
        if (orders.isEmpty)
          const Expanded(
            child: Center(
              child: Text(
                'Aucune commande sur cet exercice.',
                style: TextStyle(color: AppColors.gris, fontSize: 11),
              ),
            ),
          )
        else
          for (final rawOrder in orders)
            _orderRow(Map<String, dynamic>.from(rawOrder as Map)),
      ],
    ),
  );

  Widget _orderHeader() => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: const BoxDecoration(
      color: Color(0xFFF8FAFC),
      border: Border(bottom: BorderSide(color: AppColors.bord)),
    ),
    child: const Row(
      children: [
        Expanded(flex: 2, child: Text('N°', style: _orderHeaderStyle)),
        Expanded(flex: 3, child: Text('Client', style: _orderHeaderStyle)),
        Expanded(flex: 2, child: Text('Date', style: _orderHeaderStyle)),
        Expanded(flex: 2, child: Text('Statut', style: _orderHeaderStyle)),
        Expanded(
          flex: 2,
          child: Text(
            'Montant',
            textAlign: TextAlign.end,
            style: _orderHeaderStyle,
          ),
        ),
      ],
    ),
  );

  Widget _orderRow(Map<String, dynamic> order) {
    final customer = order['customer'] as Map?;
    final status = switch (order['status']) {
      'draft' => 'En attente',
      'confirmed' => 'Confirmée',
      'in_production' => 'En production',
      'ready' => 'Prête à livrer',
      'delivered' => 'Livrée',
      _ => '${order['status'] ?? '—'}',
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.bord)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              '${order['order_number'] ?? '—'}',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '${customer?['name'] ?? 'Comptoir'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatDate(order['order_date']),
              style: const TextStyle(fontSize: 10),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(status, style: const TextStyle(fontSize: 10)),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatAmount(order['total_amount']),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

const _orderHeaderStyle = TextStyle(
  color: AppColors.gris,
  fontSize: 10,
  fontWeight: FontWeight.w700,
);

class _CoverageNotice extends StatelessWidget {
  const _CoverageNotice({
    required this.zeroStockProducts,
    required this.notTracked,
  });

  final dynamic zeroStockProducts;
  final List<dynamic> notTracked;

  static const _labels = {
    'supplier_debts': 'Dettes fournisseurs',
    'attendance_and_absences': 'Retards et absences',
    'machine_incidents': 'Incidents machines',
    'customer_complaints': 'Réclamations clients',
    'stock_variance': 'Écarts d’inventaire',
  };

  @override
  Widget build(BuildContext context) {
    final uncovered = notTracked
        .map((item) => _labels[item.toString()])
        .whereType<String>()
        .toList();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: AppColors.blanc,
        border: Border.fromBorderSide(BorderSide(color: AppColors.bord)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                color: AppColors.orange,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Stock à surveiller',
                  style: TextStyle(
                    color: AppColors.bleu,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '$zeroStockProducts',
                style: const TextStyle(
                  color: AppColors.bleu,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'produit(s) suivi(s) à quantité nulle',
                  style: TextStyle(color: AppColors.gris, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Aucun seuil minimum de réapprovisionnement n’est configuré.',
            style: TextStyle(color: AppColors.gris, fontSize: 10),
          ),
          if (uncovered.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Non suivis dans l’application : ${uncovered.join(', ')}.',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.gris, fontSize: 10),
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  final List<Map<String, dynamic>> months;
  final Map<String, dynamic> topMonth;
  final double height;

  const _MonthlyChart({
    required this.months,
    required this.topMonth,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final maxSales = months.fold<double>(
      0,
      (maxValue, month) =>
          maxValue > (double.tryParse('${month['total']}') ?? 0)
          ? maxValue
          : (double.tryParse('${month['total']}') ?? 0),
    );
    final bestMonth = int.tryParse('${topMonth['index']}');

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.blanc,
        border: Border.all(color: AppColors.bord),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: _SalesGridPainter()),
            Center(
              child: Opacity(
                opacity: 0.045,
                child: Image.asset(
                  'assets/brand/logo.png',
                  width: 150,
                  height: 150,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (months.isEmpty)
              const Center(
                child: Text(
                  'Aucune vente confirmée sur cette période.',
                  style: TextStyle(color: AppColors.gris, fontSize: 12),
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: months.map((month) {
                  final total = double.tryParse('${month['total']}') ?? 0;
                  final monthIndex = int.tryParse('${month['index']}');
                  final label = '${month['label'] ?? ''}';
                  return Expanded(
                    child: Tooltip(
                      message:
                          '$label ${month['year']}: ${_formatTooltip(total)}',
                      child: _MonthBar(
                        label: label.length > 3 ? label.substring(0, 3) : label,
                        total: total,
                        ratio: maxSales == 0 ? 0 : total / maxSales,
                        highlighted:
                            monthIndex != null && monthIndex == bestMonth,
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  String _formatTooltip(double amount) =>
      '${amount.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F';
}

class _SalesGridPainter extends CustomPainter {
  const _SalesGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.bord.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (final level in const [0.25, 0.5, 0.75]) {
      final y = size.height * level;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SalesGridPainter oldDelegate) => false;
}

class _MonthBar extends StatelessWidget {
  final String label;
  final double total;
  final double ratio;
  final bool highlighted;

  const _MonthBar({
    required this.label,
    required this.total,
    required this.ratio,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 16,
                height: ratio == 0 ? 2 : constraints.maxHeight * ratio,
                color: highlighted ? AppColors.orange : AppColors.bleu2,
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: highlighted ? AppColors.orange : AppColors.gris,
            fontSize: 9,
            fontWeight: highlighted ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}

class _SalesSummary extends StatelessWidget {
  final Map<String, dynamic> monthly;
  final Map<String, dynamic> topMonth;

  const _SalesSummary({required this.monthly, required this.topMonth});

  String _formatAmount(dynamic value) {
    final amount = (double.tryParse('$value') ?? 0).round();
    return '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F';
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(color: AppColors.bleu),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Chiffre d’affaires',
          style: TextStyle(color: Color(0xFFB8C9DC), fontSize: 11),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _formatAmount(monthly['total']),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Meilleur mois',
          style: TextStyle(color: Color(0xFFB8C9DC), fontSize: 11),
        ),
        const SizedBox(height: 6),
        Text(
          '${topMonth['label'] ?? '—'} ${_formatAmount(topMonth['total'])}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _ReportTable extends StatelessWidget {
  final String title;
  final List<dynamic> rows;
  final String nameKey;
  final String valueKey;
  final String Function(dynamic) formatAmount;

  const _ReportTable({
    required this.title,
    required this.rows,
    required this.nameKey,
    required this.valueKey,
    required this.formatAmount,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.blanc,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 32,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Text(
            title,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(
                  child: Text(
                    'Aucune donnée à afficher',
                    style: TextStyle(color: AppColors.gris, fontSize: 10),
                  ),
                )
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = Map<String, dynamic>.from(rows[index] as Map);
                    return Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: AppColors.bord),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${row[nameKey] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            formatAmount(row[valueKey]),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}
