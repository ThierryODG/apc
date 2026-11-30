import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../models/product.dart';
import '../../shared/pagination_controls.dart';

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  static const _pageSize = 6;

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  int _loadRequestId = 0;
  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  Product? _selectedProduct;
  int? _categoryId;
  int _page = 1;
  int _lastPage = 1;
  int _totalProducts = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final requestId = ++_loadRequestId;
    final requestedPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '$requestedPage',
        'per_page': '$_pageSize',
        'track_stock': 'true',
        if (_categoryId != null) 'category_id': '$_categoryId',
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      };
      final response = await ApiClient().get(
        '${ApiEndpoints.adminStock}?${Uri(queryParameters: query).query}',
      );
      final pageData = response['products'];
      final products = ApiClient.extractList(response, 'products')
          .map(
            (item) => Product.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      final categories = (response['categories'] as List? ?? const [])
          .map(
            (item) => ProductCategory.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _products = products;
        _categories = categories;
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? requestedPage
            : requestedPage;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _totalProducts = pageData is Map
            ? int.tryParse('${pageData['total']}') ?? products.length
            : products.length;
        _selectedProduct = products
            .where((product) => product.id == _selectedProduct?.id)
            .firstOrNull;
        _selectedProduct ??= products.firstOrNull;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final requestId = ++_loadRequestId;
    setState(() {});

    if (value.trim().isEmpty) {
      _load(page: 1);
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || requestId != _loadRequestId) return;
      _load(page: 1);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  Future<List<Product>> _fetchAvailableProducts() async {
    final response = await ApiClient().get(
      '${ApiEndpoints.adminStock}?track_stock=false&per_page=100',
    );
    return ApiClient.extractList(response, 'products')
        .map((item) => Product.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<void> _configureStock([Product? initialProduct]) async {
    List<Product> available;
    try {
      available = initialProduct == null
          ? await _fetchAvailableProducts()
          : <Product>[];
    } catch (error) {
      _showMessage('Impossible de charger les produits du catalogue : $error');
      return;
    }
    if (!mounted) return;
    if (initialProduct == null && available.isEmpty) {
      _showMessage('Tous les produits du catalogue sont déjà suivis en stock.');
      return;
    }

    Product? selected = initialProduct ?? available.first;
    final quantityController = TextEditingController(
      text: initialProduct?.stockQuantity.toString() ?? '0',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            initialProduct == null
                ? 'Ajouter un produit au stock'
                : 'Modifier la quantité',
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (initialProduct == null)
                  DropdownButtonFormField<Product>(
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Produit'),
                    items: available
                        .map(
                          (product) => DropdownMenuItem(
                            value: product,
                            child: Text('${product.code} — ${product.name}'),
                          ),
                        )
                        .toList(),
                    onChanged: (product) =>
                        setDialogState(() => selected = product),
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${initialProduct.code} — ${initialProduct.name}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: quantityController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Quantité (${selected?.unit ?? 'unité'})',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'La quantité est mise à jour manuellement. La valeur est calculée selon le prix unitaire du catalogue.',
                    style: TextStyle(fontSize: 11, color: AppColors.gris),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                final quantity = double.tryParse(
                  quantityController.text.replaceAll(',', '.'),
                );
                if (selected == null || quantity == null || quantity < 0) {
                  _showMessage('Saisissez une quantité positive valide.');
                  return;
                }
                try {
                  await ApiClient().put(
                    ApiEndpoints.adminStockProduct(selected!.id),
                    {'track_stock': true, 'stock_quantity': quantity},
                  );
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (error) {
                  _showMessage('Impossible d’enregistrer le stock : $error');
                }
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    quantityController.dispose();
    if (saved == true) await _load(page: 1);
  }

  Future<void> _removeFromTracking(Product product) async {
    try {
      await ApiClient().put(ApiEndpoints.adminStockProduct(product.id), {
        'track_stock': false,
      });
      await _load();
    } catch (error) {
      _showMessage('Impossible de retirer le produit du suivi : $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatAmount(double value) => value
      .round()
      .toString()
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');

  String _categoryName(Product product) =>
      _categories
          .where((category) => category.id == product.categoryId)
          .firstOrNull
          ?.name ??
      product.categoryName ??
      'Sans catégorie';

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
                'Stock',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 220,
                height: 36,
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) {
                    _searchDebounce?.cancel();
                    _load(page: 1);
                  },
                  decoration: InputDecoration(
                    hintText: 'Rechercher un produit',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer la recherche',
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close, size: 16),
                          ),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : () => _load(),
                icon: const Icon(Icons.refresh),
              ),
              ElevatedButton.icon(
                onPressed: _configureStock,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Suivre un produit'),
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
              const Icon(
                Icons.category_outlined,
                size: 17,
                color: AppColors.gris,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _categoryChip(null, 'Toutes les catégories'),
                    ..._categories.map(
                      (category) => _categoryChip(category.id, category.name),
                    ),
                  ],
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
                            child: _products.isEmpty
                                ? const Center(
                                    child: Text(
                                      'Aucun produit suivi dans cette catégorie.',
                                      style: TextStyle(color: AppColors.gris),
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: _products.length,
                                    itemBuilder: (context, index) {
                                      final product = _products[index];
                                      final selected =
                                          _selectedProduct?.id == product.id;
                                      final value =
                                          product.stockQuantity *
                                          product.unitPrice;
                                      return InkWell(
                                        onTap: () => setState(
                                          () => _selectedProduct = product,
                                        ),
                                        child: Container(
                                          height: 42,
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
                                                  product.code,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 4,
                                                child: Text(
                                                  product.name,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: Text(
                                                  _categoryName(product),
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
                                                  '${product.stockQuantity} ${product.unit}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  '${_formatAmount(value)} F',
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
                            totalItems: _totalProducts,
                            pageSize: _pageSize,
                            itemCount: _products.length,
                            onPageChanged: (page) => _load(page: page),
                          ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 4, child: _buildDetails()),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _categoryChip(int? id, String label) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      label: Text(label),
      selected: _categoryId == id,
      visualDensity: VisualDensity.compact,
      onSelected: (_) {
        setState(() => _categoryId = id);
        _load(page: 1);
      },
    ),
  );

  Widget _tableHeader() => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFFF4F5F6),
    child: const Row(
      children: [
        Expanded(flex: 2, child: _Header('CODE')),
        Expanded(flex: 4, child: _Header('PRODUIT')),
        Expanded(flex: 3, child: _Header('CATÉGORIE')),
        Expanded(flex: 2, child: _Header('QUANTITÉ')),
        Expanded(flex: 2, child: _Header('VALEUR')),
      ],
    ),
  );

  Widget _buildDetails() {
    final product = _selectedProduct;
    if (product == null) {
      return const Center(
        child: Text('Sélectionnez un produit pour afficher son stock.'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          color: const Color(0xFFF4F5F6),
          child: Text(
            product.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _detail('Code', product.code),
              _detail('Catégorie', _categoryName(product)),
              _detail('Unité', product.unit),
              _detail('Quantité', '${product.stockQuantity} ${product.unit}'),
              _detail('Prix unitaire', '${_formatAmount(product.unitPrice)} F'),
              _detail(
                'Valeur',
                '${_formatAmount(product.stockQuantity * product.unitPrice)} F',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _configureStock(product),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Modifier la quantité'),
              ),
              TextButton.icon(
                onPressed: () => _removeFromTracking(product),
                icon: const Icon(Icons.remove_circle_outline, size: 16),
                label: const Text('Retirer du suivi'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 95,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.gris),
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

class _Header extends StatelessWidget {
  const _Header(this.text);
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
