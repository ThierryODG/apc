import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../shared/pagination_controls.dart';

class AdminSalesScreen extends StatefulWidget {
  const AdminSalesScreen({super.key});

  @override
  State<AdminSalesScreen> createState() => _AdminSalesScreenState();
}

class _AdminSalesScreenState extends State<AdminSalesScreen> {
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
  final _money = NumberFormat('#,##0', 'fr_FR');
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic>? _selectedOrder;
  Map<String, dynamic> _ticket = {};
  DateTimeRange? _dateRange;
  String _status = 'all';
  String? _error;
  int _page = 1;
  int _lastPage = 1;
  int _totalItems = 0;
  bool _loading = true;
  bool _ticketLoading = false;
  bool _exporting = false;
  bool _showTicket = false;
  DateTime? _fiscalStart;
  DateTime? _fiscalEnd;
  int _loadRequestId = 0;

  @override
  void initState() {
    super.initState();
    _loadFiscalPeriod();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _dateParam(DateTime value) => DateFormat('yyyy-MM-dd').format(value);

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? '—' : DateFormat('dd/MM/yyyy').format(date);
  }

  String _formatDateTime(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(date);
  }

  String _formatAmount(dynamic value) =>
      '${_money.format((double.tryParse('$value') ?? 0).round())} FCFA';

  String _statusLabel(String? value) => switch (value) {
    'draft' => 'En attente',
    'confirmed' => 'Confirmée',
    'in_production' => 'En production',
    'ready' => 'Prête',
    'delivered' => 'Livrée',
    'cancelled' => 'Annulée',
    _ => value ?? '—',
  };

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  String get _startDate => _dateParam(_dateRange?.start ?? DateTime.now());
  String get _endDate => _dateParam(_dateRange?.end ?? DateTime.now());

