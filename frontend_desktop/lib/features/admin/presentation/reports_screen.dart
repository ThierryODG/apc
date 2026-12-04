import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';

enum _ReportType { overview, activity, treasury, receivables }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  static const _reportNames = {
    _ReportType.overview: 'Synthèse',
    _ReportType.activity: 'Activité commerciale',
    _ReportType.treasury: 'Trésorerie',
    _ReportType.receivables: 'Créances clients',
  };

  final _money = NumberFormat('#,##0', 'fr_FR');
  List<Map<String, dynamic>> _fiscalYears = [];
  Map<String, dynamic> _report = {};
  Map<String, dynamic> _company = {};
  int? _selectedFiscalYearId;
  _ReportType _selectedReport = _ReportType.overview;
  bool _loading = true;
  bool _exporting = false;
  String? _error;

  Map<String, dynamic> get _summary =>
      Map<String, dynamic>.from(_report['summary'] as Map? ?? {});

  List<Map<String, dynamic>> get _monthly => (_report['monthly'] as List? ?? [])
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();

  List<Map<String, dynamic>> get _paymentMethods =>
      (_report['payment_methods'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

  List<Map<String, dynamic>> get _topCustomers =>
      (_report['top_customers'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

  @override
  void initState() {
    super.initState();
    _loadFiscalYears();
  }

  Future<void> _loadFiscalYears() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().get(ApiEndpoints.adminFiscalYears);
      final years = ApiClient.extractList(
        response,
        'fiscal_years',
      ).map((year) => Map<String, dynamic>.from(year as Map)).toList();
      if (!mounted) return;
      final selected = years.where((year) => year['is_active'] == true);
      setState(() {
        _fiscalYears = years;
        if (_selectedFiscalYearId == null ||
            !years.any((year) => year['id'] == _selectedFiscalYearId)) {
          _selectedFiscalYearId = selected.isNotEmpty
              ? int.tryParse('${selected.first['id']}')
              : years.isNotEmpty
              ? int.tryParse('${years.first['id']}')
              : null;
        }
      });
      if (_selectedFiscalYearId == null) {
        setState(() => _loading = false);
        return;
      }
      await _loadReport();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadReport() async {
    final fiscalYearId = _selectedFiscalYearId;
    if (fiscalYearId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().get(
        '${ApiEndpoints.adminReports}?fiscal_year_id=$fiscalYearId',
      );
      if (!mounted) return;
      setState(() {
        _report = Map<String, dynamic>.from(response);
        _company = Map<String, dynamic>.from(response['company'] as Map? ?? {});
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

  String _formatAmount(dynamic value) =>
      '${_money.format((double.tryParse('$value') ?? 0).round())} FCFA';

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return DateFormat('dd/MM/yyyy').format(date);
  }

  String _paymentMethodLabel(String? value) => switch (value) {
    'cash' => 'Espèces',
    'mobile_money' => 'Mobile Money',
    'bank_transfer' => 'Virement bancaire',
    'check' => 'Chèque',
    'card' => 'Carte bancaire',
    'credit' => 'Crédit client',
    _ => value ?? 'Autre',
  };

  String _orderStatusLabel(String? value) => switch (value) {
    'draft' => 'Brouillon',
    'confirmed' => 'Confirmée',
    'in_production' => 'En production',
    'ready' => 'Prête',
    'delivered' => 'Livrée',
    'cancelled' => 'Annulée',
    _ => value?.replaceAll('_', ' ') ?? 'Autre',
  };

  Future<Uint8List> _buildPdf() async {
    final companyLogo = await _loadCompanyLogo();
    final report = pw.Document();
    final fiscalYear = Map<String, dynamic>.from(
      _report['fiscal_year'] as Map? ?? {},
    );
    final reportTitle = _reportNames[_selectedReport]!;
    final sections = _pdfSections();
    final metrics = _pdfMetrics();
    final startDate = _formatDate(fiscalYear['start_date']);
    final endDate = _formatDate(fiscalYear['end_date']);

    report.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(42, 38, 42, 45),
        theme: pw.ThemeData.withFont(
          base: pw.Font.helvetica(),
          bold: pw.Font.helveticaBold(),
        ),
        header: (context) => pw.Column(
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 72,
                  height: 58,
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Image(companyLogo, fit: pw.BoxFit.contain),
                ),
                pw.SizedBox(width: 14),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${_company['name'] ?? 'Africa Print Communication'}',
                        style: pw.TextStyle(
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#163A5F'),
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        [
                              _company['address'],
                              _company['city'],
                              _company['phone_primary'],
                              _company['email'],
                            ]
                            .where(
                              (value) => value != null && '$value'.isNotEmpty,
                            )
                            .join(' | '),
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: PdfColors.grey700,
                        ),
                      ),
                      if (_company['ifu_number'] != null)
                        pw.Text(
                          'IFU : ${_company['ifu_number']}',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey700,
                          ),
                        ),
                    ],
                  ),
                ),
                pw.Text(
                  DateFormat('dd/MM/yyyy').format(DateTime.now()),
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Container(height: 2, color: PdfColor.fromHex('#E96B24')),
            pw.SizedBox(height: 16),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                reportTitle.toUpperCase(),
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#163A5F'),
                ),
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                '${fiscalYear['name'] ?? fiscalYear['code'] ?? 'Exercice fiscal'}  |  Du $startDate au $endDate',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ),
            pw.SizedBox(height: 15),
          ],
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 12),
          padding: const pw.EdgeInsets.only(top: 7),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300)),
          ),
          child: pw.Text(
            'Document généré le ${DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now())}  |  Page ${context.pageNumber}/${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ),
        build: (context) => [
          pw.Table(
            children: [
              for (var index = 0; index < metrics.length; index += 2)
                pw.TableRow(
                  children: [
                    _pdfMetric(metrics[index]),
                    index + 1 < metrics.length
                        ? _pdfMetric(metrics[index + 1])
                        : pw.SizedBox(),
                  ],
                ),
            ],
          ),
          for (final section in sections) ...[
            pw.SizedBox(height: 18),
            pw.Text(
              section.$1,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColor.fromHex('#163A5F'),
              ),
            ),
            pw.SizedBox(height: 8),
            _pdfTable(section.$2),
          ],
          pw.SizedBox(height: 13),
          pw.Text(
            'Les montants sont établis à partir des opérations enregistrées pour cet exercice fiscal. Les ventes excluent les brouillons et les commandes annulées.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    return Uint8List.fromList(await report.save());
  }

  Future<pw.MemoryImage> _loadCompanyLogo() async {
    final logoPath = _company['logo_path']?.toString();
    if (logoPath != null && logoPath.isNotEmpty) {
      final uri = Uri.parse(
        logoPath.startsWith('http')
            ? logoPath
            : '${ApiEndpoints.serverOrigin}${logoPath.startsWith('/') ? logoPath : '/$logoPath'}',
      );
      if (uri.host != Uri.parse(ApiEndpoints.serverOrigin).host) {
        throw StateError(
          'Le logo doit être hébergé sur le serveur de l’entreprise.',
        );
      }
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Impossible de charger le logo de l’entreprise (HTTP ${response.statusCode}).',
        );
      }
      if (response.bodyBytes.isEmpty) {
        throw StateError('Le fichier du logo de l’entreprise est vide.');
      }
      return pw.MemoryImage(response.bodyBytes);
    }

    final asset = await rootBundle.load('assets/brand/logo.png');
    return pw.MemoryImage(asset.buffer.asUint8List());
  }

  pw.Widget _pdfMetric((String, String) metric) => pw.Container(
    margin: const pw.EdgeInsets.only(right: 8, bottom: 8),
    padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromHex('#F3F6F9'),
      border: pw.Border(
        left: pw.BorderSide(color: PdfColor.fromHex('#E96B24'), width: 2),
      ),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          metric.$1,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 5),
        pw.Text(
          metric.$2,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: PdfColor.fromHex('#163A5F'),
          ),
        ),
      ],
    ),
  );

  pw.Widget _pdfTable(List<List<String>> rows) => pw.TableHelper.fromTextArray(
    headers: rows.isEmpty ? [] : rows.first,
    data: rows.length < 2 ? [] : rows.skip(1).toList(),
    headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#163A5F')),
    headerStyle: pw.TextStyle(
      color: PdfColors.white,
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
    ),
    cellStyle: const pw.TextStyle(fontSize: 8),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    oddRowDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#F8FAFC')),
  );

  List<(String, String)> _pdfMetrics() {
    final summary = _summary;
    switch (_selectedReport) {
      case _ReportType.overview:
        return [
          ('Ventes validées', _formatAmount(summary['sales_total'])),
          ('Commandes', '${summary['orders_count'] ?? 0}'),
          ('Encaissements reçus', _formatAmount(summary['payments_total'])),
          ('Créances restantes', _formatAmount(summary['receivables_total'])),
        ];
      case _ReportType.activity:
        return [
          ('Commandes validées', '${summary['orders_count'] ?? 0}'),
          ('Ventes', _formatAmount(summary['sales_total'])),
          ('Panier moyen', _formatAmount(summary['average_order_total'])),
          ('Devis établis', '${summary['quotes_count'] ?? 0}'),
        ];
      case _ReportType.treasury:
        return [
          ('Total encaissé', _formatAmount(summary['cash_in_total'])),
          ('Total décaissé', _formatAmount(summary['cash_out_total'])),
          ('Solde net des flux', _formatAmount(summary['cash_balance'])),
          ('Règlements enregistrés', _formatAmount(summary['payments_total'])),
        ];
      case _ReportType.receivables:
        return [
          ('Créances restantes', _formatAmount(summary['receivables_total'])),
          ('Factures à recouvrer', '${summary['open_receivables_count'] ?? 0}'),
          ('Ventes de l’exercice', _formatAmount(summary['sales_total'])),
          ('Montant encaissé', _formatAmount(summary['payments_total'])),
        ];
    }
  }

  List<(String, List<List<String>>)> _pdfSections() {
    switch (_selectedReport) {
      case _ReportType.overview:
        return [
          (
            'ÉVOLUTION MENSUELLE',
            [
              ['Mois', 'Commandes validées', 'Ventes', 'Encaissements'],
              ..._monthly.map(
                (month) => [
                  '${month['label']}',
                  '${month['orders_count'] ?? 0}',
                  _formatAmount(month['sales_total']),
                  _formatAmount(month['payments_total']),
                ],
              ),
            ],
          ),
        ];
      case _ReportType.activity:
        final statuses = Map<String, dynamic>.from(
          _report['order_statuses'] as Map? ?? {},
        );
        return [
          (
            'COMMANDES PAR ÉTAT',
            [
              ['État', 'Nombre'],
              ...statuses.entries.map(
                (entry) => [_orderStatusLabel(entry.key), '${entry.value}'],
              ),
            ],
          ),
          (
            'PRINCIPAUX CLIENTS',
            [
              ['Client', 'Commandes', 'Ventes', 'Reste à payer'],
              ..._topCustomers.map(
                (customer) => [
                  '${customer['name']}',
                  '${customer['orders_count'] ?? 0}',
                  _formatAmount(customer['sales_total']),
                  _formatAmount(customer['due_total']),
                ],
              ),
            ],
          ),
        ];
      case _ReportType.treasury:
        return [
          (
            'MOUVEMENTS MENSUELS',
            [
              ['Mois', 'Encaissements', 'Décaissements', 'Solde net'],
              ..._monthly.map(
                (month) => [
                  '${month['label']}',
                  _formatAmount(month['cash_in']),
                  _formatAmount(month['cash_out']),
                  _formatAmount(
                    (double.tryParse('${month['cash_in']}') ?? 0) -
                        (double.tryParse('${month['cash_out']}') ?? 0),
                  ),
                ],
              ),
            ],
          ),
          (
            'ENCAISSEMENTS PAR MODE DE PAIEMENT',
            [
              ['Mode de paiement', 'Nombre de règlements', 'Montant reçu'],
              ..._paymentMethods.map(
                (method) => [
                  _paymentMethodLabel(method['method']?.toString()),
                  '${method['payments_count'] ?? 0}',
                  _formatAmount(method['amount_total']),
                ],
              ),
            ],
          ),
        ];
      case _ReportType.receivables:
        final debtors = _topCustomers
            .where(
              (customer) =>
                  (double.tryParse('${customer['due_total']}') ?? 0) > 0,
            )
            .toList();
        return [
          (
            'SITUATION DES PRINCIPAUX CLIENTS DÉBITEURS',
            [
              ['Client', 'Commandes', 'Ventes', 'Reste à payer'],
              ...debtors.map(
                (customer) => [
                  '${customer['name']}',
                  '${customer['orders_count'] ?? 0}',
                  _formatAmount(customer['sales_total']),
                  _formatAmount(customer['due_total']),
                ],
              ),
            ],
          ),
        ];
    }
  }

  Future<void> _exportPdf({required bool print}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _buildPdf();
      final fiscalYear = Map<String, dynamic>.from(
        _report['fiscal_year'] as Map? ?? {},
      );
      final slug = _reportNames[_selectedReport]!
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'-+$'), '');
      final filename =
          'rapport-$slug-${fiscalYear['code'] ?? fiscalYear['id']}.pdf';

      if (print) {
        final printed = await Printing.layoutPdf(
          name: filename,
          format: PdfPageFormat.a4,
          onLayout: (_) async => bytes,
        );
        if (!printed) {
          throw StateError('L’impression du rapport a été annulée.');
        }
        if (mounted) _showMessage('Rapport transmis à l’impression.');
      } else {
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
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Impossible de générer le rapport : $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.rouge : AppColors.vert,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final selectedYear = _fiscalYears.where(
      (year) => year['id'] == _selectedFiscalYearId,
    );
    final reportYear = _report['fiscal_year'] is Map
        ? Map<String, dynamic>.from(_report['fiscal_year'] as Map)
        : <String, dynamic>{};

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.assessment_outlined,
                color: AppColors.bleu,
                size: 23,
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rapports de gestion',
                      style: TextStyle(
                        color: AppColors.bleu,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Synthèses financières et commerciales par exercice fiscal.',
                      style: TextStyle(color: AppColors.gris, fontSize: 11),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _selectedFiscalYearId,
                  decoration: const InputDecoration(
                    labelText: 'Exercice fiscal',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: _fiscalYears.map((year) {
                    final id = int.tryParse('${year['id']}');
                    return DropdownMenuItem(
                      value: id,
                      child: Text(
                        '${year['name'] ?? year['code'] ?? 'Exercice'}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _loading
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() => _selectedFiscalYearId = value);
                          _loadReport();
                        },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : _loadFiscalYears,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        if (_error != null)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppColors.rouge,
                    size: 32,
                  ),
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: AppColors.rouge)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loadFiscalYears,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          )
        else if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_fiscalYears.isEmpty)
          const Expanded(
            child: Center(
              child: Text(
                'Créez un exercice fiscal pour consulter ses rapports.',
                style: TextStyle(color: AppColors.gris),
              ),
            ),
          )
        else
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _ReportType.values.map((type) {
                              final selected = type == _selectedReport;
                              return InkWell(
                                onTap: () =>
                                    setState(() => _selectedReport = type),
                                child: Container(
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: selected
                                            ? AppColors.bleu
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    _reportNames[type]!,
                                    style: TextStyle(
                                      color: selected
                                          ? AppColors.bleu
                                          : AppColors.gris,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: _exporting
                            ? null
                            : () => _exportPdf(print: false),
                        icon: const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 17,
                        ),
                        label: const Text('Exporter PDF'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _exporting
                            ? null
                            : () => _exportPdf(print: true),
                        icon: _exporting
                            ? const SizedBox.square(
                                dimension: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.print_outlined, size: 17),
                        label: const Text('Imprimer'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                  child: Row(
                    children: [
                      Text(
                        '${reportYear['name'] ?? selectedYear.firstOrNull?['name'] ?? 'Exercice fiscal'}',
                        style: const TextStyle(
                          color: AppColors.bleu,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_formatDate(reportYear['start_date'])} — ${_formatDate(reportYear['end_date'])}',
                        style: const TextStyle(
                          color: AppColors.gris,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildMetricCards(),
                        const SizedBox(height: 14),
                        Expanded(child: _buildReportBody()),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMetricCards() {
    final metrics = _pdfMetrics();
    final icons = switch (_selectedReport) {
      _ReportType.overview => const [
        Icons.trending_up,
        Icons.receipt_long_outlined,
        Icons.payments_outlined,
        Icons.pending_actions_outlined,
      ],
      _ReportType.activity => const [
        Icons.shopping_bag_outlined,
        Icons.point_of_sale_outlined,
        Icons.shopping_cart_outlined,
        Icons.request_quote_outlined,
      ],
      _ReportType.treasury => const [
        Icons.south_west,
        Icons.north_east,
        Icons.account_balance_wallet_outlined,
        Icons.receipt_long_outlined,
      ],
      _ReportType.receivables => const [
        Icons.pending_actions_outlined,
        Icons.receipt_long_outlined,
        Icons.point_of_sale_outlined,
        Icons.payments_outlined,
      ],
    };

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: List.generate(metrics.length, (index) {
        final colors = [
          AppColors.bleu,
          AppColors.vert,
          AppColors.orange,
          AppColors.rouge,
        ];
        return SizedBox(
          width: 236,
          child: _MetricCard(
            label: metrics[index].$1,
            value: metrics[index].$2,
            icon: icons[index],
            color: colors[index],
          ),
        );
      }),
    );
  }

  Widget _buildReportBody() {
    switch (_selectedReport) {
      case _ReportType.overview:
        return _ReportTable(
          title: 'Évolution mensuelle',
          subtitle:
              'Ventes validées, nombre de commandes et sommes encaissées.',
          headers: const [
            'Mois',
            'Commandes',
            'Ventes réalisées',
            'Encaissements reçus',
          ],
          rows: _monthly
              .map(
                (month) => [
                  '${month['label']}',
                  '${month['orders_count'] ?? 0}',
                  _formatAmount(month['sales_total']),
                  _formatAmount(month['payments_total']),
                ],
              )
              .toList(),
        );
      case _ReportType.activity:
        final statuses = Map<String, dynamic>.from(
          _report['order_statuses'] as Map? ?? {},
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 1,
              child: _ReportTable(
                title: 'État des commandes',
                subtitle: 'Toutes les commandes de l’exercice, y compris les annulations.',
                headers: const ['Statut', 'Nombre'],
                rows: statuses.entries
                    .map(
                      (entry) => [
                        _orderStatusLabel(entry.key),
                        '${entry.value}',
                      ],
                    )
                    .toList(),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 2,
              child: _ReportTable(
                title: 'Principaux clients',
                subtitle: 'Classement selon le montant des commandes validées.',
                headers: const [
                  'Client',
                  'Commandes',
                  'Ventes',
                  'Reste à payer',
                ],
                rows: _topCustomers
                    .map(
                      (customer) => [
                        '${customer['name']}',
                        '${customer['orders_count'] ?? 0}',
                        _formatAmount(customer['sales_total']),
                        _formatAmount(customer['due_total']),
                      ],
                    )
                    .toList(),
              ),
            ),
          ],
        );
      case _ReportType.treasury:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ReportTable(
                title: 'Mouvements mensuels de trésorerie',
                subtitle: 'Totaux calculés à partir du journal de trésorerie.',
                headers: const [
                  'Mois',
                  'Encaissements',
                  'Décaissements',
                  'Solde net',
                ],
                rows: _monthly.map((month) {
                  final net =
                      (double.tryParse('${month['cash_in']}') ?? 0) -
                      (double.tryParse('${month['cash_out']}') ?? 0);
                  return [
                    '${month['label']}',
                    _formatAmount(month['cash_in']),
                    _formatAmount(month['cash_out']),
                    _formatAmount(net),
                  ];
                }).toList(),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _ReportTable(
                title: 'Encaissements par mode de paiement',
                subtitle:
                    'Montants associés aux paiements clients enregistrés.',
                headers: const ['Mode de paiement', 'Nombre', 'Montant reçu'],
                rows: _paymentMethods
                    .map(
                      (method) => [
                        _paymentMethodLabel(method['method']?.toString()),
                        '${method['payments_count'] ?? 0}',
                        _formatAmount(method['amount_total']),
                      ],
                    )
                    .toList(),
              ),
            ),
          ],
        );
      case _ReportType.receivables:
        final debtors = _topCustomers
            .where(
              (customer) =>
                  (double.tryParse('${customer['due_total']}') ?? 0) > 0,
            )
            .toList();
        return _ReportTable(
          title: 'Clients avec un solde à recouvrer',
          subtitle: 'Classement des clients dont les commandes comportent encore un reste à payer.',
          headers: const [
            'Client',
            'Commandes',
            'Montant vendu',
            'Reste à payer',
          ],
          rows: debtors
              .map(
                (customer) => [
                  '${customer['name']}',
                  '${customer['orders_count'] ?? 0}',
                  _formatAmount(customer['sales_total']),
                  _formatAmount(customer['due_total']),
                ],
              )
              .toList(),
          emptyMessage:
              'Aucune créance client n’est enregistrée pour cet exercice.',
        );
    }
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    height: 105,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.bord),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.gris, fontSize: 10),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReportTable extends StatelessWidget {
  const _ReportTable({
    required this.title,
    required this.subtitle,
    required this.headers,
    required this.rows,
    this.emptyMessage = 'Aucune opération enregistrée pour cet exercice.',
  });

  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<String>> rows;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 15, 17, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.bleu,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.gris, fontSize: 10),
              ),
            ],
          ),
        ),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            color: Color(0xFFF4F6F8),
            border: Border(
              top: BorderSide(color: AppColors.bord),
              bottom: BorderSide(color: AppColors.bord),
            ),
          ),
          child: Row(
            children: headers
                .map(
                  (header) => Expanded(
                    child: Text(
                      header,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.gris,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (rows.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  emptyMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.gris, fontSize: 11),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (context, index) =>
                  const Divider(height: 1, color: AppColors.bord),
              itemBuilder: (context, rowIndex) {
                final row = rows[rowIndex];
                return Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  color: rowIndex.isEven
                      ? Colors.white
                      : const Color(0xFFFAFBFC),
                  child: Row(
                    children: List.generate(
                      headers.length,
                      (index) => Expanded(
                        child: Text(
                          index < row.length ? row[index] : '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.texte,
                            fontSize: 10,
                            fontWeight: index == row.length - 1
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    ),
  );
}
