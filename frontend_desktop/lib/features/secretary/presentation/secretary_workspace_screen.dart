import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:excel_community/excel_community.dart' as xlsx;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/app_preferences.dart';
import '../../../core/state/auth_state.dart';
import '../../../core/utils/receipt_pdf_format.dart';
import '../../../models/customer.dart';
import '../../../models/product.dart';
import '../../admin/presentation/settings_screen.dart';
import '../../admin/presentation/settings_access_gate.dart';
import '../../communications/presentation/communications_entry_button.dart';
import 'file_transfer_workspace.dart';
import 'widgets/cashier_numeric_keypad.dart';

const double _productCategoryPriceGap = 4;

const _cashierPaymentOptions = [
  _CashierPaymentOption(
    key: 'cash',
    label: 'Espèces',
    buttonLabel: 'Espèces',
    icon: LucideIcons.banknote,
  ),
  _CashierPaymentOption(
    key: 'mobile_money',
    label: 'Mobile Money',
    buttonLabel: 'Mobile',
    icon: LucideIcons.smartphone,
  ),
  _CashierPaymentOption(
    key: 'card',
    label: 'Carte bancaire',
    buttonLabel: 'Carte',
    icon: LucideIcons.creditCard,
  ),
  _CashierPaymentOption(
    key: 'bank_transfer',
    label: 'Virement bancaire',
    buttonLabel: 'Virement',
    icon: LucideIcons.landmark,
  ),
  _CashierPaymentOption(
    key: 'check',
    label: 'Chèque',
    buttonLabel: 'Chèque',
    icon: LucideIcons.receiptText,
  ),
  _CashierPaymentOption(
    key: 'credit',
    label: 'Crédit client',
    buttonLabel: 'Crédit',
    icon: LucideIcons.fileText,
  ),
];

class SecretaryWorkspaceScreen extends StatefulWidget {
  const SecretaryWorkspaceScreen({super.key});

  @override
  State<SecretaryWorkspaceScreen> createState() =>
      _SecretaryWorkspaceScreenState();
}

class _SecretaryWorkspaceScreenState extends State<SecretaryWorkspaceScreen> {
  static const int _sessionHistoryPageSize = 3;
  static const List<String> _majorBurkinabeCities = [
    'Banfora',
    'Bittou',
    'Bobo-Dioulasso',
    'Dédougou',
    'Djibo',
    'Dori',
    "Fada N'Gourma",
    'Garango',
    'Gaoua',
    'Gourcy',
    'Houndé',
    'Kaya',
    'Kombissiri',
    'Kongoussi',
    'Koudougou',
    'Koupéla',
    'Léo',
    'Manga',
    'Niangoloko',
    'Nouna',
    'Orodara',
    'Ouagadougou',
    'Ouahigouya',
    'Pouytenga',
    'Réo',
    'Tenkodogo',
    'Titao',
    'Yako',
    'Ziniaré',
    'Zorgho',
  ];

  final _api = ApiClient();
  final _moneyFormat = NumberFormat('#,##0', 'fr_FR');
  final _productSearchController = TextEditingController();
  final _clientNameController = TextEditingController();
  final _clientPhoneController = TextEditingController();
  final _clientEmailController = TextEditingController();
  final _clientIfuController = TextEditingController();
  final _clientAddressController = TextEditingController();
  final _clientCityController = TextEditingController();
  final _clientCityFocusNode = FocusNode();
  final _clientNotesController = TextEditingController();
  final _discountController = TextEditingController();
  final _drawerCustomerSearchController = TextEditingController();
  final _drawerDiscountController = TextEditingController();
  final _drawerPaymentAmountController = TextEditingController();
  final _drawerQuantityController = TextEditingController();
  final _drawerLengthController = TextEditingController();
  final _drawerWidthController = TextEditingController();
  Timer? _previewTimer;
  Timer? _paymentPreviewTimer;
  TextEditingController? _toolbarController;
  TextEditingValue? _toolbarLastValue;
  DateTime? _lastTextEditAt;
  bool _applyingUndoRedo = false;

  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  List<Customer> _customers = [];
  List<Customer> _inactiveCustomers = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _inquiries = [];
  List<Map<String, dynamic>> _pendingOrders = [];
  List<Map<String, dynamic>> _sessionHistory = [];
  Map<String, dynamic>? _sessionHistorySession;
  Map<String, dynamic> _dashboard = {};
  Map<String, dynamic>? _receipt;
  PrintPreferences _printPreferences = const PrintPreferences(
    printerUrl: null,
    paperSize: '80mm',
    copies: 1,
    autoPrint: false,
  );
  Map<String, bool> _paymentMethods = {
    'cash': false,
    'mobile_money': true,
    'card': true,
    'bank_transfer': true,
    'check': true,
    'credit': true,
  };
  Map<String, dynamic> _totals = {};
  Map<String, dynamic>? _currentSession;
  Map<String, dynamic>? _selectedDetails;
  Customer? _selectedCustomer;
  Product? _selectedProduct;
  final List<_TicketLine> _ticket = [];

  String _view = 'caisse';
  String _clientType = 'entreprise';
  String _productSearch = '';
  String? _cashierPanel;
  String? _selectedPaymentMethod;
  String? _previewError;
  String? _loadError;
  String _customerSearch = '';
  int? _activeDraftId;
  int? _lastCompletedOrderId;
  final Set<int> _selectedCustomerIds = {};
  final Set<int> _selectedProductIds = {};
  final List<_UndoRedoEntry> _undoHistory = [];
  final List<_UndoRedoEntry> _redoHistory = [];
  int _previewRequestId = 0;
  int _sessionHistoryPage = 1;
  int _sessionHistoryLastPage = 1;
  int? _hoveredProductId;
  int? _quoteCustomerId;
  int? _quoteProductId;
  int? _editingLineIndex;
  Customer? _clientBeingEdited;
  int _editingDimensionField = 0;
  bool _activeDraftDirty = false;
  bool _showInactiveCustomers = false;
  bool _toolbarCanCopy = false;
  bool _toolbarCanPaste = false;
  bool _toolbarCanUndo = false;
  bool _toolbarCanRedo = false;
  bool _isInWorkspace = false;
  bool _loadingSession = true;
  bool _loadingSessionPage = false;
  bool _loadingData = false;
  bool _loadingSessionHistory = false;
  bool _loadingReceipt = false;
  bool _loadingSaleEditor = false;
  bool _printingReceipt = false;
  bool _printingSessionReport = false;
  bool _calculatingPayment = false;
  bool _saving = false;
  bool _canCloseSession = false;

  @override
  void initState() {
    super.initState();
    AppPreferences.printSettings.addListener(_syncPrintPreferences);
    FocusManager.instance.addListener(_syncToolbarEditor);
    _loadSessionStatus();
    _loadPrintPreferences();
  }

  Future<void> _loadPrintPreferences() async {
    try {
      await AppPreferences.loadPrintPreferences();
    } catch (error) {
      _showMessage(
        'Impossible de charger les préférences d’impression : $error',
        isError: true,
      );
    }
  }

  void _syncPrintPreferences() {
    final preferences = AppPreferences.printSettings.value;
    if (mounted && preferences != null) {
      setState(() => _printPreferences = preferences);
    }
  }

  EditableTextState? _focusedEditableText() {
    return FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>();
  }

  void _syncToolbarEditor() {
    final controller = _focusedEditableText()?.widget.controller;
    if (!identical(controller, _toolbarController)) {
      _toolbarController?.removeListener(_updateToolbarAvailability);
      _toolbarController = controller;
      _toolbarController?.addListener(_updateToolbarAvailability);
      _toolbarLastValue = controller?.value;
      _lastTextEditAt = null;
    }
    _updateToolbarAvailability();
  }

  void _updateToolbarAvailability() {
    final editor = _focusedEditableText();
    final controller = editor?.widget.controller;
    final value = controller?.value;
    final previousValue = _toolbarLastValue;
    if (!_applyingUndoRedo &&
        controller != null &&
        identical(controller, _toolbarController) &&
        previousValue != null &&
        previousValue.text != value!.text) {
      _recordTextEdit(controller, previousValue, value);
    }
    _toolbarLastValue = value;
    final selection = controller?.selection;
    final canCopy =
        controller != null &&
        selection != null &&
        selection.isValid &&
        !selection.isCollapsed &&
        selection.start >= 0 &&
        selection.end <= controller.text.length;
    final canPaste = editor != null && !editor.widget.readOnly;
    final canUndo = _undoHistory.isNotEmpty;
    final canRedo = _redoHistory.isNotEmpty;
    if (!mounted ||
        (canCopy == _toolbarCanCopy &&
            canPaste == _toolbarCanPaste &&
            canUndo == _toolbarCanUndo &&
            canRedo == _toolbarCanRedo)) {
      return;
    }
    setState(() {
      _toolbarCanCopy = canCopy;
      _toolbarCanPaste = canPaste;
      _toolbarCanUndo = canUndo;
      _toolbarCanRedo = canRedo;
    });
  }

  void _recordTextEdit(
    TextEditingController controller,
    TextEditingValue before,
    TextEditingValue after,
  ) {
    if (!_isWorkspaceTextController(controller)) return;
    final now = DateTime.now();
    final previous = _undoHistory.isEmpty ? null : _undoHistory.last;
    if (previous != null &&
        identical(previous.textController, controller) &&
        _lastTextEditAt != null &&
        now.difference(_lastTextEditAt!) <= const Duration(milliseconds: 700)) {
      previous.afterText = after;
    } else {
      _undoHistory.add(_UndoRedoEntry.forText(controller, before, after));
      if (_undoHistory.length > 5) _undoHistory.removeAt(0);
    }
    _lastTextEditAt = now;
    _redoHistory.clear();
    _updateUndoRedoButtons();
  }

  void _recordLocalUndo(VoidCallback undo, VoidCallback redo) {
    _undoHistory.add(_UndoRedoEntry(undo: undo, redo: redo));
    if (_undoHistory.length > 5) _undoHistory.removeAt(0);
    _redoHistory.clear();
    _lastTextEditAt = null;
    _updateUndoRedoButtons();
  }

  void _updateUndoRedoButtons() {
    if (!mounted) return;
    final canUndo = _undoHistory.isNotEmpty;
    final canRedo = _redoHistory.isNotEmpty;
    if (canUndo == _toolbarCanUndo && canRedo == _toolbarCanRedo) return;
    setState(() {
      _toolbarCanUndo = canUndo;
      _toolbarCanRedo = canRedo;
    });
  }

  void _undoLocalChange() {
    if (_undoHistory.isEmpty) return;
    final entry = _undoHistory.removeLast();
    _applyingUndoRedo = true;
    try {
      entry.undo();
    } finally {
      _applyingUndoRedo = false;
    }
    _redoHistory.add(entry);
    _lastTextEditAt = null;
    _syncToolbarEditor();
    _updateUndoRedoButtons();
  }

  void _redoLocalChange() {
    if (_redoHistory.isEmpty) return;
    final entry = _redoHistory.removeLast();
    _applyingUndoRedo = true;
    try {
      entry.redo();
    } finally {
      _applyingUndoRedo = false;
    }
    _undoHistory.add(entry);
    _lastTextEditAt = null;
    _syncToolbarEditor();
    _updateUndoRedoButtons();
  }

  void _clearUndoHistory() {
    _undoHistory.clear();
    _redoHistory.clear();
    _lastTextEditAt = null;
    _updateUndoRedoButtons();
  }

  _TicketSnapshot _captureTicketSnapshot() {
    return _TicketSnapshot(
      lines: _ticket.map((line) => line.copy()).toList(),
      selectedCustomer: _selectedCustomer,
      discount: _discountController.text,
      activeDraftId: _activeDraftId,
      activeDraftDirty: _activeDraftDirty,
    );
  }

  void _recordTicketChange(_TicketSnapshot before) {
    final after = _captureTicketSnapshot();
    _recordLocalUndo(
      () => _restoreTicketSnapshot(before),
      () => _restoreTicketSnapshot(after),
    );
  }

  void _restoreTicketSnapshot(_TicketSnapshot snapshot) {
    setState(() {
      _ticket
        ..clear()
        ..addAll(snapshot.lines.map((line) => line.copy()));
      _selectedCustomer = snapshot.selectedCustomer;
      _discountController.text = snapshot.discount;
      _activeDraftId = snapshot.activeDraftId;
      _activeDraftDirty = snapshot.activeDraftDirty;
      _cashierPanel = null;
      _editingLineIndex = null;
    });
    _queuePreview();
  }

  bool _isWorkspaceTextController(TextEditingController controller) {
    return identical(controller, _productSearchController) ||
        identical(controller, _clientNameController) ||
        identical(controller, _clientPhoneController) ||
        identical(controller, _clientEmailController) ||
        identical(controller, _clientIfuController) ||
        identical(controller, _clientAddressController) ||
        identical(controller, _clientCityController) ||
        identical(controller, _clientNotesController) ||
        identical(controller, _discountController) ||
        identical(controller, _drawerCustomerSearchController) ||
        identical(controller, _drawerDiscountController) ||
        identical(controller, _drawerPaymentAmountController) ||
        identical(controller, _drawerQuantityController) ||
        identical(controller, _drawerLengthController) ||
        identical(controller, _drawerWidthController);
  }

  Future<void> _copyFocusedText() async {
    final controller = _focusedEditableText()?.widget.controller;
    final selection = controller?.selection;
    if (controller == null ||
        selection == null ||
        !selection.isValid ||
        selection.isCollapsed ||
        selection.end > controller.text.length) {
      return;
    }
    try {
      await Clipboard.setData(
        ClipboardData(
          text: controller.text.substring(selection.start, selection.end),
        ),
      );
    } catch (error) {
      _showMessage('Impossible de copier le texte : $error', isError: true);
    }
  }

