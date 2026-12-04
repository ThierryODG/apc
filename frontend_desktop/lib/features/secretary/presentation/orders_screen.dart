import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/app_preferences.dart';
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
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic>? _selectedOrder;
  String _statusFilter = 'all';
  bool _loading = true;
  bool _detailLoading = false;
  String? _error;
  int _page = 1;
  int _lastPage = 1;
  int _totalOrders = 0;
  int _loadRequestId = 0;
  bool _printingTicket = false;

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
        if (_statusFilter != 'all') 'status': _statusFilter,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      };
      final response = await ApiClient().get(
        '${ApiEndpoints.secretaryOrders}?${Uri(queryParameters: query).query}',
      );
      final pageData = response['orders'];
      final list = ApiClient.extractList(response, 'orders');
      if (!mounted || requestId != _loadRequestId) return;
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
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(page: 1);
    });
  }

  void _searchNow() {
    _searchDebounce?.cancel();
    _load(page: 1);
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

  PdfPageFormat _receiptPageFormat(String size) => switch (size) {
    '58mm' => PdfPageFormat.roll57,
    'a5' => PdfPageFormat.a5,
    'a4' => PdfPageFormat.a4,
    _ => PdfPageFormat.roll80,
  };

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};

  double _number(dynamic value) => double.tryParse('$value') ?? 0;

  Future<Uint8List> _buildReceiptPdf(
    Map<String, dynamic> receipt,
    PdfPageFormat format,
    PrintPreferences settings,
  ) async {
    final header = _asMap(receipt['header']);
    final ticket = _asMap(receipt['ticket']);
    final customer = _asMap(receipt['customer']);
    final totals = _asMap(receipt['totals']);
    final footer = _asMap(receipt['footer']);
    final items = (receipt['items'] as List? ?? const []).map(_asMap).toList();
    final payments = (receipt['payments'] as List? ?? const [])
        .map(_asMap)
        .toList();
    final logoPath = settings.logoPath;
    pw.Widget? logo;
    if (logoPath != null) {
      final logoFile = File(logoPath);
      if (!await logoFile.exists()) {
        throw StateError(
          'Le fichier du logo est introuvable. Choisissez-le à nouveau dans les paramètres.',
        );
      }
      logo = pw.Center(
        child: pw.Container(
          width: settings.logoWidthMm * PdfPageFormat.mm,
          height: 24 * PdfPageFormat.mm,
          alignment: pw.Alignment.center,
          child: pw.Image(
            pw.MemoryImage(await logoFile.readAsBytes()),
            fit: pw.BoxFit.contain,
          ),
        ),
      );
    }

    String money(dynamic value) => _formatAmount(value);
    pw.Widget totalLine(String label, dynamic amount, {bool bold = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                style: pw.TextStyle(
                  fontSize: bold ? 10 : 8,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
              pw.Text(
                money(amount),
                style: pw.TextStyle(
                  fontSize: bold ? 10 : 8,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
            ],
          ),
        );

    final document = pw.Document();
    for (var copy = 0; copy < settings.copies; copy++) {
      document.addPage(
        pw.MultiPage(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(6),
          build: (_) => [
            ?logo,
            pw.Center(
              child: pw.Text(
                header['company_name']?.toString() ??
                    'Africa Print Communication',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            if ((settings.headerText ?? header['custom_header']?.toString())
                    ?.trim()
                    .isNotEmpty ==
                true)
              pw.Center(
                child: pw.Text(
                  settings.headerText ?? header['custom_header'].toString(),
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            if (header['address'] != null)
              pw.Center(
                child: pw.Text(
                  '${header['address']} ${header['city'] ?? ''}',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            if (header['phones'] is Iterable &&
                (header['phones'] as Iterable).isNotEmpty)
              pw.Center(
                child: pw.Text(
                  (header['phones'] as Iterable).join(' • '),
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            pw.SizedBox(height: 8),
            pw.Divider(),
            pw.Text('Ticket : ${ticket['order_number'] ?? '—'}'),
            pw.Text('Date : ${ticket['date'] ?? '—'}'),
            pw.Text('Caissier : ${ticket['cashier'] ?? '—'}'),
            if (ticket['status'] == 'cancelled')
              pw.Center(
                child: pw.Text(
                  'VENTE ANNULÉE',
                  style: pw.TextStyle(
                    color: PdfColors.red,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            pw.Text('Client : ${customer['name'] ?? 'Client Comptoir'}'),
            pw.SizedBox(height: 8),
            pw.Divider(),
            for (final item in items)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        '${item['quantity'] ?? 1} x ${item['designation'] ?? 'Article'}',
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ),
                    pw.Text(
                      money(item['total']),
                      style: const pw.TextStyle(fontSize: 8),
                    ),
                  ],
                ),
              ),
            pw.Divider(),
            totalLine('Sous-total', totals['subtotal']),
            if (_number(totals['discount']) > 0)
              totalLine('Remise', totals['discount']),
            if (_number(totals['tax']) > 0) totalLine('TVA', totals['tax']),
            totalLine('TOTAL', totals['total_amount'], bold: true),
            totalLine('Payé', totals['paid_amount']),
            if (_number(totals['refunded_amount']) > 0)
              totalLine('Remboursé', totals['refunded_amount']),
            totalLine('Reste à payer', totals['due_amount']),
            if (payments.isNotEmpty) ...[
              pw.SizedBox(height: 6),
              pw.Divider(),
              for (final payment in payments)
                pw.Text(
                  '${payment['method'] ?? 'Paiement'} : ${money(payment['amount'])}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
            ],
            if ((settings.footerText ?? footer['message']?.toString())
                    ?.trim()
                    .isNotEmpty ==
                true)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 10),
                child: pw.Center(
                  child: pw.Text(
                    settings.footerText ?? footer['message'].toString(),
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return document.save();
  }

  Future<void> _printSelectedOrder() async {
    final order = _selectedOrder;
    if (order == null || _printingTicket) return;
    final orderId = int.tryParse(order['id']?.toString() ?? '');
    if (orderId == null) {
      _showMessage('Cette vente ne possède pas un identifiant valide.');
      return;
    }

    setState(() => _printingTicket = true);
    try {
      final response = await ApiClient().get(
        ApiEndpoints.secretaryReceipt(orderId),
      );
      final receipt = _asMap(response['receipt']);
      if (receipt.isEmpty) {
        throw StateError('Le ticket de cette vente est introuvable.');
      }

      final settings = await AppPreferences.loadPrintPreferences();
      final printers = await Printing.listPrinters();
      final Printer printer;
      if (settings.printerUrl != null) {
        final configuredPrinter = printers
            .where(
              (item) => item.url == settings.printerUrl && item.isAvailable,
            )
            .firstOrNull;
        if (configuredPrinter == null) {
          throw StateError(
            'L’imprimante sélectionnée est introuvable. Vérifiez les paramètres.',
          );
        }
        printer = configuredPrinter;
      } else {
        final defaultPrinter = printers.where((item) {
          final identifier = '${item.name} ${item.model}'
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '');
          return item.isAvailable && identifier.contains('xp80');
        }).firstOrNull;
        if (defaultPrinter == null) {
          throw StateError(
            'Sélectionnez l’imprimante Xprinter XP-80 dans Paramètres > Impression.',
          );
        }
        printer = defaultPrinter;
      }

      final ticketNumber =
          _asMap(receipt['ticket'])['order_number']?.toString() ??
          'Vente-$orderId';
      final printed = await Printing.directPrintPdf(
        printer: printer,
        name: ticketNumber,
        format: _receiptPageFormat(settings.paperSize),
        usePrinterSettings: true,
        onLayout: (format) => _buildReceiptPdf(receipt, format, settings),
      );
      if (!printed) {
        throw StateError(
          'L’imprimante ${printer.name} n’a pas accepté le ticket.',
        );
      }
      if (mounted) _showMessage('Ticket envoyé à ${printer.name}.');
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible d’imprimer le ticket : $error');
      }
    } finally {
      if (mounted) setState(() => _printingTicket = false);
    }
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
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _searchNow(),
                  decoration: InputDecoration(
                    hintText: 'N° de vente ou client',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer la recherche',
                            onPressed: () {
                              _searchController.clear();
                              _searchDebounce?.cancel();
                              setState(() {});
                              _load(page: 1);
                            },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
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
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statuses.map((status) {
                      final selected = _statusFilter == status.$1;
                      return InkWell(
                        onTap: () {
                          if (selected) return;
                          setState(() => _statusFilter = status.$1);
                          _load(page: 1);
                        },
                        child: Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Text(
                            status.$2,
                            style: TextStyle(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : AppColors.gris,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Imprimer le ticket de vente sélectionné',
                onPressed: _selectedOrder == null || _printingTicket
                    ? null
                    : _printSelectedOrder,
                icon: _printingTicket
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.print_outlined),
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
