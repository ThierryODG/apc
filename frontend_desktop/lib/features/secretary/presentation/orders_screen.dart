import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../shared/pagination_controls.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  static const _pageSize = 6;
  static const _statuses = <(String, String)>[
    ('all', 'Toutes les ventes'),
    ('draft', 'En attente'),
    ('confirmed', 'Confirmées'),
    ('in_production', 'En production'),
    ('ready', 'Prêtes'),
    ('delivered', 'Livrées'),
    ('cancelled', 'Annulées'),
  ];

  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic>? _selectedOrder;
  String _statusFilter = 'all';
  bool _loading = true;
  bool _detailLoading = false;
  String? _error;
  int _page = 1;
  int _lastPage = 1;
  int _totalOrders = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final requestedPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '$requestedPage',
        'per_page': '$_pageSize',
        if (_statusFilter != 'all') 'status': _statusFilter,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      };
      final response = await ApiClient().get(
        '${ApiEndpoints.secretaryOrders}?${Uri(queryParameters: query).query}',
      );
      final pageData = response['orders'];
      final list = ApiClient.extractList(response, 'orders');
      if (!mounted) return;
      setState(() {
        _orders = list.cast<Map<String, dynamic>>();
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? requestedPage
            : requestedPage;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _totalOrders = pageData is Map
            ? int.tryParse('${pageData['total']}') ?? _orders.length
            : _orders.length;
        _selectedOrder = _orders
            .where((order) => order['id'] == _selectedOrder?['id'])
            .firstOrNull;
        _selectedOrder ??= _orders.firstOrNull;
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

  Future<void> _selectOrder(Map<String, dynamic> order) async {
    setState(() {
      _selectedOrder = order;
      _detailLoading = true;
    });
    try {
      final response = await ApiClient().get(
        ApiEndpoints.secretaryOrder(order['id'] as int),
      );
      if (!mounted || _selectedOrder?['id'] != order['id']) return;
      setState(() {
        _selectedOrder = Map<String, dynamic>.from(
          response['order'] as Map? ?? order,
        );
        _detailLoading = false;
      });
    } catch (error) {
      if (!mounted || _selectedOrder?['id'] != order['id']) return;
      setState(() => _detailLoading = false);
      _showMessage('Impossible de charger le détail de la vente : $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(String? status) => switch (status) {
    'draft' => 'En attente',
    'confirmed' => 'Confirmée',
    'in_production' => 'En production',
    'ready' => 'Prête',
    'delivered' => 'Livrée',
    'cancelled' => 'Annulée',
    _ => status ?? '—',
  };

  String _paymentLabel(String? status) => switch (status) {
    'paid' => 'Payée',
    'partial' => 'Partielle',
    'unpaid' => 'Non payée',
    _ => status ?? '—',
  };

  String _formatAmount(dynamic value) {
    final amount = (double.tryParse('$value') ?? 0).round();
    return '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} F';
  }

  String _formatDate(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Text(
                'Ventes',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 230,
                height: 36,
                child: TextField(
                  controller: _searchController,
                  onSubmitted: (_) => _load(page: 1),
                  decoration: const InputDecoration(
                    hintText: 'N° de vente ou client',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Rechercher',
                onPressed: () => _load(page: 1),
                icon: const Icon(Icons.search),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF4F5F6),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Icon(Icons.filter_list, size: 17, color: AppColors.gris),
              const SizedBox(width: 8),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _statuses.map((status) {
                    final selected = _statusFilter == status.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(status.$2),
                        selected: selected,
                        onSelected: (_) {
                          setState(() => _statusFilter = status.$1);
                          _load(page: 1);
                        },
                        visualDensity: VisualDensity.compact,
                      ),
                    );
                  }).toList(),
                ),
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
              : Row(
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        children: [
                          _tableHeader(),
                          Expanded(
                            child: _orders.isEmpty
                                ? const Center(child: Text('Aucune vente.'))
                                : ListView.builder(
                                    itemCount: _orders.length,
                                    itemBuilder: (context, index) {
                                      final order = _orders[index];
                                      final selected =
                                          _selectedOrder?['id'] == order['id'];
                                      return InkWell(
                                        onTap: () => _selectOrder(order),
                                        child: Container(
                                          height: 44,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? const Color(0xFFDCEAF7)
                                                : Colors.white,
                                            border: const Border(
                                              bottom: BorderSide(
                                                color: AppColors.bord,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  '${order['order_number'] ?? '#${order['id']}'}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: Text(
                                                  '${order['customer']?['name'] ?? 'Comptoir'}',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  _formatDate(
                                                    order['order_date'] ??
                                                        order['created_at'],
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  _formatAmount(
                                                    order['total_amount'],
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  _statusLabel(
                                                    order['status'] as String?,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          PaginationControls(
                            page: _page,
                            lastPage: _lastPage,
                            totalItems: _totalOrders,
                            pageSize: _pageSize,
                            itemCount: _orders.length,
                            onPageChanged: (page) => _load(page: page),
                          ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 4, child: _buildDetails(theme)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _tableHeader() => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFFF4F5F6),
    child: const Row(
      children: [
        Expanded(flex: 2, child: _ColumnLabel('N° VENTE')),
        Expanded(flex: 3, child: _ColumnLabel('CLIENT')),
        Expanded(flex: 2, child: _ColumnLabel('DATE')),
        Expanded(flex: 2, child: _ColumnLabel('TOTAL')),
        Expanded(flex: 2, child: _ColumnLabel('ÉTAT')),
      ],
    ),
  );

  Widget _buildDetails(ThemeData theme) {
    final order = _selectedOrder;
    if (order == null) {
      return const Center(
        child: Text('Sélectionnez une vente pour afficher son détail.'),
      );
    }
    final items = order['items'] as List? ?? const [];
    final customer = order['customer'] as Map?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Text(
            '${order['order_number'] ?? 'Vente #${order['id']}'}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        if (_detailLoading)
          const LinearProgressIndicator(minHeight: 2)
        else
          const SizedBox(height: 2),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _detailLine('Client', '${customer?['name'] ?? 'Comptoir'}'),
              _detailLine('Téléphone', '${customer?['phone'] ?? '—'}'),
              _detailLine(
                'Date',
                _formatDate(order['order_date'] ?? order['created_at']),
              ),
              _detailLine('État', _statusLabel(order['status'] as String?)),
              _detailLine(
                'Paiement',
                _paymentLabel(order['payment_status'] as String?),
              ),
              _detailLine('Total', _formatAmount(order['total_amount'])),
              const Divider(height: 24),
              const Text(
                'Articles',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                const Text(
                  'Aucun détail d’article disponible.',
                  style: TextStyle(color: AppColors.gris),
                )
              else
                ...items.map((rawItem) {
                  final item = Map<String, dynamic>.from(rawItem as Map);
                  final product = item['product'] as Map?;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${product?['name'] ?? item['description'] ?? 'Article'}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          '${item['quantity'] ?? 1} × ${_formatAmount(item['unit_price'])}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.gris, fontSize: 11),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _ColumnLabel extends StatelessWidget {
  const _ColumnLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: AppColors.gris,
      fontSize: 10,
      fontWeight: FontWeight.w800,
    ),
  );
}