  Future<void> _pasteIntoFocusedText() async {
    final editor = _focusedEditableText();
    if (editor == null || editor.widget.readOnly) return;
    final controller = editor.widget.controller;
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clipboard?.text;
      if (text == null || text.isEmpty) {
        _showMessage('Le presse-papiers ne contient aucun texte.');
        return;
      }
      final value = controller.value;
      final selection = value.selection;
      final start = selection.isValid ? selection.start : value.text.length;
      final end = selection.isValid ? selection.end : value.text.length;
      controller.value = value.copyWith(
        text: value.text.replaceRange(start, end, text),
        selection: TextSelection.collapsed(offset: start + text.length),
        composing: TextRange.empty,
      );
    } catch (error) {
      _showMessage('Impossible de coller le texte : $error', isError: true);
    }
  }

  @override
  void dispose() {
    AppPreferences.printSettings.removeListener(_syncPrintPreferences);
    FocusManager.instance.removeListener(_syncToolbarEditor);
    _toolbarController?.removeListener(_updateToolbarAvailability);
    _previewTimer?.cancel();
    _paymentPreviewTimer?.cancel();
    _productSearchController.dispose();
    _clientNameController.dispose();
    _clientPhoneController.dispose();
    _clientEmailController.dispose();
    _clientIfuController.dispose();
    _clientAddressController.dispose();
    _clientCityController.dispose();
    _clientCityFocusNode.dispose();
    _clientNotesController.dispose();
    _discountController.dispose();
    _drawerCustomerSearchController.dispose();
    _drawerDiscountController.dispose();
    _drawerPaymentAmountController.dispose();
    _drawerQuantityController.dispose();
    _drawerLengthController.dispose();
    _drawerWidthController.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  List<Map<String, dynamic>> _asMaps(dynamic value) {
    if (value is! Iterable) return [];
    return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  double _number(dynamic value) =>
      double.tryParse(value?.toString().replaceAll(',', '.') ?? '') ?? 0;

  String _money(dynamic value) => '${_moneyFormat.format(_number(value))} F';

  String _normalizeCitySearch(String value) {
    return value
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('ô', 'o')
        .replaceAll(RegExp(r"[\s'’\-]"), '');
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(date);
  }

  String get _userName => AuthState().currentUser?.name ?? 'Utilisateur';

  String get _userRole {
    switch (AuthState().currentUser?.role) {
      case 'admin':
        return 'Administrateur';
      case 'secretary':
        return 'Secrétaire';
      default:
        return 'Utilisateur';
    }
  }

  List<_CashierPaymentOption> get _availablePaymentMethods =>
      _cashierPaymentOptions
          .where((option) => _paymentMethods[option.key] == true)
          .toList();

  TextEditingController get _activeDimensionController =>
      _editingDimensionField == 0
      ? _drawerLengthController
      : _drawerWidthController;

  Future<void> _loadSessionStatus({
    int historyPage = 1,
    bool isPageChange = false,
  }) async {
    setState(() {
      if (isPageChange) {
        _loadingSessionPage = true;
      } else {
        _loadingSession = true;
      }
      _loadError = null;
    });
    try {
      final url = Uri.parse(ApiEndpoints.secretarySessionStatus)
          .replace(
            queryParameters: {
              'history_page': '$historyPage',
              'per_page': '$_sessionHistoryPageSize',
            },
          )
          .toString();
      final response = await _api.get(url);
      if (!mounted) return;
      final historyPagination = _asMap(response['history']);
      final currentPage =
          int.tryParse(historyPagination?['current_page']?.toString() ?? '') ??
          historyPage;
      final lastPage =
          int.tryParse(historyPagination?['last_page']?.toString() ?? '') ?? 1;
      setState(() {
        _currentSession = _asMap(response['current_session']);
        _sessionHistory = _asMaps(
          historyPagination?['data'] ?? response['history'],
        );
        _sessionHistoryPage = currentPage;
        _sessionHistoryLastPage = lastPage;
        _canCloseSession = response['can_close_manually'] == true;
        _loadingSession = false;
        _loadingSessionPage = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loadingSession = false;
        _loadingSessionPage = false;
      });
    }
  }

  Future<void> _startSession() async {
    await _runAction(() async {
      final response = await _api.post(ApiEndpoints.secretarySessionStart, {});
      setState(() {
        _currentSession = _asMap(response['session']);
        _canCloseSession = true;
        _isInWorkspace = true;
      });
      await _loadWorkspaceData();
    });
  }

  Future<void> _resumeSession() async {
    await _runAction(() async {
      final response = await _api.post(ApiEndpoints.secretarySessionResume, {});
      setState(() {
        _currentSession = _asMap(response['session']);
        _canCloseSession = true;
        _isInWorkspace = true;
      });
      await _loadWorkspaceData();
    });
  }

  Future<void> _closeSession() async {
    final saveReport = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clôturer la caisse ?'),
        content: const Text(
          'La session peut être clôturée à tout moment. Voulez-vous enregistrer son rapport en PDF ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Retour'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Clôturer sans rapport'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clôturer et enregistrer PDF'),
          ),
        ],
      ),
    );
    if (saveReport == null) return;

    await _runAction(() async {
      final response = await _api.post(ApiEndpoints.secretarySessionClose, {});
      final closedSession = _asMap(response['session']);
      setState(() {
        _currentSession = null;
        _canCloseSession = false;
        _isInWorkspace = false;
        _view = 'caisse';
      });
      await _loadSessionStatus();
      if (saveReport) {
        final reportSession = closedSession;
        if (reportSession == null) {
          throw StateError(
            'La session clôturée est introuvable pour le rapport.',
          );
        }
        await _printSessionReport(reportSession, saveAsPdf: true);
      }
    });
  }

  Future<void> _logout() async {
    await _api.post(ApiEndpoints.logout, {});
    AuthState().logout();
  }

  Future<void> _loadWorkspaceData() async {
    setState(() {
      _loadingData = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object>([
        _api.get(ApiEndpoints.secretaryProducts),
        _loadAllCustomers(),
        _api.get(ApiEndpoints.secretaryDashboard),
      ]);
      if (!mounted) return;
      final productResponse = results[0] as Map<String, dynamic>;
      final dashboard = results[2] as Map<String, dynamic>;
      final paymentMethods = _asMap(dashboard['payment_methods']);
      setState(() {
        _categories = _asMaps(productResponse['categories'])
            .map(ProductCategory.fromJson)
            .toList();
        _products = _asMaps(productResponse['products'])
            .map(Product.fromJson)
            .toList();
        _customers = results[1] as List<Customer>;
        _dashboard = dashboard;
        if (paymentMethods != null) {
          _paymentMethods = paymentMethods.map(
            (key, value) => MapEntry(key, value == true),
          );
        }
        _loadingData = false;
      });
      _queuePreview();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loadingData = false;
      });
    }
  }

  Future<List<Customer>> _loadAllCustomers({bool inactiveOnly = false}) async {
    final customers = <Customer>[];
    var page = 1;
    var lastPage = 1;

    do {
      final uri = Uri.parse(ApiEndpoints.secretaryCustomers).replace(
        queryParameters: {
          'per_page': '100',
          'page': '$page',
          if (inactiveOnly) 'inactive': '1',
        },
      );
      final response = await _api.get(uri.toString());
      final pagination = _asMap(response['customers']);
      if (pagination == null) {
        throw StateError('La réponse de la liste des clients est invalide.');
      }
      customers.addAll(
        ApiClient.extractList(response, 'customers').whereType<Map>().map(
          (item) => Customer.fromJson(Map<String, dynamic>.from(item)),
        ),
      );
      final parsedLastPage = int.tryParse(
        pagination['last_page']?.toString() ?? '',
      );
      if (parsedLastPage == null || parsedLastPage < 1) {
        throw StateError('La pagination de la liste des clients est invalide.');
      }
      lastPage = parsedLastPage;
      page++;
    } while (page <= lastPage);

    return customers;
  }

  Future<void> _loadViewData() async {
    if (_view == 'historique-ventes' && mounted) {
      setState(() => _loadingSessionHistory = true);
    }
    try {
      if (_view == 'documents') {
        final responses = await Future.wait([
          _api.get(ApiEndpoints.secretaryOrders),
          _api.get(ApiEndpoints.secretaryInquiries),
        ]);
        if (!mounted) return;
        setState(() {
          _orders = ApiClient.extractList(
            responses[0],
            'orders',
          ).whereType<Map>().map(Map<String, dynamic>.from).toList();
          _inquiries = ApiClient.extractList(
            responses[1],
            'inquiries',
          ).whereType<Map>().map(Map<String, dynamic>.from).toList();
        });
      } else if (_view == 'clients') {
        final customers = await _loadAllCustomers(
          inactiveOnly: _showInactiveCustomers,
        );
        if (!mounted) return;
        setState(() {
          if (_showInactiveCustomers) {
            _inactiveCustomers = customers;
          } else {
            _customers = customers;
          }
        });
      } else if (_view == 'produits') {
        final response = await _api.get(ApiEndpoints.secretaryProducts);
        if (!mounted) return;
        setState(() {
          _products = _asMaps(response['products'])
              .map(Product.fromJson)
              .toList();
        });
      } else if (_view == 'vente-attente') {
        final uri = Uri.parse(ApiEndpoints.secretaryOrders)
            .replace(queryParameters: {'status': 'draft'});
        final response = await _api.get(uri.toString());
        if (!mounted) return;
        setState(() {
          _pendingOrders = ApiClient.extractList(
            response,
            'orders',
          ).whereType<Map>().map(Map<String, dynamic>.from).toList();
        });
      } else if (_view == 'historique-ventes') {
        final sessionId = int.tryParse(
          _sessionHistorySession?['id']?.toString() ?? '',
        );
        final endpoint = sessionId == null
            ? ApiEndpoints.secretaryOrders
            : ApiEndpoints.secretarySessionOrders(sessionId);
        final sales = <Map<String, dynamic>>[];
        var page = 1;
        var lastPage = 1;
        do {
          final uri = Uri.parse(endpoint)
              .replace(queryParameters: {'per_page': '100', 'page': '$page'});
          final response = await _api.get(uri.toString());
          final paginatedOrders = _asMap(response['orders']);
          sales.addAll(
            ApiClient.extractList(
              response,
              'orders',
            ).whereType<Map>().map(Map<String, dynamic>.from),
          );
          lastPage =
              int.tryParse(paginatedOrders?['last_page']?.toString() ?? '') ??
              page;
          page++;
        } while (page <= lastPage);
        if (!mounted) return;
        setState(() {
          _orders = sales;
          _loadingSessionHistory = false;
        });
      }
    } catch (error) {
      if (_view == 'historique-ventes' && mounted) {
        setState(() => _loadingSessionHistory = false);
      }
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _refreshSalesViews() async {
    if (_isInWorkspace) await _loadWorkspaceData();
    await _loadViewData();
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.rouge : AppColors.vert,
        ),
      );
  }

  Future<void> _selectView(
    String view, {
    Map<String, dynamic>? sessionHistory,
  }) async {
    if (view == 'parametres' && !await SettingsAccessGate.request(context)) {
      return;
    }
    if (!mounted) return;
    if (view != 'parametres') AuthState().lockSettings();
    _clearUndoHistory();
    _paymentPreviewTimer?.cancel();
    setState(() {
      _view = view;
      _sessionHistorySession = sessionHistory;
      _cashierPanel = null;
      _calculatingPayment = false;
      if (view != 'clients') _selectedCustomerIds.clear();
      if (view != 'produits') _selectedProductIds.clear();
      if (view != 'ticket-preview') _receipt = null;
      _selectedDetails = null;
      _selectedCustomer = null;
      _selectedProduct = null;
    });
    _loadViewData();
  }

  List<Product> get _visibleProducts {
    final query = _productSearch.trim().toLowerCase();
    return _products.where((product) {
      return product.name.toLowerCase().contains(query) ||
          product.code.toLowerCase().contains(query);
    }).toList();
  }

  Map<String, dynamic> _ticketPayload({Map<String, dynamic>? payment}) {
    final discountText = _discountController.text.trim().replaceAll(',', '.');
    return {
      if (_selectedCustomer != null) 'customer_id': _selectedCustomer!.id,
      'discount_amount': discountText.isEmpty
          ? 0
          : double.tryParse(discountText) ?? discountText,
      'items': _ticket.map((line) {
        return {
          'product_id': line.productId,
          'designation': line.name,
          'unit': line.unit,
          'quantity': line.quantity,
          'length': line.length,
          'width': line.width,
          'unit_price': line.unitPrice,
          'tax_rate': line.taxRate,
          'discount_amount': 0,
        };
      }).toList(),
      'payment': ?payment,
    };
  }

  void _queuePreview({String? received, String method = 'cash'}) {
    _previewTimer?.cancel();
    final requestId = ++_previewRequestId;
    if (_ticket.isEmpty) {
      setState(() {
        _totals = {};
        _previewError = null;
      });
      return;
    }
    _previewTimer = Timer(const Duration(milliseconds: 220), () {
      _loadPreview(requestId, received: received, method: method);
    });
  }

  Future<void> _loadPreview(
    int requestId, {
    String? received,
    String method = 'cash',
  }) async {
    final body = _ticketPayload();
    if (received != null) {
      body['payment'] = {
        'method': method,
        'amount': _totals['total_amount'] ?? 0,
        'amount_received': received,
      };
    }
    try {
      final response = await _api.post(
        ApiEndpoints.secretaryOrderPreview,
        body,
      );
      if (!mounted || requestId != _previewRequestId) return;
      setState(() {
        _totals = _asMap(response['totals']) ?? {};
        _previewError = null;
      });
    } catch (error) {
      if (!mounted || requestId != _previewRequestId) return;
      setState(() => _previewError = error.toString());
    }
  }

  void _addProduct(Product product) {
    final before = _captureTicketSnapshot();
    int? dimensionLineIndex;
    setState(() {
      final line = _TicketLine.fromProduct(product);
      if (_activeDraftId != null) _activeDraftDirty = true;
      if (!product.allowDimensions) {
        final existing = _ticket.indexWhere(
          (item) => item.productId == product.id,
        );
        if (existing >= 0) {
          _ticket[existing].quantity += 1;
        } else {
          _ticket.add(line);
        }
      } else {
        _ticket.add(line);
        if (product.lengthField || product.widthField) {
          dimensionLineIndex = _ticket.length - 1;
        }
      }
    });
    _recordTicketChange(before);
    final addedDimensionLineIndex = dimensionLineIndex;
    if (addedDimensionLineIndex != null) {
      _editLine(addedDimensionLineIndex);
    }
    _queuePreview();
  }

  void _changeQuantity(int index, double delta) {
    if (_ticket[index].isDimensionLine) return;
    final before = _captureTicketSnapshot();
    setState(() {
      _ticket[index].quantity += delta;
      if (_activeDraftId != null) _activeDraftDirty = true;
      if (_ticket[index].quantity <= 0) _ticket.removeAt(index);
    });
    _recordTicketChange(before);
    _queuePreview();
  }

  Future<void> _removeTicketLine(int index) async {
    if (index < 0 || index >= _ticket.length) return;
    final line = _ticket[index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Retirer cet article du ticket ?'),
        content: Text('Voulez-vous retirer « ${line.name} » du ticket ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Garder'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final currentIndex = _ticket.indexOf(line);
    if (currentIndex < 0) return;
    final before = _captureTicketSnapshot();
    setState(() {
      _ticket.removeAt(currentIndex);
      if (_activeDraftId != null) _activeDraftDirty = true;
    });
    _recordTicketChange(before);
    _queuePreview();
  }

  void _editLine(int index) {
    final line = _ticket[index];
    if (line.isDimensionLine &&
        !line.showsLengthField &&
        !line.showsWidthField) {
      return;
    }
    _editingLineIndex = index;
    _drawerQuantityController.text = line.quantity.toString();
    _drawerLengthController.text = line.length?.toString() ?? '';
    _drawerWidthController.text = line.width?.toString() ?? '';
    _editingDimensionField = line.showsLengthField ? 0 : 1;
    setState(() {
      _cashierPanel = 'edit-line';
    });
  }

  void _applyLineEdit() {
    final index = _editingLineIndex;
    if (index == null || index >= _ticket.length) return;
    final before = _captureTicketSnapshot();
    final line = _ticket[index];
    setState(() {
      if (line.isDimensionLine) {
        if (line.showsLengthField) {
          line.length = _number(_drawerLengthController.text);
        }
        if (line.showsWidthField) {
          line.width = _number(_drawerWidthController.text);
        }
      } else {
        line.quantity = _number(_drawerQuantityController.text);
      }
      if (_activeDraftId != null) _activeDraftDirty = true;
      _cashierPanel = null;
      _editingLineIndex = null;
    });
    _recordTicketChange(before);
    _queuePreview();
  }

  void _selectCustomer() {
    _drawerCustomerSearchController.clear();
    setState(() {
      _customerSearch = '';
      _cashierPanel = 'customer';
    });
  }

  void _editDiscount() {
    _drawerDiscountController.text = _discountController.text;
    setState(() => _cashierPanel = 'discount');
  }

  void _applyDiscount() {
    final before = _captureTicketSnapshot();
    _discountController.text = _drawerDiscountController.text;
    if (_activeDraftId != null) _activeDraftDirty = true;
    _closeCashierPanel();
    _recordTicketChange(before);
    _queuePreview();
  }

  Future<void> _holdTicket() async {
    if (_ticket.isEmpty || _activeDraftId != null) return;
    await _runAction(() async {
      final response = await _api.post(
        ApiEndpoints.secretaryOrderHold,
        _ticketPayload(),
      );
      final order = _asMap(response['order']) ?? {};
      _clearTicket();
      _showMessage('Ticket ${order['order_number'] ?? ''} mis en attente.');
    });
  }

  Future<void> _savePendingDraft() async {
    final orderId = _activeDraftId;
    if (orderId == null || !_activeDraftDirty || _ticket.isEmpty) return;

    final clearAfterSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enregistrer la vente en attente ?'),
        content: const Text(
          'Les modifications seront enregistrées dans cette vente en attente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Retour'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Sauvegarder seulement'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sauvegarder et vider'),
          ),
        ],
      ),
    );
    if (clearAfterSave == null) return;

    await _runAction(() async {
      await _api.put(
        ApiEndpoints.secretaryOrderDraft(orderId),
        _ticketPayload(),
      );
      _clearUndoHistory();
      if (clearAfterSave) {
        _clearTicket();
      } else {
        setState(() => _activeDraftDirty = false);
      }
      _showMessage('Vente en attente enregistrée.');
    });
  }

  Future<void> _resumePending(Map<String, dynamic> pending) async {
    final id = int.tryParse(pending['id']?.toString() ?? '');
    if (id == null) return;
    await _runAction(() async {
      final response = await _api.post(
        ApiEndpoints.secretaryOrderResume(id),
        {},
      );
      _clearUndoHistory();
      final order = _asMap(response['order']) ?? {};
      final items = _asMaps(order['items']);
      final lines = <_TicketLine>[];
      for (final item in items) {
        final productId = int.tryParse(item['product_id']?.toString() ?? '');
        final product = _products.where((p) => p.id == productId).firstOrNull;
        lines.add(
          _TicketLine(
            productId: productId,
            name: item['designation']?.toString() ?? product?.name ?? 'Article',
            unit: item['unit']?.toString() ?? product?.unit ?? 'unité',
            unitPrice: _number(item['unit_price']),
            taxRate: _number(item['tax_rate']),
            quantity: _number(item['quantity']),
            length: item['length'] == null ? null : _number(item['length']),
            width: item['width'] == null ? null : _number(item['width']),
            isDimensionLine:
                product?.allowDimensions == true ||
                item['length'] != null ||
                item['width'] != null,
            lengthField: product?.lengthField ?? true,
            widthField: product?.widthField ?? true,
            lengthLabel: product?.lengthLabel ?? 'Longueur (m)',
            widthLabel: product?.widthLabel ?? 'Largeur (m)',
          ),
        );
      }
      setState(() {
        _ticket
          ..clear()
          ..addAll(lines);
        _activeDraftId = id;
        _activeDraftDirty = false;
        _selectedCustomer = order['customer'] == null
            ? null
            : Customer.fromJson(_asMap(order['customer'])!);
        _discountController.text =
            order['order_discount_amount']?.toString() ?? '';
        _view = 'caisse';
      });
      _queuePreview();
    });
  }

  Future<void> _cancelTicket() async {
    if (_ticket.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: const Text('Annuler le ticket'),
        content: const Text('Voulez-vous vraiment annuler ce ticket ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Non'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rouge),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runAction(() async {
      if (_activeDraftId != null) {
        await _api.patch(ApiEndpoints.secretaryOrderStatus(_activeDraftId!), {
          'status': 'cancelled',
        });
      }
      _clearTicket();
    });
  }

  void _clearTicket() {
    _clearUndoHistory();
    setState(() {
      _ticket.clear();
      _selectedCustomer = null;
      _activeDraftId = null;
      _activeDraftDirty = false;
      _discountController.clear();
      _totals = {};
      _previewError = null;
    });
  }

  Future<void> _openPayment([String? method]) async {
    if (_ticket.isEmpty || _saving) return;
    _previewTimer?.cancel();
    final requestId = ++_previewRequestId;
    await _loadPreview(requestId);
    if (!mounted || requestId != _previewRequestId) return;
    if (_previewError != null || _totals['total_amount'] == null) {
      _showMessage(
        _previewError ?? 'Impossible de calculer le total du ticket.',
        isError: true,
      );
      return;
    }

    final methods = _availablePaymentMethods;
    if (methods.isEmpty) {
      _showMessage('Aucun mode de paiement actif.', isError: true);
      return;
    }
    _drawerPaymentAmountController.text =
        _totals['total_amount']?.toString() ?? '';
    setState(() {
      _calculatingPayment = false;
      _selectedPaymentMethod = methods.any((option) => option.key == method)
          ? method
          : (_selectedPaymentMethod != null &&
                    methods.any(
                      (option) => option.key == _selectedPaymentMethod,
                    )
                ? _selectedPaymentMethod
                : methods.first.key);
      _cashierPanel = 'payment';
    });
  }

  void _refreshPaymentPreview(String received) {
    final method = _selectedPaymentMethod;
    if (method == null) return;
    _paymentPreviewTimer?.cancel();
    setState(() => _calculatingPayment = true);
    _paymentPreviewTimer = Timer(const Duration(milliseconds: 250), () async {
      final requestId = ++_previewRequestId;
      try {
        await _loadPreview(requestId, received: received, method: method);
      } finally {
        if (mounted) setState(() => _calculatingPayment = false);
      }
    });
  }

  void _closeCashierPanel() {
    _paymentPreviewTimer?.cancel();
    setState(() {
      _cashierPanel = null;
      _calculatingPayment = false;
    });
  }

  String _paymentLabel(String method) {
    return _cashierPaymentOptions
            .where((option) => option.key == method)
            .firstOrNull
            ?.label ??
        method;
  }

  Future<void> _confirmPayment(String method, String receivedText) async {
    await _runAction(() async {
      final payment = {
        'method': method,
        'payment_method': method,
        'amount': _totals['total_amount'],
        'amount_received': receivedText,
      };
      Map<String, dynamic> response;
      if (_activeDraftId != null) {
        await _api.put(
          ApiEndpoints.secretaryOrderDraft(_activeDraftId!),
          _ticketPayload(),
        );
        response = await _api.post(
          ApiEndpoints.secretaryOrderPayment(_activeDraftId!),
          payment,
        );
      } else {
        final body = _ticketPayload(payment: payment);
        response = await _api.post(ApiEndpoints.secretaryOrders, body);
      }

      final order = _asMap(response['order']) ?? {};
      final orderId = int.tryParse(order['id']?.toString() ?? '');
      if (orderId == null) {
        throw StateError(
          'La vente est enregistrée, mais son numéro est absent.',
        );
      }
      _lastCompletedOrderId = orderId;

      Map<String, dynamic>? receipt;
      var receiptError = '';
      try {
        final receiptResponse = await _api.get(
          ApiEndpoints.secretaryReceipt(orderId),
        );
        receipt = _asMap(receiptResponse['receipt']);
        if (receipt == null) {
          throw const FormatException('Le reçu reçu du serveur est invalide.');
        }
      } catch (error) {
        receiptError = error.toString();
      }

      _clearTicket();
      setState(() {
        _cashierPanel = null;
        _receipt = receipt;
        _view = receipt == null ? 'caisse' : 'ticket-preview';
      });
      _showMessage(
        receipt == null
            ? 'Vente enregistrée, mais le ticket ne peut pas être chargé : $receiptError'
            : 'Vente enregistrée. Ticket prêt à imprimer.',
        isError: receipt == null,
      );
      await _loadWorkspaceData();
      if (receipt != null &&
          (await AppPreferences.loadPrintPreferences()).autoPrint) {
        await _printReceipt();
      }
    });
  }

  PdfPageFormat _receiptPageFormat(String size) {
    switch (size) {
      case '58mm':
        return PdfPageFormat.roll57;
      case 'a5':
        return PdfPageFormat.a5;
      case 'a4':
        return PdfPageFormat.a4;
      default:
        return PdfPageFormat.roll80;
    }
  }

  Future<Uint8List> _buildReceiptPdf(
    PdfPageFormat format,
    PrintPreferences settings, {
    bool forPdfExport = false,
  }) async {
    final receipt = _receipt;
    if (receipt == null) {
      throw StateError('Aucun ticket à imprimer.');
    }

    final header = _asMap(receipt['header']) ?? {};
    final ticket = _asMap(receipt['ticket']) ?? {};
    final customer = _asMap(receipt['customer']) ?? {};
    final totals = _asMap(receipt['totals']) ?? {};
    final footer = _asMap(receipt['footer']) ?? {};
    final items = _asMaps(receipt['items']);
    final payments = _asMaps(receipt['payments']);
    final pageFormat = forPdfExport
        ? receiptPdfExportFormat(
            format,
            itemCount: items.length,
            paymentCount: payments.length,
            hasLogo: settings.logoPath != null,
          )
        : format;
    final customHeader =
        settings.headerText ?? header['custom_header']?.toString();
    final customFooter = settings.footerText ?? footer['message']?.toString();
    pw.Widget? logoWidget;
    if (settings.logoPath != null) {
      final logoFile = File(settings.logoPath!);
      if (!await logoFile.exists()) {
        throw StateError(
          'Le fichier du logo est introuvable. Choisissez-le à nouveau dans les paramètres.',
        );
      }
      final logo = pw.MemoryImage(await logoFile.readAsBytes());
      logoWidget = pw.Container(
        width: math.min(
          settings.logoWidthMm * PdfPageFormat.mm,
          format.width - 12,
        ),
        height: 24 * PdfPageFormat.mm,
        alignment: pw.Alignment.center,
        child: pw.Image(logo, fit: pw.BoxFit.contain),
      );
    }
    final document = pw.Document();
    List<pw.Widget> buildContent() => <pw.Widget>[
      ?logoWidget,
      pw.Center(
        child: pw.Text(
          header['company_name']?.toString() ?? 'Africa Print Communication',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
      ),
      if (customHeader != null && customHeader.trim().isNotEmpty)
        pw.Center(
          child: pw.Text(
            customHeader,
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
                _money(item['total']),
                style: const pw.TextStyle(fontSize: 8),
              ),
            ],
          ),
        ),
      pw.Divider(),
      _pdfTotal('Sous-total', totals['subtotal']),
      if (_number(totals['discount']) > 0)
        _pdfTotal('Remise', totals['discount']),
      if (_number(totals['tax']) > 0) _pdfTotal('TVA', totals['tax']),
      _pdfTotal('TOTAL', totals['total_amount'], bold: true),
      _pdfTotal('Payé', totals['paid_amount']),
      if (_number(totals['refunded_amount']) > 0)
        _pdfTotal('Remboursé', totals['refunded_amount']),
      _pdfTotal('Reste à payer', totals['due_amount']),
      if (payments.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Divider(),
        for (final payment in payments)
          pw.Text(
            '${_paymentLabel(payment['method']?.toString() ?? '')} : ${_money(payment['amount'])}',
            style: const pw.TextStyle(fontSize: 8),
          ),
      ],
      if (customFooter != null && customFooter.trim().isNotEmpty) ...[
        pw.SizedBox(height: 10),
        pw.Center(
          child: pw.Text(
            customFooter,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
      ],
    ];

    for (var copy = 0; copy < settings.copies; copy++) {
      document.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          margin: const pw.EdgeInsets.all(6),
          build: (_) => buildContent(),
        ),
      );
    }
    return document.save();
  }

  pw.Widget _pdfTotal(String label, dynamic amount, {bool bold = false}) {
    return pw.Padding(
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
            _money(amount),
            style: pw.TextStyle(
              fontSize: bold ? 10 : 8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _printReceipt({bool saveAsPdf = false}) async {
    if (!mounted || _printingReceipt) return;
    setState(() => _printingReceipt = true);
    try {
      final settings = await AppPreferences.loadPrintPreferences();
      if (mounted) setState(() => _printPreferences = settings);
      final format = _receiptPageFormat(settings.paperSize);
      final ticketNumber =
          _asMap(_receipt?['ticket'])?['order_number']?.toString() ?? 'Ticket';

      if (saveAsPdf) {
        final destination = await getSaveLocation(
          suggestedName: '$ticketNumber.pdf',
          acceptedTypeGroups: const [
            XTypeGroup(label: 'PDF', extensions: ['pdf']),
          ],
        );
        if (destination == null) {
          _showMessage('Enregistrement du PDF annulé.');
          return;
        }
        var path = destination.path;
        if (!path.toLowerCase().endsWith('.pdf')) path = '$path.pdf';
        await File(path).writeAsBytes(
          await _buildReceiptPdf(format, settings, forPdfExport: true),
          flush: true,
        );
        if (mounted) _showMessage('Ticket enregistré : $path');
        return;
      }

      final printers = await Printing.listPrinters();
      final Printer? printer;
      if (settings.printerUrl != null) {
        printer = printers
            .where(
              (item) => item.url == settings.printerUrl && item.isAvailable,
            )
            .firstOrNull;
        if (printer == null) {
          throw StateError(
            'L’imprimante sélectionnée est introuvable. Vérifiez les paramètres.',
          );
        }
      } else {
        final availablePrinters = printers
            .where((item) => item.isAvailable)
            .toList();
        printer = availablePrinters.where((item) {
          final identifier = '${item.name} ${item.model}'
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '');
          return identifier.contains('xp80');
        }).firstOrNull;
        if (printer == null) {
          throw StateError(
            'Sélectionnez l’imprimante Xprinter XP-80 dans Paramètres > Impression.',
          );
        }
      }

      final printed = await Printing.directPrintPdf(
        printer: printer,
        name: ticketNumber,
        format: format,
        usePrinterSettings: true,
        onLayout: (printerFormat) => _buildReceiptPdf(printerFormat, settings),
      );
      if (!printed) {
        throw StateError(
          'L’imprimante ${printer.name} n’a pas accepté le ticket.',
        );
      }
      if (mounted) _showMessage('Ticket envoyé à ${printer.name}.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          saveAsPdf
              ? 'Impossible d’enregistrer le PDF : $error'
              : 'Impossible d’imprimer le ticket : $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _printingReceipt = false);
    }
  }

  Widget _buildTicketReceiptView() {
    final receipt = _receipt;
    if (receipt == null) {
      return Center(
        child: OutlinedButton(
          onPressed: () => _selectView('caisse'),
          child: const Text('Retour à la caisse'),
        ),
      );
    }
    final header = _asMap(receipt['header']) ?? {};
    final ticket = _asMap(receipt['ticket']) ?? {};
    final customer = _asMap(receipt['customer']) ?? {};
    final totals = _asMap(receipt['totals']) ?? {};
    final footer = _asMap(receipt['footer']) ?? {};
    final items = _asMaps(receipt['items']);
    final customHeader =
        _printPreferences.headerText ?? header['custom_header']?.toString();
    final customFooter =
        _printPreferences.footerText ?? footer['message']?.toString();
    final logoPath = _printPreferences.logoPath;
    final logoExists = logoPath != null && File(logoPath).existsSync();
    final theme = Theme.of(context);

    return Column(
      children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Ticket ${ticket['order_number'] ?? ''}',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _printingReceipt ? null : () => _printReceipt(),
                icon: const Icon(LucideIcons.printer, size: 16),
                label: Text(_printingReceipt ? 'Envoi en cours…' : 'Imprimer'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _printingReceipt
                    ? null
                    : () => _printReceipt(saveAsPdf: true),
                icon: const Icon(LucideIcons.fileDown, size: 16),
                label: Text(
                  _printingReceipt ? 'Enregistrement…' : 'Enregistrer en PDF',
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => _selectView('caisse'),
                icon: const Icon(LucideIcons.arrowLeft, size: 16),
                label: const Text('Retour à la caisse'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: Container(
              width: 520,
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(28),
              color: Colors.white,
              child: ListView(
                children: [
                  if (logoPath != null && logoExists)
                    Center(
                      child: Image.file(
                        File(logoPath),
                        width: math.min(
                          _printPreferences.logoWidthMm * 3.78,
                          460,
                        ),
                        height: 90,
                        fit: BoxFit.contain,
                      ),
                    ),
                  if (logoPath != null && !logoExists)
                    const Text(
                      'Logo introuvable. Choisissez-le à nouveau dans les paramètres.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.rouge, fontSize: 11),
                    ),
                  Text(
                    header['company_name']?.toString() ??
                        'Africa Print Communication',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (customHeader != null && customHeader.trim().isNotEmpty)
                    Text(
                      customHeader,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.gris),
                    ),
                  if (header['address'] != null)
                    Text(
                      '${header['address']} ${header['city'] ?? ''}',
                      textAlign: TextAlign.center,
                    ),
                  if (header['phones'] is Iterable)
                    Text(
                      (header['phones'] as Iterable).join(' • '),
                      textAlign: TextAlign.center,
                    ),
                  const Divider(height: 28),
                  _receiptLine('Numéro', ticket['order_number']),
                  _receiptLine('Date', ticket['date']),
                  _receiptLine('Caissier', ticket['cashier']),
                  _receiptLine('Client', customer['name']),
                  const Divider(height: 28),
                  for (final item in items)
                    _receiptLine(
                      '${item['quantity'] ?? 1} × ${item['designation'] ?? 'Article'}',
                      _money(item['total']),
                    ),
                  const Divider(height: 28),
                  _receiptLine('Sous-total', _money(totals['subtotal'])),
                  if (_number(totals['discount']) > 0)
                    _receiptLine('Remise', _money(totals['discount'])),
                  if (_number(totals['tax']) > 0)
                    _receiptLine('TVA', _money(totals['tax'])),
                  _receiptLine(
                    'TOTAL',
                    _money(totals['total_amount']),
                    emphasized: true,
                  ),
                  _receiptLine('Payé', _money(totals['paid_amount'])),
                  _receiptLine('Reste à payer', _money(totals['due_amount'])),
                  const SizedBox(height: 20),
                  if (customFooter != null && customFooter.trim().isNotEmpty)
                    Text(
                      customFooter,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.gris),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _receiptLine(
    String label,
    dynamic value, {
    bool emphasized = false,
    Color? foregroundColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: foregroundColor ?? AppColors.texte,
                fontWeight: emphasized ? FontWeight.w800 : FontWeight.normal,
              ),
            ),
          ),
          Text(
            value?.toString() ?? '—',
            style: TextStyle(
              color: foregroundColor ?? AppColors.texte,
              fontWeight: emphasized ? FontWeight.w900 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveCustomer() async {
    await _runAction(() async {
      final payload = {
        'name': _clientNameController.text.trim(),
        'customer_type': _clientType,
        'phone': _clientPhoneController.text.trim(),
        'email': _clientEmailController.text.trim(),
        'ifu_number': _clientIfuController.text.trim(),
        'address': _clientAddressController.text.trim(),
        'city': _clientCityController.text.trim(),
        'notes': _clientNotesController.text.trim(),
      };
      final editing = _clientBeingEdited;
      final response = editing == null
          ? await _api.post(ApiEndpoints.secretaryCustomers, payload)
          : await _api.put(ApiEndpoints.secretaryCustomer(editing.id), payload);
      final customer = Customer.fromJson(_asMap(response['customer'])!);
      _clientNameController.clear();
      _clientPhoneController.clear();
      _clientEmailController.clear();
      _clientIfuController.clear();
      _clientAddressController.clear();
      _clientCityController.text = 'Ouagadougou';
      _clientNotesController.clear();
      _clearUndoHistory();
      setState(() {
        if (editing == null) {
          _customers.insert(0, customer);
        } else {
          final index = _customers.indexWhere((item) => item.id == editing.id);
          if (index >= 0) _customers[index] = customer;
          _selectedDetails = {'kind': 'client', 'client': customer};
        }
        _clientBeingEdited = null;
        _clientType = 'entreprise';
        _view = editing == null ? 'caisse' : 'clients';
      });
      _showMessage(editing == null ? 'Client enregistré.' : 'Client modifié.');
    });
  }

  void _createClient() {
    _clearUndoHistory();
    _clientBeingEdited = null;
    _clientNameController.clear();
    _clientPhoneController.clear();
    _clientEmailController.clear();
    _clientIfuController.clear();
    _clientAddressController.clear();
    _clientCityController.clear();
    _clientNotesController.clear();
    _clientType = 'entreprise';
    _selectView('nouveau-client');
  }

  Future<void> _saveQuote() async {
    if (_quoteCustomerId == null || _quoteProductId == null) {
      _showMessage('Sélectionnez un client et un produit.', isError: true);
      return;
    }
    await _runAction(() async {
      await _api.post(ApiEndpoints.secretaryInquiries, {
        'customer_id': _quoteCustomerId,
        'product_id': _quoteProductId,
      });
      _clearUndoHistory();
      setState(() {
        _quoteCustomerId = null;
        _quoteProductId = null;
        _view = 'documents';
      });
      await _loadViewData();
      _showMessage('Devis créé.');
    });
  }

  Future<void> _selectClientDetail(Customer customer) async {
    setState(() {
      _selectedCustomerIds.clear();
      _selectedProductIds.clear();
      _selectedDetails = {'kind': 'client', 'client': customer};
      _selectedCustomer = customer;
      _selectedProduct = null;
    });
  }

  Future<void> _setCustomerListMode(bool showInactive) async {
    if (_showInactiveCustomers == showInactive) return;
    await _runAction(() async {
      final customers = await _loadAllCustomers(inactiveOnly: showInactive);
      setState(() {
        if (showInactive) {
          _inactiveCustomers = customers;
        } else {
          _customers = customers;
        }
        _showInactiveCustomers = showInactive;
        _selectedCustomerIds.clear();
        _selectedDetails = null;
      });
    });
  }

  void _editClient(Customer customer) {
    _clearUndoHistory();
    _clientNameController.text = customer.name;
    _clientPhoneController.text = customer.phone ?? '';
    _clientEmailController.text = customer.email ?? '';
    _clientIfuController.text = customer.ifuNumber ?? '';
    _clientAddressController.text = customer.address ?? '';
    _clientCityController.text = customer.city?.isNotEmpty == true
        ? customer.city!
        : 'Ouagadougou';
    _clientNotesController.text = customer.notes ?? '';
    setState(() {
      _clientBeingEdited = customer;
      _clientType = customer.customerType ?? 'entreprise';
      _view = 'nouveau-client';
    });
  }

  Future<void> _deactivateClient(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Désactiver ce client ?'),
        content: Text(
          'La fiche de ${customer.name} sera masquée des nouveaux clients. Ses ventes historiques seront conservées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rouge),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _runAction(() async {
      await _api.delete(ApiEndpoints.secretaryCustomer(customer.id));
      setState(() {
        _customers.removeWhere((item) => item.id == customer.id);
        _selectedCustomerIds.remove(customer.id);
        _selectedDetails = null;
        if (_selectedCustomer?.id == customer.id) _selectedCustomer = null;
      });
      _showMessage('Client désactivé.');
    });
  }

  Future<void> _reactivateClient(Customer customer) async {
    await _runAction(() async {
      final response = await _api.patch(
        ApiEndpoints.secretaryCustomerRestore(customer.id),
      );
      final customerData = _asMap(response['customer']);
      if (customerData == null) {
        throw StateError('La réponse de réactivation du client est invalide.');
      }
      final reactivated = Customer.fromJson(customerData);
      setState(() {
        _inactiveCustomers.removeWhere((item) => item.id == customer.id);
        _customers.removeWhere((item) => item.id == customer.id);
        _customers.add(reactivated);
        _selectedCustomerIds.remove(customer.id);
        _selectedDetails = null;
      });
      _showMessage('Client réactivé.');
    });
  }

  Future<void> _permanentlyDeleteClient(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer définitivement ce client ?'),
        content: Text(
          'Cette action est irréversible. Les devis associés à ${customer.name} seront supprimés; les commandes conservées seront détachées de sa fiche.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rouge),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Supprimer définitivement'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _runAction(() async {
      await _api.delete(
        ApiEndpoints.secretaryCustomerPermanentDelete(customer.id),
      );
      setState(() {
        _customers.removeWhere((item) => item.id == customer.id);
        _inactiveCustomers.removeWhere((item) => item.id == customer.id);
        _selectedCustomerIds.remove(customer.id);
        _selectedDetails = null;
      });
      _showMessage('Client supprimé définitivement.');
    });
  }

  void _selectProductDetail(Product product) {
    setState(() {
      _selectedProductIds.clear();
      _selectedCustomerIds.clear();
      _selectedDetails = {'kind': 'product', 'product': product};
      _selectedProduct = product;
      _selectedCustomer = null;
    });
  }

  bool get _hasBulkSelection =>
      (_view == 'clients' && _selectedCustomerIds.isNotEmpty) ||
      (_view == 'produits' && _selectedProductIds.isNotEmpty);

  int get _bulkSelectionCount => _view == 'clients'
      ? _selectedCustomerIds.length
      : _selectedProductIds.length;

  void _toggleCustomerSelection(int id, bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedCustomerIds.add(id);
      } else {
        _selectedCustomerIds.remove(id);
      }
      _selectedDetails = null;
    });
  }

  void _toggleProductSelection(int id, bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedProductIds.add(id);
      } else {
        _selectedProductIds.remove(id);
      }
      _selectedDetails = null;
    });
  }

  void _toggleAllCustomerSelection() {
    final visibleCustomers = _showInactiveCustomers
        ? _inactiveCustomers
        : _customers;
    setState(() {
      if (visibleCustomers.isNotEmpty &&
          _selectedCustomerIds.length == visibleCustomers.length) {
        _selectedCustomerIds.clear();
      } else {
        _selectedCustomerIds
          ..clear()
          ..addAll(visibleCustomers.map((customer) => customer.id));
      }
      _selectedDetails = null;
    });
  }

  void _toggleAllProductSelection() {
    setState(() {
      if (_products.isNotEmpty &&
          _selectedProductIds.length == _products.length) {
        _selectedProductIds.clear();
      } else {
        _selectedProductIds
          ..clear()
          ..addAll(_products.map((product) => product.id));
      }
      _selectedDetails = null;
    });
  }

  void _addSelectedProduct() {
    final product = _selectedProduct;
    if (product == null) return;
    _addProduct(product);
    setState(() => _view = 'caisse');
  }

  Future<void> _selectDocument(Map<String, dynamic> document) async {
    setState(() {
      _selectedDetails = {'kind': 'document', 'document': document};
    });
  }

  Future<List<Map<String, dynamic>>> _loadSessionSales(int sessionId) async {
    final sales = <Map<String, dynamic>>[];
    var page = 1;
    var lastPage = 1;
    do {
      final uri = Uri.parse(ApiEndpoints.secretarySessionOrders(sessionId))
          .replace(queryParameters: {'per_page': '100', 'page': '$page'});
      final response = await _api.get(uri.toString());
      final paginatedOrders = _asMap(response['orders']);
      sales.addAll(
        ApiClient.extractList(
          response,
          'orders',
        ).whereType<Map>().map(Map<String, dynamic>.from),
      );
      lastPage =
          int.tryParse(paginatedOrders?['last_page']?.toString() ?? '') ?? page;
      page++;
    } while (page <= lastPage);
    return sales;
  }

  Future<Uint8List> _buildSessionReportPdf(
    Map<String, dynamic> session,
    List<Map<String, dynamic>> sales,
  ) {
    final activeSales = sales.where((sale) => sale['status'] != 'cancelled');
    final totalSales = activeSales.fold<double>(
      0,
      (sum, sale) => sum + _number(sale['total_amount']),
    );
    final totalRefunds = sales.fold<double>(
      0,
      (sum, sale) => sum + _number(sale['refunded_amount']),
    );
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Text(
            'Rapport de session de caisse',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Caissier : $_userName'),
          pw.Text('Ouverture : ${_date(session['started_at'])}'),
          pw.Text('Clôture : ${_date(session['ended_at'])}'),
          pw.SizedBox(height: 14),
          pw.Text(
            'Ventes valides : ${activeSales.length}    Total des ventes : ${_money(totalSales)}    Remboursements : ${_money(totalRefunds)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            children: [
              _sessionReportRow(const [
                'Ticket',
                'Date',
                'Client',
                'Total',
                'Payé net',
                'État',
              ], header: true),
              ...sales.map(
                (sale) => _sessionReportRow([
                  sale['order_number']?.toString() ?? '—',
                  _date(sale['order_date']),
                  _customerName(sale),
                  _money(sale['total_amount']),
                  _money(sale['paid_amount']),
                  sale['status']?.toString() ?? '—',
                ]),
              ),
            ],
          ),
        ],
      ),
    );
    return document.save();
  }

  pw.TableRow _sessionReportRow(List<String> cells, {bool header = false}) {
    return pw.TableRow(
      decoration: header
          ? const pw.BoxDecoration(color: PdfColors.grey300)
          : null,
      children: cells
          .map(
            (cell) => pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(
                cell,
                style: pw.TextStyle(
                  fontSize: header ? 8 : 7,
                  fontWeight: header
                      ? pw.FontWeight.bold
                      : pw.FontWeight.normal,
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Future<void> _editHistoricalSale(Map<String, dynamic> sale) async {
    final orderId = int.tryParse(sale['id']?.toString() ?? '');
    if (orderId == null || _loadingSaleEditor) return;

    setState(() => _loadingSaleEditor = true);
    try {
      final response = await _api.get(ApiEndpoints.secretaryOrder(orderId));
      final order = _asMap(response['order']);
      if (order == null) {
        throw StateError('Les détails de cette vente sont introuvables.');
      }
      if (!mounted) return;

      final update = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _SaleEditDialog(order: order),
      );
      if (update == null || !mounted) return;

      await _runAction(() async {
        final updatedResponse = await _api.put(
          ApiEndpoints.secretaryOrder(orderId),
          update,
        );
        final updatedOrder = _asMap(updatedResponse['order']);
        await _refreshSalesViews();
        if (mounted && updatedOrder != null) {
          setState(() {
            _selectedDetails = {'kind': 'sale', 'sale': updatedOrder};
          });
        }
        final refundRecorded =
            _number(updatedOrder?['refunded_amount']) -
            _number(order['refunded_amount']);
        _showMessage(
          refundRecorded > 0
              ? 'Vente modifiée ; remboursement comptabilisé : ${_money(refundRecorded)}.'
              : 'La vente a été mise à jour.',
        );
      });
    } catch (error) {
      _showMessage('Impossible de modifier la vente : $error', isError: true);
    } finally {
      if (mounted) setState(() => _loadingSaleEditor = false);
    }
  }

  Future<void> _cancelHistoricalSale(Map<String, dynamic> sale) async {
    final orderId = int.tryParse(sale['id']?.toString() ?? '');
    if (orderId == null || sale['status'] == 'cancelled') return;

    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Annuler et rembourser la vente ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Le remboursement du montant net payé (${_money(sale['paid_amount'])}) sera enregistré dans la caisse. Aucun transfert d’argent ne sera effectué par l’application.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Motif (facultatif)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rouge),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmer l’annulation'),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true) return;

    await _runAction(() async {
      final response = await _api.post(
        ApiEndpoints.secretaryOrderCancel(orderId),
        {'reason': reason.isEmpty ? null : reason},
      );
      final cancelledOrder = _asMap(response['order']);
      await _refreshSalesViews();
      if (mounted && cancelledOrder != null) {
        setState(() {
          _selectedDetails = {'kind': 'sale', 'sale': cancelledOrder};
        });
      }
      final refundRecorded =
          _number(cancelledOrder?['refunded_amount']) -
          _number(sale['refunded_amount']);
      _showMessage(
        refundRecorded > 0
            ? 'Vente annulée ; remboursement comptabilisé : ${_money(refundRecorded)}.'
            : 'Vente annulée. Aucun paiement n’était à rembourser.',
      );
    });
  }

  VoidCallback? _toolbarExportAction() {
    if (_view == 'clients' && _selectedCustomerIds.isNotEmpty) {
      return () => _runAction(_exportSelectedCustomers);
    }
    if (_view == 'produits' && _selectedProductIds.isNotEmpty) {
      return () => _runAction(_exportSelectedProducts);
    }
    if (_view == 'rapports') return _exportCurrentReport;
    return null;
  }

  Future<void> _exportSelectedCustomers() async {
    final visibleCustomers = _showInactiveCustomers
        ? _inactiveCustomers
        : _customers;
    final selected = visibleCustomers
        .where((customer) => _selectedCustomerIds.contains(customer.id))
        .toList();
    if (selected.isEmpty) {
      throw StateError('Sélectionnez au moins un client à exporter.');
    }
    await _writeExcelFile(
      fileName:
          'clients-${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
      sheetName: 'Clients',
      rows: [
        [
          xlsx.TextCellValue('Code'),
          xlsx.TextCellValue('Nom'),
          xlsx.TextCellValue('Type'),
          xlsx.TextCellValue('Téléphone'),
          xlsx.TextCellValue('E-mail'),
          xlsx.TextCellValue('IFU'),
          xlsx.TextCellValue('Adresse'),
          xlsx.TextCellValue('Ville'),
        ],
        for (final customer in selected)
          [
            xlsx.TextCellValue(customer.code),
            xlsx.TextCellValue(customer.name),
            xlsx.TextCellValue(customer.customerType ?? ''),
            xlsx.TextCellValue(customer.phone ?? ''),
            xlsx.TextCellValue(customer.email ?? ''),
            xlsx.TextCellValue(customer.ifuNumber ?? ''),
            xlsx.TextCellValue(customer.address ?? ''),
            xlsx.TextCellValue(customer.city ?? ''),
          ],
      ],
    );
  }

  Future<void> _exportSelectedProducts() async {
    final selected = _products
        .where((product) => _selectedProductIds.contains(product.id))
        .toList();
    if (selected.isEmpty) {
      throw StateError('Sélectionnez au moins un produit à exporter.');
    }
    await _writeExcelFile(
      fileName:
          'produits-${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
      sheetName: 'Produits',
      rows: [
        [
          xlsx.TextCellValue('Code'),
          xlsx.TextCellValue('Nom'),
          xlsx.TextCellValue('Unité'),
          xlsx.TextCellValue('Prix unitaire'),
          xlsx.TextCellValue('Dimensions'),
        ],
        for (final product in selected)
          [
            xlsx.TextCellValue(product.code),
            xlsx.TextCellValue(product.name),
            xlsx.TextCellValue(product.unit),
            xlsx.DoubleCellValue(product.unitPrice),
            xlsx.TextCellValue(product.allowDimensions ? 'Oui' : 'Non'),
          ],
      ],
    );
  }

  Future<void> _writeExcelFile({
    required String fileName,
    required String sheetName,
    required List<List<xlsx.CellValue?>> rows,
  }) async {
    final destination = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Excel', extensions: ['xlsx']),
      ],
    );
    if (destination == null) {
      _showMessage('Export Excel annulé.');
      return;
    }
    var path = destination.path;
    if (!path.toLowerCase().endsWith('.xlsx')) path = '$path.xlsx';

    final workbook = xlsx.Excel.createExcel();
    workbook.rename('Sheet1', sheetName);
    final sheet = workbook[sheetName];
    for (final row in rows) {
      sheet.appendRow(row);
    }
    final bytes = workbook.encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Le fichier Excel n’a pas pu être généré.');
    }
    await File(path).writeAsBytes(bytes, flush: true);
    if (mounted) _showMessage('Fichier Excel enregistré : $path');
  }

  Future<void> _exportCurrentReport() async {
    final session = _currentSession;
    if (session == null) {
      _showMessage(
        'Aucune session de caisse active à exporter.',
        isError: true,
      );
      return;
    }
    await _printSessionReport(session, saveAsPdf: true);
  }

  Future<void> _printCurrentReport() async {
    final session = _currentSession;
    if (session == null) {
      _showMessage(
        'Aucune session de caisse active à imprimer.',
        isError: true,
      );
      return;
    }
    await _printSessionReport(session);
  }

  Future<void> _printSessionReport(
    Map<String, dynamic> session, {
    bool saveAsPdf = false,
  }) async {
    if (_printingSessionReport) return;
    setState(() => _printingSessionReport = true);
    try {
      final sessionId = int.tryParse(session['id']?.toString() ?? '');
      if (sessionId == null) {
        throw StateError('Identifiant de session invalide.');
      }
      final sales = await _loadSessionSales(sessionId);
      final bytes = await _buildSessionReportPdf(session, sales);
      final fileName = 'rapport-session-$sessionId.pdf';

      if (saveAsPdf) {
        final destination = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'PDF', extensions: ['pdf']),
          ],
        );
        if (destination == null) {
          _showMessage('Enregistrement du rapport annulé.');
          return;
        }
        var path = destination.path;
        if (!path.toLowerCase().endsWith('.pdf')) path = '$path.pdf';
        await File(path).writeAsBytes(bytes, flush: true);
        if (mounted) _showMessage('Rapport enregistré : $path');
        return;
      }

      final printed = await Printing.layoutPdf(
        name: fileName,
        format: PdfPageFormat.a4,
        onLayout: (_) async => bytes,
      );
      if (!printed) {
        throw StateError('L’impression du rapport a été annulée ou refusée.');
      }
      if (mounted) _showMessage('Rapport envoyé à l’impression.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Impossible de générer le rapport : $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _printingSessionReport = false);
    }
  }

  Future<void> _showOrderReceipt(Map<String, dynamic> order) async {
    final orderId = int.tryParse(order['id']?.toString() ?? '');
    if (orderId == null) {
      _showMessage(
        'Cette vente ne possède pas un identifiant valide.',
        isError: true,
      );
      return;
    }

    setState(() => _loadingReceipt = true);
    try {
      final response = await _api.get(ApiEndpoints.secretaryReceipt(orderId));
      final receipt = _asMap(response['receipt']);
      if (receipt == null) {
        throw StateError('Le ticket de cette vente est introuvable.');
      }
      if (!mounted) return;
      setState(() {
        _receipt = receipt;
        _view = 'ticket-preview';
        _selectedDetails = null;
      });
    } catch (error) {
      _showMessage('Impossible de charger le ticket : $error', isError: true);
    } finally {
      if (mounted) setState(() => _loadingReceipt = false);
    }
  }

  String get _viewTitle {
    switch (_view) {
      case 'clients':
        return 'Clients & Fournisseurs';
      case 'documents':
        return 'Documents & Devis';
      case 'produits':
        return 'Produits & Tarifs';
      case 'stock':
        return 'État des Stocks';
      case 'rapports':
        return 'Rapports de Caisse';
      case 'parametres':
        return 'Paramètres';
      case 'nouveau-client':
        return 'Nouveau Client';
      case 'nouveau-devis':
        return 'Nouveau Devis';
      case 'vente-attente':
        return 'Ventes en attente';
      case 'historique-ventes':
        return 'Historique des ventes';
      case 'profil':
        return 'Mon profil';
      case 'ticket-preview':
        return 'Ticket de caisse';
      default:
        return 'Caisse';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_isInWorkspace) {
      if (_view == 'historique-ventes' && _sessionHistorySession != null) {
        return _buildClosedSessionHistory();
      }
      return _buildSessionHub();
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final workspace = Column(
              children: [
                _buildTopbar(),
                _buildToolbar(),
                Expanded(child: _buildWorkspaceBody()),
              ],
            );
            final workspaceViewport = constraints.maxWidth < 1020
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 1020,
                      height: constraints.maxHeight,
                      child: workspace,
                    ),
                  )
                : workspace;
            final panelWidth = math.min(420.0, constraints.maxWidth * 0.42);

            return Stack(
              children: [
                Positioned.fill(child: workspaceViewport),
                if (_cashierPanel != null)
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: _closeCashierPanel,
                      child: Container(color: Colors.black.withAlpha(45)),
                    ),
                  ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  top: 0,
                  bottom: 0,
                  right: _cashierPanel == null ? -panelWidth : 0,
                  width: panelWidth,
                  child: _buildCashierPanel(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildClosedSessionHistory() {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Retour aux sessions',
                    onPressed: () {
                      setState(() {
                        _view = 'caisse';
                        _sessionHistorySession = null;
                        _selectedDetails = null;
                      });
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ventes de la session du ${_date(_sessionHistorySession?['started_at']).split(' ').first}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _UserChip(name: _userName, role: _userRole),
                ],
              ),
            ),
            Expanded(
              child: _loadingSessionHistory
                  ? const Center(child: CircularProgressIndicator())
                  : Row(
                      children: [
                        Expanded(flex: 2, child: _buildSalesHistory()),
                        if (_selectedDetails?['kind'] == 'sale')
                          SizedBox(width: 340, child: _buildDetailsPanel()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionHub() {
    final active = _currentSession != null;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 70,
              padding: const EdgeInsets.symmetric(horizontal: 30),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  _Brand(),
                  const Spacer(),
                  _UserChip(name: _userName, role: _userRole),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 18,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Bonjour, $_userName',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          active
                              ? 'Vous avez une session en cours. Reprenez votre travail.'
                              : 'Prêt(e) à commencer votre journée de travail ?',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        if (_loadError != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _loadError!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.rouge,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadingSession
                                    ? null
                                    : _loadSessionStatus,
                                child: const Text('Réessayer'),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 150,
                          child: Row(
                            children: [
                              Expanded(
                                child: _SessionCard(
                                  primary: true,
                                  enabled: !active && !_saving,
                                  icon: LucideIcons.play,
                                  title: active
                                      ? 'Session déjà ouverte'
                                      : 'Ouvrir une session',
                                  subtitle: active
                                      ? 'Vous avez déjà une session en cours. Reprenez-la pour continuer.'
                                      : 'Démarrer une nouvelle journée de travail. Toutes vos actions seront enregistrées.',
                                  onTap: active ? null : _startSession,
                                ),
                              ),
                              if (active) ...[
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _SessionCard(
                                    enabled: !_saving,
                                    icon: LucideIcons.clock,
                                    title: 'Reprendre la session',
                                    subtitle: 'Continuer votre travail avec la session déjà ouverte.',
                                    onTap: _resumeSession,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Expanded(child: _historyCard()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyCard() {
    final pageCount = _sessionHistoryLastPage;
    return Container(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Historique de vos sessions',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Divider(height: 24),
          if (_sessionHistory.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'Aucune session clôturée.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else ...[
            Expanded(
              child: Column(
                children: [
                  for (final session in _sessionHistory)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Session du ${_date(session['started_at']).split(' ').first}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Ouverte à ${_date(session['started_at']).split(' ').last} - Clôturée à ${_date(session['ended_at']).split(' ').last} - ${session['ticket_count'] ?? 0} tickets traités',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _StatusTag(
                                label: 'Clôturée',
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip:
                                    'Consulter les ventes de cette session',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _selectView(
                                  'historique-ventes',
                                  sessionHistory: session,
                                ),
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  size: 19,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Exporter le rapport PDF',
                                visualDensity: VisualDensity.compact,
                                onPressed: _printingSessionReport
                                    ? null
                                    : () => _printSessionReport(
                                        session,
                                        saveAsPdf: true,
                                      ),
                                icon: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                  size: 19,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Imprimer le rapport',
                                visualDensity: VisualDensity.compact,
                                onPressed: _printingSessionReport
                                    ? null
                                    : () => _printSessionReport(session),
                                icon: const Icon(
                                  Icons.print_outlined,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (pageCount > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_loadingSessionPage)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    'Page $_sessionHistoryPage sur $pageCount',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sessions plus récentes',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loadingSessionPage || _sessionHistoryPage <= 1
                        ? null
                        : () => _loadSessionStatus(
                            historyPage: _sessionHistoryPage - 1,
                            isPageChange: true,
                          ),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton(
                    tooltip: 'Sessions plus anciennes',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        _loadingSessionPage ||
                            _sessionHistoryPage >= _sessionHistoryLastPage
                        ? null
                        : () => _loadSessionStatus(
                            historyPage: _sessionHistoryPage + 1,
                            isPageChange: true,
                          ),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopbar() {
    final theme = Theme.of(context);
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        children: [
          const _Brand(),
          const SizedBox(width: 14),
          _topNavButton(
            view: 'clients',
            label: 'Clients & Fournisseurs',
            icon: LucideIcons.users,
          ),
          const SizedBox(width: 3),
          _topNavButton(
            view: 'produits',
            label: 'Produits & Tarifs',
            icon: LucideIcons.package,
          ),
          const SizedBox(width: 3),
          _topNavButton(
            view: 'stock',
            label: 'État des Stocks',
            icon: LucideIcons.layers,
          ),
          const SizedBox(width: 3),
          _topNavButton(
            view: 'documents',
            label: 'Documents & Devis',
            icon: LucideIcons.fileText,
          ),
          const SizedBox(width: 3),
          _topNavButton(
            view: 'rapports',
            label: 'Rapports de Caisse',
            icon: LucideIcons.barChart2,
          ),
          const SizedBox(width: 3),
          _topNavButton(
            view: 'parametres',
            label: 'Paramètres',
            icon: LucideIcons.settings,
          ),
          const Spacer(),
          const CommunicationsEntryButton(),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Clôturer la caisse à tout moment. Fermeture automatique après 24 heures.',
            child: Material(
              color: AppColors.orange,
              child: InkWell(
                onTap: _canCloseSession ? _closeSession : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.logOut,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Fermer la caisse',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          PopupMenuButton<void>(
            tooltip: 'Notifications',
            position: PopupMenuPosition.under,
            offset: const Offset(0, 8),
            color: theme.colorScheme.surface,
            surfaceTintColor: theme.colorScheme.surface,
            elevation: 10,
            constraints: const BoxConstraints.tightFor(width: 280),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            icon: Icon(
              LucideIcons.bell,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            itemBuilder: (context) => [
              PopupMenuItem<void>(
                enabled: false,
                height: 56,
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.bell,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Aucune notification pour le moment',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: 'Profil utilisateur',
            position: PopupMenuPosition.under,
            offset: const Offset(0, 8),
            color: theme.colorScheme.surface,
            surfaceTintColor: theme.colorScheme.surface,
            elevation: 10,
            constraints: const BoxConstraints.tightFor(width: 260),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            onSelected: (value) {
              if (value == 'profile') {
                _selectView('profil');
              } else if (value == 'logout') {
                _runAction(_logout);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'profile',
                height: 46,
                padding: EdgeInsets.zero,
                child: _WorkspaceMenuItem(
                  icon: LucideIcons.userRound,
                  label: 'Voir le profil',
                ),
              ),
              const PopupMenuDivider(height: 8),
              PopupMenuItem<String>(
                value: 'logout',
                height: 46,
                padding: EdgeInsets.zero,
                child: _WorkspaceMenuItem(
                  icon: LucideIcons.logOut,
                  label: 'Se déconnecter',
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
            child: Row(
              children: [
                _UserChip(name: _userName, role: _userRole),
                const SizedBox(width: 4),
                Icon(
                  LucideIcons.chevronDown,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topNavButton({
    required String view,
    required String label,
    required IconData icon,
  }) {
    final theme = Theme.of(context);
    final selected = _view == view;
    return IconButton(
      tooltip: label,
      onPressed: () => _selectView(view),
      style: IconButton.styleFrom(
        foregroundColor: selected
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
        backgroundColor: selected
            ? theme.colorScheme.surfaceContainerHighest
            : Colors.transparent,
        minimumSize: const Size(52, 52),
        padding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(),
      ),
      icon: Icon(icon, size: 24),
    );
  }

  Widget _buildToolbar() {
    return Container(
      height: 45,
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ToolbarGroup(
                    items: const ['Copier', 'Coller'],
                    actions: {
                      'Copier': _toolbarCanCopy ? _copyFocusedText : null,
                      'Coller': _toolbarCanPaste ? _pasteIntoFocusedText : null,
                    },
                  ),
                  _ToolbarGroup(
                    items: const ['Sauvegarder', 'Exporter', 'Importer'],
                    actions: {
                      'Sauvegarder':
                          _activeDraftId != null &&
                              _activeDraftDirty &&
                              _ticket.isNotEmpty
                          ? _savePendingDraft
                          : null,
                      'Exporter': _toolbarExportAction(),
                    },
                  ),
                  _ToolbarGroup(
                    items: const ['Imprimer', 'Aperçu'],
                    actions: {
                      'Imprimer': _view == 'rapports'
                          ? _printCurrentReport
                          : null,
                    },
                  ),
                  _ToolbarGroup(
                    items: const ['Annuler', 'Rétablir'],
                    actions: {
                      'Annuler': _toolbarCanUndo ? _undoLocalChange : null,
                      'Rétablir': _toolbarCanRedo ? _redoLocalChange : null,
                    },
                    showDivider: false,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: _openFileWorkspace,
            icon: const Icon(LucideIcons.folder, size: 15),
            label: const Text('Fichier'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
              shape: const RoundedRectangleBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          const SizedBox(width: 4),
          ValueListenableBuilder<bool>(
            valueListenable: AppPreferences.calculatorEnabled,
            builder: (context, enabled, _) => enabled
                ? TextButton.icon(
                    onPressed: _openCalculator,
                    icon: const Icon(Icons.calculate_outlined, size: 16),
                    label: const Text('Calculatrice'),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      shape: const RoundedRectangleBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Future<void> _openFileWorkspace() async {
    final selectedSale = _asMap(_selectedDetails?['sale']);
    final orderId =
        _lastCompletedOrderId ??
        int.tryParse(selectedSale?['id']?.toString() ?? '');
    await showDialog<void>(
      context: context,
      builder: (_) => FileTransferWorkspace(initialOrderId: orderId),
    );
  }

  Future<void> _openCalculator() async {
    if (!Platform.isWindows) {
      _showMessage(
        'La calculatrice Windows est disponible uniquement sous Windows.',
        isError: true,
      );
      return;
    }
    try {
      await Process.start(
        'calc.exe',
        const [],
        mode: ProcessStartMode.detached,
      );
    } catch (error) {
      _showMessage(
        'Impossible d’ouvrir la calculatrice Windows : $error',
        isError: true,
      );
    }
  }

  Widget _buildWorkspaceBody() {
    if (_view == 'ticket-preview') return _buildTicketReceiptView();
    if (_loadingData) return const Center(child: CircularProgressIndicator());
    if (_view == 'profil') return _buildLeftPanel();
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_loadError!, style: const TextStyle(color: AppColors.rouge)),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: _loadWorkspaceData,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }
    if (_view == 'parametres') return _buildLeftPanel();
    return Row(
      children: [
        Expanded(child: _buildLeftPanel()),
        SizedBox(
          width: 340,
          child: _view == 'caisse'
              ? _buildTicketPanel()
              : _hasBulkSelection
              ? _buildBulkSelectionPanel()
              : _buildDetailsPanel(),
        ),
      ],
    );
  }

  Widget _buildLeftPanel() {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          if (_view != 'caisse') _buildContextHeader(),
          if (_view == 'caisse') ...[
            _buildShortcuts(),
            const SizedBox(height: 10),
            _buildProductSearch(),
            const SizedBox(height: 10),
            SizedBox(height: 160, child: _buildProductGrid()),
            const SizedBox(height: 10),
            Expanded(child: _buildDashboard()),
          ] else
            Expanded(child: _buildModuleView()),
        ],
      ),
    );
  }

  Widget _buildContextHeader() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          if (_view != 'parametres')
            Expanded(
              child: Text(
                _viewTitle,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => _selectView('caisse'),
            icon: const Icon(LucideIcons.arrowLeft, size: 16),
            label: const Text('Retour Caisse'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              side: BorderSide.none,
              shape: const RoundedRectangleBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShortcuts() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: _Shortcut(
            icon: LucideIcons.userPlus,
            label: 'Nouveau Client',
            color: isDark
                ? const Color(0xFF4ADE80)
                : AppColors.dashboardCustomerShortcut,
            onTap: _createClient,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Shortcut(
            icon: LucideIcons.filePlus,
            label: 'Nouveau Devis',
            color: isDark
                ? const Color(0xFFD1D5DB)
                : AppColors.dashboardQuoteShortcut,
            onTap: () => _selectView('nouveau-devis'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Shortcut(
            icon: LucideIcons.clock,
            label: 'Ventes en attente',
            color: isDark
                ? const Color(0xFF60A5FA)
                : AppColors.dashboardPendingShortcut,
            onTap: () => _selectView('vente-attente'),
          ),
        ),
      ],
    );
  }

  Widget _buildProductSearch() {
    return TextField(
      controller: _productSearchController,
      onChanged: (value) => setState(() => _productSearch = value),
      decoration: InputDecoration(
        hintText: 'Rechercher un produit, un service...',
        prefixIcon: Icon(
          LucideIcons.search,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        suffixIcon: _productSearchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Effacer la recherche',
                onPressed: () {
                  _productSearchController.clear();
                  setState(() => _productSearch = '');
                },
                icon: const Icon(Icons.close),
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.zero),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: Theme.of(context).dividerColor),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    );
  }

  Widget _buildProductGrid() {
    if (_products.isEmpty) {
      return _panel(
        child: Center(
          child: Text(
            'Aucun produit actif.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return _panel(
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: _visibleProducts.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          mainAxisExtent: 64,
        ),
        itemBuilder: (context, index) {
          final product = _visibleProducts[index];
          final category = _categories
              .where((item) => item.id == product.categoryId)
              .firstOrNull;
          return InkWell(
            mouseCursor: SystemMouseCursors.click,
            onHover: (hovering) {
              if (hovering && _hoveredProductId != product.id) {
                setState(() => _hoveredProductId = product.id);
              } else if (!hovering && _hoveredProductId == product.id) {
                setState(() => _hoveredProductId = null);
              }
            },
            onTap: () => _addProduct(product),
            onSecondaryTap: () => _selectProductDetail(product),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: _hoveredProductId == product.id
                    ? Border.all(color: AppColors.orange, width: 1)
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          category?.name ?? product.code,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      const SizedBox(width: _productCategoryPriceGap),
                      Text(
                        _money(product.unitPrice),
                        style: const TextStyle(
                          color: AppColors.orange,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDashboard() {
    final summary = _asMap(_dashboard['summary']) ?? {};
    final monthly = _asMaps(_asMap(_dashboard['charts'])?['monthly_sales']);
    final byStatus = _asMaps(_asMap(_dashboard['charts'])?['orders_by_status']);
    final maximum = monthly.fold<double>(
      1,
      (value, item) => math.max(value, _number(item['total'])),
    );

    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: _dashboardPanel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VENTES MENSUELLES',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: monthly.map((month) {
                            final height =
                                0.12 + 0.82 * _number(month['total']) / maximum;
                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: FractionallySizedBox(
                                          heightFactor: height,
                                          widthFactor: 0.72,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: month == monthly.last
                                                  ? AppColors.orange
                                                  : AppColors.bleu2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      month['month']?.toString().substring(5) ??
                                          '',
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontSize: 9,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dashboardPanel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RÉPARTITION DES COMMANDES',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: SizedBox(
                            width: 122,
                            height: 122,
                            child: CustomPaint(
                              painter: _StatusDonutPainter(byStatus),
                              child: Center(
                                child: Icon(
                                  LucideIcons.receiptText,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 26,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          height: 86,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _Metric(
                label: 'VENTES DU JOUR',
                value: '${summary['today_tickets_count'] ?? 0} tickets',
              ),
              _Metric(
                label: 'CHIFFRE D’AFFAIRES',
                value: _money(summary['today_sales_total']),
              ),
              _Metric(
                label: 'COMMANDES EN COURS',
                value: '${summary['orders_in_progress'] ?? 0}',
              ),
              _Metric(
                label: 'TICKETS REMBOURSÉS',
                value: '${summary['today_refunded_tickets_count'] ?? 0}',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTicketPanel() {
    final previewItems = _asMaps(_totals['items']);
    return Container(
      margin: const EdgeInsets.only(top: 18, left: 12, right: 18, bottom: 18),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF273449)
            : const Color(0xFFE5EAF0),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: AppColors.bleu,
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ticket en cours',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  _activeDraftId == null
                      ? 'Nouveau'
                      : 'En attente #$_activeDraftId',
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          if (_selectedCustomer != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E3A5F)
                  : const Color(0xFFEAF2FA),
              child: Text(
                _selectedCustomer!.name,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Expanded(
            child: _ticket.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Aucun article. Cliquez sur un produit pour l’ajouter.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: _ticket.length,
                    itemBuilder: (context, index) {
                      final line = _ticket[index];
                      final preview = index < previewItems.length
                          ? previewItems[index]
                          : <String, dynamic>{};
                      return InkWell(
                        onDoubleTap: () => _editLine(index),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: Theme.of(context).dividerColor,
                                style: BorderStyle.solid,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      line.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Qté: ${preview['quantity'] ?? line.quantity} ${line.unit}',
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                _money(preview['total']),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (!line.isDimensionLine) ...[
                                IconButton(
                                  tooltip: 'Ajouter une unité',
                                  onPressed: () => _changeQuantity(index, 1),
                                  icon: const Icon(LucideIcons.plus, size: 15),
                                ),
                                IconButton(
                                  tooltip: 'Retirer une unité',
                                  onPressed: () => _changeQuantity(index, -1),
                                  icon: const Icon(LucideIcons.minus, size: 15),
                                ),
                              ],
                              IconButton(
                                tooltip: 'Supprimer',
                                onPressed: () => _removeTicketLine(index),
                                icon: const Icon(
                                  LucideIcons.trash2,
                                  size: 16,
                                  color: AppColors.rouge,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          _buildTotals(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ActionButton(
                        icon: LucideIcons.percent,
                        label: 'Remise',
                        onTap: _editDiscount,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ActionButton(
                        icon: LucideIcons.user,
                        label: 'Client',
                        onTap: _selectCustomer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final buttonWidth = (constraints.maxWidth - 12) / 3;
                    if (_availablePaymentMethods.isEmpty) {
                      return const Text(
                        'Aucun mode de paiement actif. Contactez un administrateur.',
                        style: TextStyle(color: AppColors.rouge, fontSize: 11),
                      );
                    }
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _cashierPaymentOptions
                          .map(
                            (method) => SizedBox(
                              width: buttonWidth,
                              child: _ActionButton(
                                icon: method.icon,
                                label: _paymentMethods[method.key] == true
                                    ? method.buttonLabel
                                    : '${method.buttonLabel} • Inactif',
                                onTap: _paymentMethods[method.key] == true
                                    ? () => _openPayment(method.key)
                                    : null,
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 74,
                        child: FilledButton.icon(
                          onPressed:
                              _ticket.isEmpty ||
                                  _availablePaymentMethods.isEmpty
                              ? null
                              : () => _openPayment(),
                          icon: const Icon(LucideIcons.checkCircle, size: 28),
                          label: const Text(
                            'PAYER',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.vert,
                            shape: const RoundedRectangleBorder(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        children: [
                          _ActionButton(
                            icon: LucideIcons.save,
                            label: 'Attente',
                            onTap: _activeDraftId == null ? _holdTicket : null,
                          ),
                          const SizedBox(height: 4),
                          _ActionButton(
                            icon: LucideIcons.xCircle,
                            label: 'Annuler',
                            danger: true,
                            onTap: _ticket.isEmpty ? null : _cancelTicket,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: () => _selectView('historique-ventes'),
                    icon: const Icon(LucideIcons.receiptText, size: 17),
                    label: const Text('Voir ticket'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.bleu,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashierPanel() {
    final panel = _cashierPanel;
    if (panel == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final width = math.min(420.0, MediaQuery.sizeOf(context).width * 0.42);
    final title = switch (panel) {
      'customer' => 'Sélectionner un client',
      'payment' => 'Règlement du ticket',
      'discount' => 'Appliquer une remise',
      _ =>
        _editingLineIndex != null && _ticket[_editingLineIndex!].isDimensionLine
            ? 'Modifier les dimensions'
            : 'Modifier la quantité',
    };

    return Material(
      color: theme.colorScheme.surface,
      elevation: 18,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: theme.dividerColor)),
        ),
        child: Column(
          children: [
            Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(bottom: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: _closeCashierPanel,
                    icon: const Icon(LucideIcons.x),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildCashierPanelBody(panel)),
            _buildCashierPanelActions(panel),
          ],
        ),
      ),
    );
  }

  Widget _buildCashierPanelBody(String panel) {
    switch (panel) {
      case 'customer':
        final query = _customerSearch.toLowerCase();
        final customers = _customers.where((customer) {
          return customer.name.toLowerCase().contains(query) ||
              (customer.phone ?? '').toLowerCase().contains(query);
        }).toList();
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _drawerCustomerSearchController,
                autofocus: true,
                onChanged: (value) => setState(() => _customerSearch = value),
                decoration: const InputDecoration(
                  hintText: 'Rechercher par nom ou téléphone',
                  prefixIcon: Icon(LucideIcons.search),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: customers.isEmpty
                    ? const Center(child: Text('Aucun client correspondant.'))
                    : ListView.separated(
                        itemCount: customers.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final customer = customers[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            title: Text(customer.name),
                            subtitle: Text(
                              customer.phone ??
                                  customer.customerType ??
                                  'Client',
                            ),
                            onTap: () {
                              final before = _captureTicketSnapshot();
                              setState(() {
                                _selectedCustomer = customer;
                                if (_activeDraftId != null) {
                                  _activeDraftDirty = true;
                                }
                                _cashierPanel = null;
                              });
                              _recordTicketChange(before);
                              _queuePreview();
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      case 'payment':
        final methods = _availablePaymentMethods;
        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            DropdownButtonFormField<String>(
              initialValue:
                  methods.any((option) => option.key == _selectedPaymentMethod)
                  ? _selectedPaymentMethod
                  : null,
              decoration: const InputDecoration(labelText: 'Mode de paiement'),
              items: methods
                  .map(
                    (option) => DropdownMenuItem(
                      value: option.key,
                      child: Text(option.label),
                    ),
                  )
                  .toList(),
              onChanged: (method) {
                if (method == null) return;
                setState(() => _selectedPaymentMethod = method);
                _refreshPaymentPreview(_drawerPaymentAmountController.text);
              },
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _drawerPaymentAmountController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(labelText: 'Montant reçu'),
              onChanged: _refreshPaymentPreview,
            ),
            const SizedBox(height: 18),
            _receiptLine(
              'Total à régler',
              _money(_totals['total_amount']),
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            _receiptLine(
              'Monnaie à rendre',
              _money(_totals['change_returned']),
              foregroundColor: Theme.of(context).colorScheme.onSurface,
            ),
            if (_previewError != null) ...[
              const SizedBox(height: 8),
              Text(
                _previewError!,
                style: const TextStyle(color: AppColors.rouge, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            CashierNumericKeypad(
              controller: _drawerPaymentAmountController,
              onChanged: _refreshPaymentPreview,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.info,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Le paiement est enregistré dans la caisse. Vérifiez séparément le transfert sur le terminal ou le compte choisi.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      case 'discount':
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _drawerDiscountController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Montant de la remise (FCFA)',
                ),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: Center(
                  child: CashierNumericKeypad(
                    controller: _drawerDiscountController,
                  ),
                ),
              ),
            ],
          ),
        );
      case 'edit-line':
        final line = _editingLineIndex == null
            ? null
            : _ticket[_editingLineIndex!];
        if (line == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (line.isDimensionLine)
                Row(
                  children: [
                    if (line.showsLengthField)
                      Expanded(
                        child: TextField(
                          controller: _drawerLengthController,
                          autofocus: _editingDimensionField == 0,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          onTap: () =>
                              setState(() => _editingDimensionField = 0),
                          decoration: InputDecoration(
                            labelText: line.lengthLabel,
                            suffixIcon: _editingDimensionField == 0
                                ? const Icon(LucideIcons.keyboard, size: 18)
                                : null,
                          ),
                        ),
                      ),
                    if (line.showsLengthField && line.showsWidthField)
                      const SizedBox(width: 12),
                    if (line.showsWidthField)
                      Expanded(
                        child: TextField(
                          controller: _drawerWidthController,
                          autofocus: _editingDimensionField == 1,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          onTap: () =>
                              setState(() => _editingDimensionField = 1),
                          decoration: InputDecoration(
                            labelText: line.widthLabel,
                            suffixIcon: _editingDimensionField == 1
                                ? const Icon(LucideIcons.keyboard, size: 18)
                                : null,
                          ),
                        ),
                      ),
                  ],
                )
              else
                TextField(
                  controller: _drawerQuantityController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Quantité (${line.unit})',
                  ),
                ),
              if (line.isDimensionLine) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Quantité calculée : ${NumberFormat('#,##0.##', 'fr_FR').format(_number(_drawerLengthController.text) * _number(_drawerWidthController.text))} ${line.unit}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: CashierNumericKeypad(
                    controller: line.isDimensionLine
                        ? _activeDimensionController
                        : _drawerQuantityController,
                    onChanged: line.isDimensionLine
                        ? (_) => setState(() {})
                        : null,
                  ),
                ),
              ),
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCashierPanelActions(String panel) {
    if (panel == 'customer') {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              _closeCashierPanel();
              _createClient();
            },
            icon: const Icon(LucideIcons.userPlus),
            label: const Text('Créer un nouveau client'),
          ),
        ),
      );
    }
    if (panel == 'payment' || panel == 'discount' || panel == 'edit-line') {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _closeCashierPanel,
                child: const Text('Annuler'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: switch (panel) {
                  'payment' =>
                    _saving ||
                            _calculatingPayment ||
                            _previewError != null ||
                            _selectedPaymentMethod == null
                        ? null
                        : () => _confirmPayment(
                            _selectedPaymentMethod!,
                            _drawerPaymentAmountController.text,
                          ),
                  'discount' => _applyDiscount,
                  _ => _applyLineEdit,
                },
                child: Text(panel == 'payment' ? 'Encaisser' : 'Appliquer'),
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildTotals() {
    final hasTotals = _totals.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(
        children: [
          _TotalRow(
            label: 'Sous-total',
            value: hasTotals ? _money(_totals['subtotal']) : '0 F',
          ),
          if (_number(_totals['discount_amount']) > 0)
            _TotalRow(
              label: 'Remise',
              value: '- ${_money(_totals['discount_amount'])}',
            ),
          _TotalRow(
            label: 'TVA',
            value: hasTotals ? _money(_totals['tax_amount']) : '0 F',
          ),
          const Divider(),
          _TotalRow(
            label: 'TOTAL',
            value: hasTotals ? _money(_totals['total_amount']) : '0 F',
            emphasized: true,
          ),
          if (_previewError != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _previewError!,
                style: const TextStyle(color: AppColors.rouge, fontSize: 10),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDetailsPanel() {
    final kind = _selectedDetails?['kind'];
    return Container(
      margin: const EdgeInsets.only(top: 18, right: 18, bottom: 18),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            color: AppColors.bleu,
            alignment: Alignment.centerLeft,
            child: Text(
              kind == 'client'
                  ? 'Détails du client'
                  : kind == 'product'
                  ? 'Détails du produit'
                  : kind == 'sale'
                  ? 'Détails de la vente'
                  : kind == 'document'
                  ? 'Détails du document'
                  : 'Détails / Actions',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _buildDetailContent(kind),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBulkSelectionPanel() {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 18, right: 18, bottom: 18),
      padding: const EdgeInsets.all(20),
      color: theme.colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.listChecks,
              size: 32,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              '$_bulkSelectionCount éléments sélectionnés',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Utilisez Exporter dans la barre d’outils pour créer le fichier Excel.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailContent(String? kind) {
    if (kind == 'client') {
      final client = _selectedDetails?['client'] as Customer?;
      if (client == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Detail(label: 'Nom', value: client.name),
          _Detail(label: 'Type', value: client.customerType ?? 'Entreprise'),
          _Detail(label: 'Téléphone', value: client.phone ?? '—'),
          _Detail(label: 'E-mail', value: client.email ?? '—'),
          _Detail(label: 'IFU', value: client.ifuNumber ?? '—'),
          const Spacer(),
          if (client.isActive) ...[
            _detailAction(
              icon: LucideIcons.package,
              label: 'Établir une vente',
              onTap: () {
                setState(() {
                  _selectedCustomer = client;
                  _view = 'caisse';
                });
              },
            ),
            const SizedBox(height: 8),
            _detailAction(
              icon: LucideIcons.pencil,
              label: 'Modifier le client',
              onTap: () => _editClient(client),
            ),
            const SizedBox(height: 8),
            _detailAction(
              icon: LucideIcons.userRoundX,
              label: 'Désactiver le client',
              foregroundColor: AppColors.rouge,
              onTap: () => _deactivateClient(client),
            ),
          ] else ...[
            _detailAction(
              icon: LucideIcons.userRoundCheck,
              label: 'Réactiver le client',
              onTap: () => _reactivateClient(client),
            ),
            const SizedBox(height: 8),
            _detailAction(
              icon: LucideIcons.trash2,
              label: 'Supprimer définitivement',
              foregroundColor: AppColors.rouge,
              onTap: () => _permanentlyDeleteClient(client),
            ),
          ],
        ],
      );
    }
    if (kind == 'product') {
      final product = _selectedDetails?['product'] as Product?;
      if (product == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Detail(label: 'Code', value: product.code),
          _Detail(label: 'Nom', value: product.name),
          _Detail(label: 'Prix', value: _money(product.unitPrice)),
          const Spacer(),
          _detailAction(
            icon: LucideIcons.plus,
            label: 'Ajouter au ticket',
            onTap: _addSelectedProduct,
          ),
        ],
      );
    }
    if (kind == 'document') {
      final document = _asMap(_selectedDetails?['document']) ?? {};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Detail(
            label: 'Numéro',
            value:
                document['order_number']?.toString() ??
                document['quote_number']?.toString() ??
                '—',
          ),
          _Detail(label: 'Client', value: _customerName(document)),
          _Detail(
            label: 'Montant',
            value: _money(
              document['total_amount'] ?? document['estimated_amount'],
            ),
          ),
          _Detail(
            label: 'Statut',
            value: document['status']?.toString() ?? '—',
          ),
        ],
      );
    }
    if (kind == 'sale') {
      final sale = _asMap(_selectedDetails?['sale']) ?? {};
      final cancelled = sale['status'] == 'cancelled';
      return Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _Detail(
                  label: 'Numéro',
                  value: sale['order_number']?.toString() ?? '—',
                ),
                _Detail(label: 'Date', value: _date(sale['order_date'])),
                _Detail(label: 'Client', value: _customerName(sale)),
                _Detail(
                  label: 'Caissier',
                  value: _asMap(sale['user'])?['name']?.toString() ?? '—',
                ),
                _Detail(
                  label: 'Statut de la vente',
                  value: sale['status']?.toString() ?? '—',
                ),
                _Detail(
                  label: 'État du paiement',
                  value: sale['payment_status']?.toString() ?? '—',
                ),
                _Detail(label: 'Sous-total', value: _money(sale['subtotal'])),
                _Detail(
                  label: 'Remise',
                  value: _money(sale['discount_amount']),
                ),
                _Detail(label: 'TVA', value: _money(sale['tax_amount'])),
                _Detail(label: 'Total', value: _money(sale['total_amount'])),
                _Detail(label: 'Payé', value: _money(sale['paid_amount'])),
                _Detail(
                  label: 'Reste à payer',
                  value: _money(sale['due_amount']),
                ),
                _Detail(
                  label: 'Montant remboursé',
                  value: _money(sale['refunded_amount']),
                ),
                if (cancelled && sale['cancellation_reason'] != null)
                  _Detail(
                    label: 'Motif d’annulation',
                    value: sale['cancellation_reason'].toString(),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _detailAction(
            icon: Icons.edit_outlined,
            label: _loadingSaleEditor ? 'Chargement…' : 'Modifier la vente',
            onTap: cancelled || _loadingSaleEditor
                ? null
                : () => _editHistoricalSale(sale),
          ),
          const SizedBox(height: 8),
          _detailAction(
            icon: Icons.block_outlined,
            label: cancelled ? 'Vente déjà annulée' : 'Annuler / rembourser',
            foregroundColor: AppColors.rouge,
            onTap: cancelled ? null : () => _cancelHistoricalSale(sale),
          ),
          const SizedBox(height: 8),
          _detailAction(
            icon: LucideIcons.receiptText,
            label: _loadingReceipt
                ? 'Chargement du ticket…'
                : 'Voir / imprimer le ticket',
            onTap: _loadingReceipt ? null : () => _showOrderReceipt(sale),
          ),
        ],
      );
    }
    return Center(
      child: Text(
        'Sélectionnez un élément dans la liste.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _detailAction({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    Color? foregroundColor,
  }) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor:
              foregroundColor ?? Theme.of(context).colorScheme.primary,
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          side: BorderSide.none,
          shape: const RoundedRectangleBorder(),
        ),
      ),
    );
  }

  Widget _buildModuleView() {
    switch (_view) {
      case 'profil':
        return _buildProfile();
      case 'historique-ventes':
        return _buildSalesHistory();
      case 'clients':
        return _buildClients();
      case 'documents':
        return _buildDocuments();
      case 'produits':
        return _buildProducts();
      case 'stock':
        return _buildStock();
      case 'rapports':
        return _buildReports();
      case 'parametres':
        return _buildSettings();
      case 'nouveau-client':
        return _buildNewClientForm();
      case 'nouveau-devis':
        return _buildNewQuoteForm();
      case 'vente-attente':
        return _buildPendingOrders();
      default:
        return _buildDashboard();
    }
  }

  Widget _buildClients() {
    final visibleCustomers = _showInactiveCustomers
        ? _inactiveCustomers
        : _customers;
    final allSelected =
        visibleCustomers.isNotEmpty &&
        _selectedCustomerIds.length == visibleCustomers.length;
    return _tablePanel(
      title: _showInactiveCustomers
          ? 'Clients désactivés'
          : 'Clients & Fournisseurs',
      showCheckboxColumn: true,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Actifs')),
              ButtonSegment(value: true, label: Text('Désactivés')),
            ],
            selected: {_showInactiveCustomers},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                _setCustomerListMode(selection.first),
          ),
          const SizedBox(width: 8),
          _smallButton(
            allSelected ? 'Tout désélectionner' : 'Tout sélectionner',
            onPressed: _toggleAllCustomerSelection,
          ),
          const SizedBox(width: 8),
          _smallButton('Nouveau', primary: true, onPressed: _createClient),
        ],
      ),
      headers: const ['Nom', 'Type', 'Téléphone'],
      rows: visibleCustomers.map((customer) {
        return _dataRow(
          [
            customer.name,
            customer.customerType ?? 'Entreprise',
            customer.phone ?? '—',
          ],
          null,
          selected: _selectedCustomerIds.contains(customer.id),
          onSelectChanged: (selected) =>
              _toggleCustomerSelection(customer.id, selected),
          firstCellTap: () => _selectClientDetail(customer),
        );
      }).toList(),
      emptyMessage: _showInactiveCustomers
          ? 'Aucun client désactivé.'
          : 'Aucun client actif.',
    );
  }

  Widget _buildDocuments() {
    final rows =
        <Map<String, dynamic>>[
          ..._orders.map((order) => {...order, '_type': 'Facture'}),
          ..._inquiries.map((inquiry) => {...inquiry, '_type': 'Devis'}),
        ]..sort((a, b) {
          final left = DateTime.tryParse(
            (a['order_date'] ?? a['created_at'] ?? '').toString(),
          );
          final right = DateTime.tryParse(
            (b['order_date'] ?? b['created_at'] ?? '').toString(),
          );
          return (right ?? DateTime(1970)).compareTo(left ?? DateTime(1970));
        });
    return _tablePanel(
      title: 'Documents & Devis',
      action: _smallButton(
        'Nouveau',
        primary: true,
        onPressed: () => _selectView('nouveau-devis'),
      ),
      headers: const ['N°', 'Type', 'Client', 'Montant'],
      rows: rows.map((document) {
        return _dataRow([
          document['order_number']?.toString() ??
              document['quote_number']?.toString() ??
              '—',
          document['_type'].toString(),
          _customerName(document),
          _money(document['total_amount'] ?? document['estimated_amount']),
        ], () => _selectDocument(document));
      }).toList(),
    );
  }

  Widget _buildProducts() {
    final allSelected =
        _products.isNotEmpty && _selectedProductIds.length == _products.length;
    return _tablePanel(
      title: 'Produits & Tarifs',
      showCheckboxColumn: true,
      action: _smallButton(
        allSelected ? 'Tout désélectionner' : 'Tout sélectionner',
        onPressed: _toggleAllProductSelection,
      ),
      headers: const ['Code', 'Produit', 'Prix'],
      rows: _products.map((product) {
        return _dataRow(
          [product.code, product.name, _money(product.unitPrice)],
          null,
          selected: _selectedProductIds.contains(product.id),
          onSelectChanged: (selected) =>
              _toggleProductSelection(product.id, selected),
          firstCellTap: () => _selectProductDetail(product),
        );
      }).toList(),
    );
  }

  Widget _buildReports() {
    return Column(
      children: [
        _formHeader(
          'Rapports de Caisse',
          'Synthèse de la session en cours. Utilisez Exporter pour enregistrer le rapport PDF ou Imprimer pour l’imprimer.',
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: _buildDashboard(),
          ),
        ),
      ],
    );
  }

  Widget _buildPendingOrders() {
    return _tablePanel(
      title: 'Ventes en attente',
      headers: const ['N°', 'Client', 'Montant', 'Action'],
      rows: _pendingOrders.map((order) {
        final id = int.tryParse(order['id']?.toString() ?? '');
        return _dataRow(
          [
            order['order_number']?.toString() ?? '—',
            _customerName(order),
            _money(order['total_amount']),
            'Reprendre',
          ],
          id == null ? null : () => _resumePending(order),
          lastCellPrimary: true,
        );
      }).toList(),
      emptyMessage: 'Aucune vente en attente.',
    );
  }

  Widget _buildSalesHistory() {
    final sales = _orders.where((order) => order['status'] != 'draft').toList();
    return _tablePanel(
      title: _sessionHistorySession == null
          ? 'Historique des ventes'
          : 'Historique des ventes de la session',
      headers: const ['N°', 'Date', 'Client', 'Total', 'Payé', 'Reste', 'État'],
      rows: sales.map((sale) {
        return _dataRow(
          [
            sale['order_number']?.toString() ?? '—',
            _date(sale['order_date']),
            _customerName(sale),
            _money(sale['total_amount']),
            _money(sale['paid_amount']),
            _money(sale['due_amount']),
            sale['payment_status']?.toString() ??
                sale['status']?.toString() ??
                '—',
          ],
          () {
            setState(() {
              _selectedDetails = {'kind': 'sale', 'sale': sale};
            });
          },
        );
      }).toList(),
      emptyMessage: 'Aucune vente enregistrée.',
    );
  }

  Widget _buildStock() {
    return _panel(
      child: Column(
        children: [
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            alignment: Alignment.centerLeft,
            child: Text(
              'État des Stocks',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                'Les quantités et mouvements seront disponibles avec le module Stock.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettings() {
    return const SettingsScreen();
  }

  Widget _buildProfile() {
    final user = AuthState().currentUser;
    if (user == null) {
      return const Center(child: Text('Profil utilisateur indisponible.'));
    }

    final initials = user.name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return _panel(
      child: Column(
        children: [
          _formHeader(
            'Mon profil',
            'Informations du compte utilisateur connecté.',
          ),
          Expanded(
            child: Center(
              child: Container(
                width: 620,
                padding: const EdgeInsets.all(24),
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      child: Text(
                        initials.isEmpty ? 'U' : initials,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      user.name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _userRole,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Divider(),
                    const SizedBox(height: 8),
                    _profileInfoRow('E-mail', user.email),
                    _profileInfoRow('Téléphone', user.phone ?? '—'),
                    _profileInfoRow('Identifiant', '${user.id}'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileInfoRow(String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewClientForm() {
    return _panel(
      child: Column(
        children: [
          _formHeader(
            _clientBeingEdited == null
                ? 'Nouveau Client'
                : 'Modifier le client',
            _clientBeingEdited == null
                ? 'Renseignez les informations du client pour sa fiche.'
                : 'Modifiez les informations de la fiche client.',
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  TextField(
                    controller: _clientNameController,
                    decoration: _fieldDecoration(
                      'Nom / Raison sociale',
                      hint: 'Ex. : ONG Espoir',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _clientType,
                          decoration: _fieldDecoration('Type de client'),
                          items: const [
                            DropdownMenuItem(
                              value: 'entreprise',
                              child: Text('Entreprise'),
                            ),
                            DropdownMenuItem(value: 'ong', child: Text('ONG')),
                            DropdownMenuItem(
                              value: 'institution',
                              child: Text('Institution'),
                            ),
                            DropdownMenuItem(value: 'pme', child: Text('PME')),
                            DropdownMenuItem(
                              value: 'particulier',
                              child: Text('Particulier'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _clientType = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _clientIfuController,
                          decoration: _fieldDecoration('Numéro IFU'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _clientPhoneController,
                          keyboardType: TextInputType.phone,
                          decoration: _fieldDecoration(
                            'Téléphone',
                            hint: '+226 ...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _clientEmailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: _fieldDecoration('Adresse e-mail'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _clientAddressController,
                    decoration: _fieldDecoration('Adresse'),
                  ),
                  const SizedBox(height: 14),
                  RawAutocomplete<String>(
                    textEditingController: _clientCityController,
                    focusNode: _clientCityFocusNode,
                    optionsBuilder: (value) {
                      final query = _normalizeCitySearch(value.text.trim());
                      if (query.isEmpty) return _majorBurkinabeCities;
                      return _majorBurkinabeCities.where(
                        (city) => _normalizeCitySearch(city).contains(query),
                      );
                    },
                    optionsViewBuilder: (context, onSelected, options) {
                      final theme = Theme.of(context);
                      return Align(
                        alignment: Alignment.topLeft,
                        child: Material(
                          color: theme.colorScheme.surface,
                          elevation: 4,
                          shape: RoundedRectangleBorder(
                            side: BorderSide(color: theme.dividerColor),
                            borderRadius: BorderRadius.zero,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxHeight: 240,
                              maxWidth: 450,
                            ),
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final city = options.elementAt(index);
                                return ListTile(
                                  dense: true,
                                  title: Text(city),
                                  onTap: () => onSelected(city),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                    fieldViewBuilder:
                        (context, controller, focusNode, onFieldSubmitted) {
                          return TextField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: _fieldDecoration(
                              'Ville',
                              hint: 'Saisissez ou sélectionnez une ville',
                            ),
                            onSubmitted: (_) => onFieldSubmitted(),
                          );
                        },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _clientNotesController,
                    minLines: 3,
                    maxLines: 4,
                    decoration: _fieldDecoration('Notes'),
                  ),
                ],
              ),
            ),
          ),
          _formActions(
            'Annuler',
            'Enregistrer',
            onCancel: () {
              _clientBeingEdited = null;
              _selectView('clients');
            },
            onSubmit: _saveCustomer,
          ),
        ],
      ),
    );
  }

  Widget _buildNewQuoteForm() {
    return _panel(
      child: Column(
        children: [
          _formHeader(
            'Nouveau Devis',
            'Choisissez le client et le produit à chiffrer.',
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: _quoteCustomerId,
                    decoration: _fieldDecoration('Client'),
                    items: _customers
                        .map(
                          (customer) => DropdownMenuItem(
                            value: customer.id,
                            child: Text(customer.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _quoteCustomerId = value),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: _quoteProductId,
                    decoration: _fieldDecoration('Produit'),
                    items: _products
                        .map(
                          (product) => DropdownMenuItem(
                            value: product.id,
                            child: Text(product.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _quoteProductId = value),
                  ),
                ],
              ),
            ),
          ),
          _formActions(
            'Annuler',
            'Créer',
            onCancel: () => _selectView('caisse'),
            onSubmit: _saveQuote,
          ),
        ],
      ),
    );
  }

  Widget _formHeader(String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _formActions(
    String cancelLabel,
    String submitLabel, {
    required VoidCallback onCancel,
    required VoidCallback onSubmit,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          _smallButton(cancelLabel, onPressed: onCancel),
          const SizedBox(width: 8),
          _smallButton(submitLabel, primary: true, onPressed: onSubmit),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, {String? hint}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: Theme.of(context).dividerColor),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: AppColors.bleu2, width: 1.5),
      ),
    );
  }

  Widget _tablePanel({
    required String title,
    required List<String> headers,
    required List<DataRow> rows,
    Widget? action,
    bool showCheckboxColumn = false,
    String emptyMessage = 'Aucune donnée.',
  }) {
    return _panel(
      child: Column(
        children: [
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Row(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                ?action,
              ],
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      emptyMessage,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        showCheckboxColumn: showCheckboxColumn,
                        horizontalMargin: 16,
                        columnSpacing: 28,
                        headingRowHeight: 44,
                        dataRowMinHeight: 48,
                        dataRowMaxHeight: 58,
                        headingRowColor: WidgetStatePropertyAll(
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                        ),
                        headingTextStyle: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        dataTextStyle: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 12,
                        ),
                        columns: headers
                            .map((header) => DataColumn(label: Text(header)))
                            .toList(),
                        rows: rows,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  DataRow _dataRow(
    List<String> values,
    VoidCallback? onTap, {
    bool lastCellPrimary = false,
    bool selected = false,
    ValueChanged<bool?>? onSelectChanged,
    VoidCallback? firstCellTap,
  }) {
    return DataRow(
      selected: selected,
      onSelectChanged:
          onSelectChanged ?? (onTap == null ? null : (_) => onTap()),
      cells: values.asMap().entries.map((entry) {
        if (entry.key == 0 && firstCellTap != null) {
          return DataCell(Text(entry.value), onTap: firstCellTap);
        }
        if (lastCellPrimary && entry.key == values.length - 1) {
          return DataCell(
            TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.bleu,
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: const RoundedRectangleBorder(),
              ),
              child: Text(
                entry.value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            onTap: onTap,
          );
        }
        return DataCell(Text(entry.value));
      }).toList(),
    );
  }

  Widget _smallButton(
    String label, {
    bool primary = false,
    VoidCallback? onPressed,
  }) {
    return SizedBox(
      height: 36,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: primary
              ? AppColors.bleu
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: primary
              ? Colors.white
              : Theme.of(context).colorScheme.onSurface,
          side: BorderSide.none,
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  Widget _panel({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      padding: padding,
      child: child,
    );
  }

  Widget _dashboardPanel({required Widget child, EdgeInsets? padding}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF374151)
            : AppColors.dashboardPanelBackground,
        border: Border.all(
          color: isDark
              ? const Color(0xFF6B7280)
              : AppColors.dashboardPanelBorder,
        ),
      ),
      padding: padding,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _DashboardPanelArtworkPainter()),
          child,
        ],
      ),
    );
  }

  String _customerName(Map<String, dynamic> value) {
    final customer = _asMap(value['customer']);
    return customer?['name']?.toString() ?? 'Comptoir';
  }
}

class _UndoRedoEntry {
  _UndoRedoEntry({required VoidCallback undo, required VoidCallback redo})
    : textController = null,
      beforeText = null,
      afterText = null,
      undoAction = undo,
      redoAction = redo;

  _UndoRedoEntry.forText(
    this.textController,
    TextEditingValue before,
    TextEditingValue after,
  ) : beforeText = before,
      afterText = after,
      undoAction = null,
      redoAction = null;

  final TextEditingController? textController;
  final TextEditingValue? beforeText;
  TextEditingValue? afterText;
  final VoidCallback? undoAction;
  final VoidCallback? redoAction;

  void undo() {
    if (textController != null) {
      textController!.value = beforeText!;
    } else {
      undoAction!();
    }
  }

  void redo() {
    if (textController != null) {
      textController!.value = afterText!;
    } else {
      redoAction!();
    }
  }
}

class _TicketSnapshot {
  const _TicketSnapshot({
    required this.lines,
    required this.selectedCustomer,
    required this.discount,
    required this.activeDraftId,
    required this.activeDraftDirty,
  });

  final List<_TicketLine> lines;
  final Customer? selectedCustomer;
  final String discount;
  final int? activeDraftId;
  final bool activeDraftDirty;
}

class _TicketLine {
  final int? productId;
  final String name;
  final String unit;
  final double unitPrice;
  final double taxRate;
  final bool isDimensionLine;
  final bool lengthField;
  final bool widthField;
  final String lengthLabel;
  final String widthLabel;
  double quantity;
  double? length;
  double? width;

  bool get showsLengthField => lengthField;
  bool get showsWidthField => widthField;

  _TicketLine copy() => _TicketLine(
    productId: productId,
    name: name,
    unit: unit,
    unitPrice: unitPrice,
    taxRate: taxRate,
    quantity: quantity,
    length: length,
    width: width,
    isDimensionLine: isDimensionLine,
    lengthField: lengthField,
    widthField: widthField,
    lengthLabel: lengthLabel,
    widthLabel: widthLabel,
  );

  _TicketLine({
    required this.productId,
    required this.name,
    required this.unit,
    required this.unitPrice,
    required this.taxRate,
    required this.quantity,
    this.length,
    this.width,
    this.isDimensionLine = false,
    this.lengthField = true,
    this.widthField = true,
    this.lengthLabel = 'Longueur (m)',
    this.widthLabel = 'Largeur (m)',
  });

  factory _TicketLine.fromProduct(Product product) {
    return _TicketLine(
      productId: product.id,
      name: product.name,
      unit: product.unit,
      unitPrice: product.unitPrice,
      taxRate: product.taxRate,
      quantity: 1,
      length: product.allowDimensions ? product.defaultLength : null,
      width: product.allowDimensions ? product.defaultWidth : null,
      isDimensionLine: product.allowDimensions,
      lengthField: product.lengthField,
      widthField: product.widthField,
      lengthLabel: product.lengthLabel,
      widthLabel: product.widthLabel,
    );
  }
}

class _SaleEditDialog extends StatefulWidget {
  const _SaleEditDialog({required this.order});

  final Map<String, dynamic> order;

  @override
  State<_SaleEditDialog> createState() => _SaleEditDialogState();
}

class _SaleEditDialogState extends State<_SaleEditDialog> {
  late final TextEditingController _orderDiscountController;
  late final TextEditingController _notesController;
  late final List<_EditableSaleLine> _items;

  @override
  void initState() {
    super.initState();
    _orderDiscountController = TextEditingController(
      text: widget.order['order_discount_amount']?.toString() ?? '0',
    );
    _notesController = TextEditingController(
      text: widget.order['notes']?.toString() ?? '',
    );
    final existingItems = widget.order['items'];
    _items = existingItems is Iterable
        ? existingItems
              .whereType<Map>()
              .map(
                (item) =>
                    _EditableSaleLine.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : [];
  }

  @override
  void dispose() {
    _orderDiscountController.dispose();
    _notesController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _payload() => {
    if (widget.order['customer_id'] != null)
      'customer_id': widget.order['customer_id'],
    'notes': _notesController.text.trim(),
    'discount_amount':
        double.tryParse(_orderDiscountController.text.replaceAll(',', '.')) ??
        0,
    'items': _items.map((item) => item.toJson()).toList(),
  };

  Widget _numberField(String label, TextEditingController controller) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  void _addItem() {
    setState(() {
      _items.add(_EditableSaleLine.empty());
    });
  }

  void _removeItem(int index) {
    setState(() {
      _items.removeAt(index).dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = math.min(560.0, MediaQuery.sizeOf(context).height * 0.75);
    return AlertDialog(
      title: Text('Modifier ${widget.order['order_number'] ?? 'la vente'}'),
      content: SizedBox(
        width: 760,
        height: maxHeight,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _orderDiscountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Remise générale',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _notesController,
                    decoration: const InputDecoration(
                      labelText: 'Notes',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Si le nouveau total est inférieur au montant payé, la différence sera comptabilisée comme remboursement. L’application ne déclenche pas de transfert d’argent.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _addItem,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ajouter une ligne'),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _items.isEmpty
                  ? const Center(child: Text('Ajoutez au moins un article.'))
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: Theme.of(context).dividerColor,
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: item.designation,
                                      decoration: const InputDecoration(
                                        labelText: 'Désignation',
                                        isDense: true,
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Retirer cet article',
                                    onPressed: () => _removeItem(index),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppColors.rouge,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (item.hasDimensions) ...[
                                    _numberField('Longueur', item.length),
                                    const SizedBox(width: 8),
                                    _numberField('Largeur', item.width),
                                  ] else
                                    _numberField('Quantité', item.quantity),
                                  const SizedBox(width: 8),
                                  _numberField('Prix unitaire', item.unitPrice),
                                  const SizedBox(width: 8),
                                  _numberField('Remise', item.discount),
                                  const SizedBox(width: 8),
                                  _numberField('TVA %', item.taxRate),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _items.isEmpty
              ? null
              : () => Navigator.pop(context, _payload()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _EditableSaleLine {
  _EditableSaleLine({
    required this.productId,
    required String designation,
    required this.unit,
    required String quantity,
    required String? length,
    required String? width,
    required String unitPrice,
    required String taxRate,
    required String discount,
  }) : designation = TextEditingController(text: designation),
       quantity = TextEditingController(text: quantity),
       length = TextEditingController(text: length ?? ''),
       width = TextEditingController(text: width ?? ''),
       unitPrice = TextEditingController(text: unitPrice),
       taxRate = TextEditingController(text: taxRate),
       discount = TextEditingController(text: discount);

  final int? productId;
  final String unit;
  final TextEditingController designation;
  final TextEditingController quantity;
  final TextEditingController length;
  final TextEditingController width;
  final TextEditingController unitPrice;
  final TextEditingController taxRate;
  final TextEditingController discount;

  bool get hasDimensions => length.text.isNotEmpty && width.text.isNotEmpty;

  factory _EditableSaleLine.fromJson(Map<String, dynamic> item) {
    return _EditableSaleLine(
      productId: int.tryParse(item['product_id']?.toString() ?? ''),
      designation: item['designation']?.toString() ?? '',
      unit: item['unit']?.toString() ?? 'unité',
      quantity: item['quantity']?.toString() ?? '1',
      length: item['length']?.toString(),
      width: item['width']?.toString(),
      unitPrice: item['unit_price']?.toString() ?? '0',
      taxRate: item['tax_rate']?.toString() ?? '0',
      discount: item['discount_amount']?.toString() ?? '0',
    );
  }

  factory _EditableSaleLine.empty() => _EditableSaleLine(
    productId: null,
    designation: '',
    unit: 'unité',
    quantity: '1',
    length: null,
    width: null,
    unitPrice: '0',
    taxRate: '0',
    discount: '0',
  );

  double? _numberOrNull(TextEditingController controller) {
    final value = controller.text.trim().replaceAll(',', '.');
    return value.isEmpty ? null : double.tryParse(value);
  }

  Map<String, dynamic> toJson() => {
    if (productId != null) 'product_id': productId,
    'designation': designation.text.trim(),
    'unit': unit,
    'quantity': _numberOrNull(quantity) ?? 0,
    'length': _numberOrNull(length),
    'width': _numberOrNull(width),
    'unit_price': _numberOrNull(unitPrice) ?? 0,
    'tax_rate': _numberOrNull(taxRate) ?? 0,
    'discount_amount': _numberOrNull(discount) ?? 0,
  };

  void dispose() {
    designation.dispose();
    quantity.dispose();
    length.dispose();
    width.dispose();
    unitPrice.dispose();
    taxRate.dispose();
    discount.dispose();
  }
}

class _CashierPaymentOption {
  final String key;
  final String label;
  final String buttonLabel;
  final IconData icon;

  const _CashierPaymentOption({
    required this.key,
    required this.label,
    required this.buttonLabel,
    required this.icon,
  });
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/logo.png',
      width: 174,
      height: 52,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Icon(
        LucideIcons.printer,
        color: Theme.of(context).colorScheme.primary,
        size: 28,
      ),
    );
  }
}

class _WorkspaceMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _WorkspaceMenuItem({
    required this.icon,
    required this.label,
    this.color = AppColors.texte,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = color == AppColors.texte
        ? theme.colorScheme.onSurface
        : color;
    return Container(
      width: double.infinity,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          Icon(
            icon,
            size: 17,
            color: color == AppColors.texte ? theme.colorScheme.primary : color,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UserChip extends StatelessWidget {
  final String name;
  final String role;

  const _UserChip({required this.name, required this.role});

  @override
  Widget build(BuildContext context) {
    final initials = name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: AppColors.bleu2,
          child: Text(
            initials.isEmpty ? 'U' : initials,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 9),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              role,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  final bool primary;
  final bool enabled;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _SessionCard({
    this.primary = false,
    this.enabled = true,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Container(
        height: 150,
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: enabled
              ? Theme.of(context).colorScheme.surface
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          border: Border(
            top: primary
                ? const BorderSide(color: AppColors.orange, width: 4)
                : BorderSide.none,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: color, size: 30),
            Text(
              title,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(color: color, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      color: color,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ToolbarGroup extends StatelessWidget {
  final List<String> items;
  final bool showDivider;
  final Map<String, VoidCallback?> actions;

  const _ToolbarGroup({
    required this.items,
    this.showDivider = true,
    this.actions = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.only(right: 10),
      decoration: showDivider
          ? const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.bord)),
            )
          : null,
      child: Row(
        children: items.map((label) {
          final action = actions[label];
          final colorScheme = Theme.of(context).colorScheme;
          return TextButton.icon(
            onPressed: action,
            icon: Icon(_toolbarIcon(label), size: 14),
            label: Text(label, style: const TextStyle(fontSize: 11)),
            style: TextButton.styleFrom(
              foregroundColor: action == null
                  ? colorScheme.onSurfaceVariant.withValues(alpha: 0.55)
                  : colorScheme.onSurface,
              disabledForegroundColor: colorScheme.onSurfaceVariant.withValues(
                alpha: 0.55,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 34),
              shape: const RoundedRectangleBorder(),
            ),
          );
        }).toList(),
      ),
    );
  }

  IconData _toolbarIcon(String label) {
    switch (label) {
      case 'Copier':
        return LucideIcons.copy;
      case 'Coller':
        return LucideIcons.clipboardPaste;
      case 'Sauvegarder':
        return LucideIcons.save;
      case 'Exporter':
        return LucideIcons.upload;
      case 'Importer':
        return LucideIcons.download;
      case 'Imprimer':
        return LucideIcons.printer;
      case 'Aperçu':
        return LucideIcons.eye;
      case 'Annuler':
        return LucideIcons.undo;
      default:
        return LucideIcons.redo;
    }
  }
}

class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _Shortcut({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.06),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.72 : 0.28),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 17),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;

  const _Metric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;

  const _TotalRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: emphasized
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: emphasized ? 15 : 12,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w400,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: emphasized ? 21 : 12,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = danger ? AppColors.rouge : theme.colorScheme.primary;
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          backgroundColor: danger
              ? theme.brightness == Brightness.dark
                    ? const Color(0xFF4A1F24)
                    : const Color(0xFFFEE2E2)
              : theme.colorScheme.surfaceContainerHighest,
          side: BorderSide.none,
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        child: FittedBox(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  final String label;
  final String value;

  const _Detail({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDonutPainter extends CustomPainter {
  final List<Map<String, dynamic>> statuses;

  _StatusDonutPainter(this.statuses);

  @override
  void paint(Canvas canvas, Size size) {
    final total = statuses.fold<double>(
      0,
      (sum, item) => sum + (double.tryParse('${item['count']}') ?? 0),
    );
    if (total == 0) return;
    final rect = Offset.zero & size;
    var startAngle = -math.pi / 2;
    final colors = [
      AppColors.bleu2,
      AppColors.orange,
      AppColors.vert,
      AppColors.gris,
    ];
    for (var index = 0; index < statuses.length; index++) {
      final count = double.tryParse('${statuses[index]['count']}') ?? 0;
      final sweep = math.pi * 2 * count / total;
      final paint = Paint()
        ..color = colors[index % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22;
      canvas.drawArc(rect.deflate(14), startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _StatusDonutPainter oldDelegate) =>
      oldDelegate.statuses != statuses;
}

class _DashboardPanelArtworkPainter extends CustomPainter {
  const _DashboardPanelArtworkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.dashboardPanelArtwork
      ..strokeWidth = 1;
    for (var index = 1; index <= 3; index++) {
      final y = size.height * index / 4;
      canvas.drawLine(
        Offset.zero.translate(0, y),
        Offset(size.width, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashboardPanelArtworkPainter oldDelegate) =>
      false;
}