  Future<void> _loadFiscalPeriod() async {
    try {
      final response = await ApiClient().get(ApiEndpoints.adminFiscalYears);
      final years = ApiClient.extractList(
        response,
        'fiscal_years',
      ).map((year) => Map<String, dynamic>.from(year as Map));
      final active = years.where((year) => year['is_active'] == true);
      final year = active.firstOrNull;
      final start = DateTime.tryParse(year?['start_date']?.toString() ?? '');
      final end = DateTime.tryParse(year?['end_date']?.toString() ?? '');
      final today = _dateOnly(DateTime.now());
      final fiscalStart = start == null
          ? DateTime(today.year, 1, 1)
          : _dateOnly(start);
      final fiscalEnd = end == null ? today : _dateOnly(end);
      final rangeEnd = fiscalEnd.isAfter(today) ? today : fiscalEnd;
      if (mounted) {
        setState(() {
          _fiscalStart = fiscalStart;
          _fiscalEnd = fiscalEnd;
          _dateRange = DateTimeRange(
            start: fiscalStart,
            end: rangeEnd.isBefore(fiscalStart) ? fiscalStart : rangeEnd,
          );
        });
      }
      await _loadOrders();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger la période fiscale : $error';
        _loading = false;
      });
    }
  }

  Future<void> _loadOrders({int page = 1}) async {
    final range = _dateRange;
    if (range == null) return;
    final requestId = ++_loadRequestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'start_date': _dateParam(range.start),
        'end_date': _dateParam(range.end),
        'status': _status,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
        'page': '$page',
        'per_page': '20',
      };
      final response = await ApiClient().get(
        Uri.parse(ApiEndpoints.adminSales)
            .replace(queryParameters: query)
            .toString(),
      );
      final pageData = _asMap(response['orders']);
      final orders = (pageData['data'] as List? ?? const [])
          .map((order) => Map<String, dynamic>.from(order as Map))
          .toList();
      if (!mounted || requestId != _loadRequestId) return;
      final selectedId = _selectedOrder?['id'];
      setState(() {
        _orders = orders;
        _page = int.tryParse('${pageData['current_page']}') ?? page;
        _lastPage = int.tryParse('${pageData['last_page']}') ?? 1;
        _totalItems = int.tryParse('${pageData['total']}') ?? orders.length;
        _selectedOrder = orders
            .where((order) => order['id'] == selectedId)
            .firstOrNull;
        if (_selectedOrder == null) _ticket = {};
        if (_selectedOrder == null) _showTicket = false;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _error = 'Impossible de charger les ventes : $error';
        _loading = false;
      });
    }
  }

  Future<void> _selectOrder(Map<String, dynamic> order) async {
    setState(() {
      _selectedOrder = order;
      _ticket = {};
      _showTicket = false;
      _ticketLoading = false;
    });
    try {
      final response = await ApiClient().get(
        ApiEndpoints.secretaryOrder(int.parse('${order['id']}')),
      );
      if (!mounted || _selectedOrder?['id'] != order['id']) return;
      setState(() {
        _selectedOrder = _asMap(response['order']);
      });
    } catch (error) {
      if (!mounted || _selectedOrder?['id'] != order['id']) return;
      _showMessage(
        'Impossible de charger le détail de la vente : $error',
        true,
      );
    }
  }

  Future<void> _consultTicket() async {
    final orderId = int.tryParse('${_selectedOrder?['id']}');
    if (orderId == null || _ticketLoading) return;
    setState(() => _ticketLoading = true);
    try {
      final response = await ApiClient().get(
        ApiEndpoints.adminSaleTicket(orderId),
      );
      if (!mounted || _selectedOrder?['id'] != orderId) return;
      final ticket = _asMap(response['receipt']);
      if (ticket.isEmpty) {
        throw StateError('Le ticket de cette vente est vide.');
      }
      setState(() {
        _ticket = ticket;
        _showTicket = true;
        _ticketLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _ticketLoading = false);
      _showMessage('Impossible de consulter le ticket : $error', true);
    }
  }

  Future<void> _selectDateRange() async {
    final today = _dateOnly(DateTime.now());
    final current =
        _dateRange ??
        DateTimeRange(start: DateTime(today.year, 1, 1), end: today);
    final selected = await showDateRangePicker(
      context: context,
      firstDate: _fiscalStart ?? DateTime(2000),
      lastDate: _fiscalEnd ?? DateTime(2100),
      initialDateRange: current,
      helpText: 'Période du rapport de ventes',
      saveText: 'Appliquer',
      cancelText: 'Annuler',
      confirmText: 'Appliquer',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _dateRange = DateTimeRange(
        start: _dateOnly(selected.start),
        end: _dateOnly(selected.end),
      );
    });
    await _loadOrders(page: 1);
  }

  Future<void> _exportPdf() async {
    if (_exporting || _dateRange == null) return;
    setState(() => _exporting = true);
    try {
      final rows = <Map<String, dynamic>>[];
      Map<String, dynamic> summary = {};
      var page = 1;
      var lastPage = 1;
      do {
        final query = <String, String>{
          'start_date': _startDate,
          'end_date': _endDate,
          'status': 'all',
          'page': '$page',
          'per_page': '100',
        };
        final response = await ApiClient().get(
          Uri.parse(ApiEndpoints.adminSales)
              .replace(queryParameters: query)
              .toString(),
        );
        summary = _asMap(response['summary']);
        final pageData = _asMap(response['orders']);
        rows.addAll(
          (pageData['data'] as List? ?? const []).map(
            (order) => Map<String, dynamic>.from(order as Map),
          ),
        );
        lastPage = int.tryParse('${pageData['last_page']}') ?? 1;
        page++;
      } while (page <= lastPage);

      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(28),
          theme: pw.ThemeData.withFont(
            base: pw.Font.helvetica(),
            bold: pw.Font.helveticaBold(),
          ),
          header: (_) => pw.Container(
            alignment: pw.Alignment.centerRight,
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Text(
              'Africa Print Communication',
              style: pw.TextStyle(
                color: PdfColor.fromHex('#163A5F'),
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          build: (_) => [
            pw.Text(
              'RAPPORT DES VENTES',
              style: pw.TextStyle(
                color: PdfColor.fromHex('#163A5F'),
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 5),
            pw.Text(
              'Période : ${_formatDate(_startDate)} au ${_formatDate(_endDate)}',
            ),
            pw.SizedBox(height: 14),
            pw.Row(
              children: [
                _pdfMetric(
                  'Ventes validées',
                  '${summary['orders_count'] ?? 0}',
                ),
                _pdfMetric(
                  'Montant vendu',
                  _formatAmount(summary['sales_total']),
                ),
                _pdfMetric(
                  'Montant encaissé',
                  _formatAmount(summary['paid_total']),
                ),
                _pdfMetric(
                  'Reste à payer',
                  _formatAmount(summary['due_total']),
                ),
                _pdfMetric('Annulées', '${summary['cancelled_count'] ?? 0}'),
              ],
            ),
            pw.SizedBox(height: 16),
            if (rows.isEmpty)
              pw.Center(child: pw.Text('Aucune vente sur cette période.'))
            else
              pw.TableHelper.fromTextArray(
                headers: const [
                  'N° VENTE',
                  'DATE',
                  'CLIENT',
                  'ÉTAT',
                  'TOTAL',
                  'PAYÉ',
                  'RESTE',
                ],
                data: rows.map((order) {
                  return [
                    '${order['order_number'] ?? '—'}',
                    _formatDate(order['order_date']),
                    '${_asMap(order['customer'])['name'] ?? 'Comptoir'}',
                    _statusLabel(order['status']?.toString()),
                    _formatAmount(order['total_amount']),
                    _formatAmount(order['paid_amount']),
                    _formatAmount(order['due_amount']),
                  ];
                }).toList(),
                headerDecoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#163A5F'),
                ),
                headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
                cellStyle: const pw.TextStyle(fontSize: 8),
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                border: pw.TableBorder.all(
                  color: PdfColors.grey300,
                  width: 0.5,
                ),
                oddRowDecoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F8FAFC'),
                ),
              ),
          ],
        ),
      );
      final bytes = await document.save();
      final filename = 'rapport-ventes-${_startDate}_$_endDate.pdf';
      final destination = await getSaveLocation(
        suggestedName: filename,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Document PDF', extensions: ['pdf']),
        ],
      );
      if (destination == null) {
        if (mounted) _showMessage('Enregistrement du rapport annulé.');
        return;
      }
      var path = destination.path;
      if (!path.toLowerCase().endsWith('.pdf')) path = '$path.pdf';
      await File(path).writeAsBytes(bytes, flush: true);
      if (mounted) _showMessage('Rapport PDF enregistré : $path');
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible de générer le rapport PDF : $error', true);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  pw.Widget _pdfMetric(String label, String value) => pw.Expanded(
    child: pw.Container(
      margin: const pw.EdgeInsets.only(right: 6),
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8)),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    ),
  );

  void _showMessage(String message, [bool isError = false]) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.rouge : AppColors.vert,
        ),
      );
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 300),
      () => _loadOrders(page: 1),
    );
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {});
    _loadOrders(page: 1);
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
                  decoration: InputDecoration(
                    hintText: 'N° de vente ou client',
                    prefixIcon: Icon(Icons.search, size: 18),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer la recherche',
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close, size: 18),
                          ),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : () => _loadOrders(page: _page),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF4F5F6),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statuses.map((status) {
                      final selected = _status == status.$1;
                      return InkWell(
                        onTap: selected
                            ? null
                            : () {
                                setState(() => _status = status.$1);
                                _loadOrders(page: 1);
                              },
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: selected
                                    ? theme.colorScheme.primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Text(
                            status.$2,
                            style: TextStyle(
                              color: selected
                                  ? theme.colorScheme.primary
                                  : AppColors.gris,
                              fontSize: 11,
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
              const SizedBox(width: 4),
              Tooltip(
                message: _dateRange == null
                    ? 'Choisir une période'
                    : '${_formatDate(_startDate)} – ${_formatDate(_endDate)}',
                child: TextButton.icon(
                  onPressed: _selectDateRange,
                  icon: const Icon(Icons.date_range_outlined, size: 17),
                  label: Text(
                    _dateRange == null
                        ? 'Période'
                        : '${DateFormat('dd/MM').format(_dateRange!.start)}–${DateFormat('dd/MM').format(_dateRange!.end)}',
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Consulter le ticket de vente sélectionné',
                onPressed: _selectedOrder == null || _ticketLoading
                    ? null
                    : _consultTicket,
                icon: _ticketLoading
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.visibility_outlined, size: 19),
              ),
              IconButton(
                tooltip: 'Exporter le rapport PDF de la période',
                onPressed: _exporting || _dateRange == null ? null : _exportPdf,
                icon: _exporting
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined, size: 19),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        style: const TextStyle(color: AppColors.rouge),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _loadOrders(page: _page),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer'),
                      ),
                    ],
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
                                ? const Center(
                                    child: Text(
                                      'Aucune vente sur cette période.',
                                    ),
                                  )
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
                                                  '${_asMap(order['customer'])['name'] ?? 'Comptoir'}',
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
                                                    order['order_date'],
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
                            totalItems: _totalItems,
                            pageSize: 20,
                            itemCount: _orders.length,
                            onPageChanged: (page) => _loadOrders(page: page),
                          ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 4,
                      child: _showTicket
                          ? _buildTicketPanel()
                          : _buildDetails(theme),
                    ),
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
    final customer = _asMap(order['customer']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelHeader(
          '${order['order_number'] ?? 'Vente #${order['id']}'}',
          theme,
          onBack: null,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _detailLine('Client', '${customer['name'] ?? 'Comptoir'}'),
              _detailLine('Téléphone', '${customer['phone'] ?? '—'}'),
              _detailLine('Date', _formatDateTime(order['order_date'])),
              _detailLine('État', _statusLabel(order['status'] as String?)),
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
                  final item = _asMap(rawItem);
                  final product = _asMap(item['product']);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${product['name'] ?? item['designation'] ?? 'Article'}',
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

  Widget _buildTicketPanel() {
    final header = _asMap(_ticket['header']);
    final ticket = _asMap(_ticket['ticket']);
    final customer = _asMap(_ticket['customer']);
    final totals = _asMap(_ticket['totals']);
    final items = (_ticket['items'] as List? ?? const []).map(_asMap).toList();
    final payments = (_ticket['payments'] as List? ?? const [])
        .map(_asMap)
        .toList();
    return Column(
      children: [
        _panelHeader(
          'Ticket ${ticket['order_number'] ?? ''}',
          Theme.of(context),
          onBack: () => setState(() => _showTicket = false),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                '${header['company_name'] ?? 'Africa Print Communication'}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.bleu,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (header['address'] != null)
                Text('${header['address']}', textAlign: TextAlign.center),
              if (header['phones'] is List)
                Text(
                  (header['phones'] as List).join(' • '),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11),
                ),
              const Divider(height: 24),
              _detailLine('N° ticket', '${ticket['order_number'] ?? '—'}'),
              _detailLine('Date', '${ticket['date'] ?? '—'}'),
              _detailLine('Client', '${customer['name'] ?? 'Comptoir'}'),
              const Divider(height: 20),
              const Text(
                'DÉSIGNATION                         QTÉ      TOTAL',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 7),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item['designation'] ?? 'Article'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      SizedBox(
                        width: 40,
                        child: Text(
                          '${item['quantity'] ?? 1}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      SizedBox(
                        width: 90,
                        child: Text(
                          _formatAmount(item['total']),
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 20),
              _detailLine('Sous-total', _formatAmount(totals['subtotal'])),
              _detailLine('Remise', _formatAmount(totals['discount'])),
              _detailLine('Taxe', _formatAmount(totals['tax'])),
              _detailLine('Total', _formatAmount(totals['total_amount'])),
              _detailLine('Payé', _formatAmount(totals['paid_amount'])),
              _detailLine('Reste à payer', _formatAmount(totals['due_amount'])),
              if (payments.isNotEmpty) ...[
                const Divider(height: 20),
                const Text(
                  'RÈGLEMENTS',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                for (final payment in payments)
                  _detailLine(
                    '${payment['method'] ?? 'Paiement'}',
                    _formatAmount(payment['amount']),
                  ),
              ],
              if (header['custom_header'] != null ||
                  _ticket['footer']?['message'] != null) ...[
                const Divider(height: 20),
                if (header['custom_header'] != null)
                  Text(
                    '${header['custom_header']}',
                    textAlign: TextAlign.center,
                  ),
                if (_ticket['footer']?['message'] != null)
                  Text(
                    '${_ticket['footer']['message']}',
                    textAlign: TextAlign.center,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _panelHeader(
    String title,
    ThemeData theme, {
    required VoidCallback? onBack,
  }) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: theme.colorScheme.surface,
      border: Border(bottom: BorderSide(color: theme.dividerColor)),
    ),
    child: Row(
      children: [
        if (onBack != null)
          IconButton(
            tooltip: 'Retour au détail de la vente',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 18),
          ),
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );

  Widget _detailLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.gris, fontSize: 11),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _ColumnLabel extends StatelessWidget {
  const _ColumnLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: AppColors.gris,
      fontSize: 9,
      fontWeight: FontWeight.w800,
    ),
  );
}
