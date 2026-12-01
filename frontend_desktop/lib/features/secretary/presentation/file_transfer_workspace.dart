import 'dart:async';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/local_file_transfer_service.dart';

class FileTransferWorkspace extends StatefulWidget {
  const FileTransferWorkspace({super.key, this.initialOrderId});

  final int? initialOrderId;

  @override
  State<FileTransferWorkspace> createState() => _FileTransferWorkspaceState();
}

class _FileTransferWorkspaceState extends State<FileTransferWorkspace> {
  final _api = ApiClient();
  final _searchController = TextEditingController();
  final _pairingCodeController = TextEditingController();
  final _supportController = TextEditingController();
  final _service = LocalFileTransferService.instance;
  final _dateFormat = DateFormat('dd/MM/yyyy');

  List<Map<String, dynamic>> _orders = [];
  List<TransferPeer> _pairedPeers = [];
  Map<String, dynamic>? _selectedOrder;
  Map<String, dynamic>? _orderDetails;
  int _page = 1;
  int _lastPage = 1;
  String? _selectedDevice;
  int _selectedItemIndex = 0;
  bool _loadingOrders = true;
  bool _loadingDetails = false;
  bool _addingFiles = false;
  bool _pairing = false;
  String? _error;
  Timer? _searchTimer;

  TransferPeer? get _selectedPeer {
    final id = _selectedDevice;
    if (id == null) return null;
    for (final peer in _pairedPeers) {
      if (peer.deviceId == id) return peer;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _service.initialize();
      _pairedPeers = await _service.pairedPeers();
      if (_pairedPeers.isNotEmpty) {
        _selectedDevice = _pairedPeers.first.deviceId;
      }
      await _loadOrders();
      try {
        await _service.discoverReceivers();
      } catch (error) {
        if (mounted) setState(() => _error = error.toString());
      }
      final initialId = widget.initialOrderId;
      if (initialId != null) {
        final matching = _orders.where(
          (order) => int.tryParse(order['id']?.toString() ?? '') == initialId,
        );
        if (matching.isNotEmpty) {
          await _selectOrder(matching.first);
        } else {
          await _loadOrderById(initialId);
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _loadOrders({int page = 1}) async {
    setState(() {
      _loadingOrders = true;
      _error = null;
      _page = page;
    });
    try {
      final uri = Uri.parse(ApiEndpoints.secretaryOrders).replace(
        queryParameters: {
          'per_page': '20',
          'page': '$page',
          if (_searchController.text.trim().isNotEmpty)
            'search': _searchController.text.trim(),
        },
      );
      final response = await _api.get(uri.toString());
      final pagination = _asMap(response['orders']);
      final orders = ApiClient.extractList(
        response,
        'orders',
      ).whereType<Map>().map(Map<String, dynamic>.from).toList();
      if (!mounted) return;
      setState(() {
        _orders = orders
            .where(
              (order) =>
                  order['status'] != 'draft' && order['status'] != 'cancelled',
            )
            .toList();
        _lastPage =
            int.tryParse(pagination?['last_page']?.toString() ?? '') ?? page;
        _loadingOrders = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger les commandes : $error';
        _loadingOrders = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _searchTimer?.cancel();
    _searchTimer = Timer(
      const Duration(milliseconds: 350),
      () => _loadOrders(),
    );
  }

  Future<void> _selectOrder(Map<String, dynamic> order) async {
    final id = int.tryParse(order['id']?.toString() ?? '');
    if (id == null) {
      setState(() => _error = 'Cette commande ne possède pas d’identifiant.');
      return;
    }
    setState(() {
      _selectedOrder = order;
      _orderDetails = null;
      _selectedItemIndex = 0;
      _loadingDetails = true;
      _error = null;
    });
    try {
      final response = await _api.get(ApiEndpoints.secretaryOrder(id));
      final details = _asMap(response['order']);
      if (details == null) {
        throw StateError('Les détails de cette commande sont absents.');
      }
      if (!mounted) return;
      setState(() {
        _orderDetails = details;
        _loadingDetails = false;
        _supportController.text = _supportForItem(
          _asMaps(details['items']).firstOrNull ?? const {},
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger la commande : $error';
        _loadingDetails = false;
      });
    }
  }

  Future<void> _loadOrderById(int id) async {
    setState(() {
      _loadingDetails = true;
      _error = null;
    });
    try {
      final response = await _api.get(ApiEndpoints.secretaryOrder(id));
      final details = _asMap(response['order']);
      if (details == null) {
        throw StateError('Les détails de cette commande sont absents.');
      }
      if (!mounted) return;
      setState(() {
        _selectedOrder = details;
        _orderDetails = details;
        _loadingDetails = false;
        _supportController.text = _supportForItem(
          _asMaps(details['items']).firstOrNull ?? const {},
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Impossible de charger la commande : $error';
        _loadingDetails = false;
      });
    }
  }

  Future<void> _openPairing() async {
    if (!mounted) return;
    final result = await showDialog<TransferPeer>(
      context: context,
      builder: (context) => _DiscoveredReceiversDialog(
        service: _service,
        pairedIds: _pairedPeers.map((peer) => peer.deviceId).toSet(),
        onPair: (peer) =>
            _pairedPeers.any((saved) => saved.deviceId == peer.deviceId)
            ? Future.value(peer)
            : _pairReceiver(peer),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _pairedPeers = [
          ..._pairedPeers.where((peer) => peer.deviceId != result.deviceId),
          result,
        ];
        _selectedDevice = result.deviceId;
      });
    }
  }

  Future<TransferPeer?> _pairReceiver(TransferPeer peer) async {
    _pairingCodeController.clear();
    return showDialog<TransferPeer>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Appairer ${peer.name}'),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Saisissez le code affiché dans Paramètres > Fichiers sur le poste de réception.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pairingCodeController,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Code sécurisé',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: _pairing ? null : () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: _pairing
                  ? null
                  : () async {
                      setDialogState(() => _pairing = true);
                      try {
                        await _service.pairReceiver(
                          peer,
                          _pairingCodeController.text,
                        );
                        if (!mounted) return;
                        await _reloadPairedPeers();
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, peer);
                        }
                      } catch (error) {
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                              content: Text('Appairage refusé : $error'),
                            ),
                          );
                        }
                      } finally {
                        if (dialogContext.mounted) {
                          setDialogState(() => _pairing = false);
                        }
                      }
                    },
              icon: _pairing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: const Text('Vérifier et appairer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reloadPairedPeers() async {
    final peers = await _service.pairedPeers();
    if (mounted) setState(() => _pairedPeers = peers);
  }

  Future<void> _addFiles() async {
    final order = _orderDetails;
    final peer = _selectedPeer;
    if (order == null || peer == null) {
      _showMessage(
        order == null
            ? 'Sélectionnez une commande avant d’ajouter des fichiers.'
            : 'Sélectionnez ou appairez un poste de réception.',
        isError: true,
      );
      return;
    }
    final items = _asMaps(order['items']);
    if (items.isEmpty) {
      _showMessage(
        'Cette commande ne contient aucune ligne de produit.',
        isError: true,
      );
      return;
    }
    if (_selectedItemIndex >= items.length) {
      _showMessage('Sélectionnez une ligne de produit.', isError: true);
      return;
    }
    setState(() => _addingFiles = true);
    try {
      const group = XTypeGroup(
        label: 'Fichiers de production',
        extensions: [
          'pdf',
          'png',
          'jpg',
          'jpeg',
          'webp',
          'bmp',
          'tif',
          'tiff',
          'svg',
          'ai',
          'eps',
          'psd',
          'cdr',
          'indd',
        ],
      );
      final files = await openFiles(acceptedTypeGroups: const [group]);
      if (files.isEmpty || !mounted) return;
      final item = items[_selectedItemIndex];
      final product = _asMap(item['product']) ?? {};
      final categoryMap = _asMap(product['category']) ?? {};
      final customer = _asMap(order['customer']) ?? {};
      final dimensions = _dimensions(item);
      final metadata = <String, dynamic>{
        'order_id': order['id']?.toString() ?? '',
        'order_number': order['order_number']?.toString() ?? 'Commande',
        'order_date': order['order_date']?.toString() ?? '',
        'customer': customer['name']?.toString() ?? 'Client Comptoir',
        'category':
            categoryMap['name']?.toString() ??
            product['category_name']?.toString() ??
            'Fichiers',
        'product':
            product['name']?.toString() ??
            item['designation']?.toString() ??
            'Produit',
        'dimensions': dimensions,
        'support': _supportController.text.trim().isNotEmpty
            ? _supportController.text.trim()
            : _supportForItem(item),
        'quantity': item['quantity']?.toString() ?? '',
      };
      for (final selectedFile in files) {
        if (selectedFile.path.isEmpty) {
          throw StateError('Le sélecteur n’a pas fourni le chemin du fichier.');
        }
        await _service.enqueueFile(
          path: selectedFile.path,
          peer: peer,
          metadata: metadata,
        );
      }
      if (mounted) {
        _showMessage(
          '${files.length} fichier(s) ajouté(s) à la file de transfert.',
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Ajout des fichiers impossible : $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _addingFiles = false);
    }
  }

  String _dimensions(Map<String, dynamic> item) {
    final direct = item['dimensions']?.toString();
    if (direct != null && direct.trim().isNotEmpty) return direct;
    final length = item['length'] ?? item['length_value'] ?? item['longueur'];
    final width = item['width'] ?? item['width_value'] ?? item['largeur'];
    if (length == null && width == null) return '';
    return [
      if (length != null) '$length m',
      if (width != null) '$width m',
    ].join(' × ');
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    _pairingCodeController.dispose();
    _supportController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(1240.0, size.width - 40);
    final height = math.min(820.0, size.height - 40);
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            _header(context),
            if (_error != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(
              child: Row(
                children: [
                  SizedBox(width: 310, child: _ordersPane()),
                  VerticalDivider(
                    width: 1,
                    color: Theme.of(context).dividerColor,
                  ),
                  Expanded(flex: 3, child: _orderPane()),
                  VerticalDivider(
                    width: 1,
                    color: Theme.of(context).dividerColor,
                  ),
                  SizedBox(width: 330, child: _transferPane()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Icon(Icons.folder_copy_outlined, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Text(
            'Espace fichiers',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Rechercher des postes de réception',
            onPressed: () async {
              try {
                await _service.discoverReceivers();
              } catch (error) {
                if (mounted) _showMessage(error.toString(), isError: true);
              }
            },
            icon: const Icon(Icons.wifi_find),
          ),
          IconButton(
            tooltip: 'Fermer',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _ordersPane() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Rechercher une commande ou un client',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: IconButton(
                tooltip: 'Actualiser',
                onPressed: () => _loadOrders(),
                icon: const Icon(Icons.refresh, size: 18),
              ),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Text(
            'COMMANDES',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Expanded(
          child: _loadingOrders
              ? const Center(child: CircularProgressIndicator())
              : _orders.isEmpty
              ? Center(
                  child: Text(
                    'Aucune commande trouvée.',
                    style: theme.textTheme.bodySmall,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  itemCount: _orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final order = _orders[index];
                    final selected =
                        _selectedOrder?['id']?.toString() ==
                        order['id']?.toString();
                    final customer = _asMap(order['customer']) ?? {};
                    return Material(
                      color: selected
                          ? theme.colorScheme.primary.withValues(alpha: 0.09)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () => _selectOrder(order),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order['order_number']?.toString() ?? 'Commande',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                customer['name']?.toString() ??
                                    'Client Comptoir',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _date(order['order_date']),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Page précédente',
                onPressed: _page > 1
                    ? () => _loadOrders(page: _page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  'Page $_page / $_lastPage',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall,
                ),
              ),
              IconButton(
                tooltip: 'Page suivante',
                onPressed: _page < _lastPage
                    ? () => _loadOrders(page: _page + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _orderPane() {
    final theme = Theme.of(context);
    final order = _orderDetails;
    final items = _asMaps(order?['items']);
    if (_loadingDetails) {
      return const Center(child: CircularProgressIndicator());
    }
    if (order == null) {
      return Center(
        child: Text(
          'Sélectionnez une commande pour joindre les fichiers de production.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final customer = _asMap(order['customer']) ?? {};
    final selectedIndex = items.isEmpty
        ? 0
        : _selectedItemIndex.clamp(0, items.length - 1).toInt();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            order['order_number']?.toString() ?? 'Commande',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${customer['name']?.toString() ?? 'Client Comptoir'} • ${_date(order['order_date'])}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'LIGNE DE PRODUCTION',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Text('Aucun produit associé à cette commande.')
          else
            DropdownButtonFormField<int>(
              initialValue: selectedIndex,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Produit / catégorie',
              ),
              items: [
                for (var index = 0; index < items.length; index++)
                  DropdownMenuItem(
                    value: index,
                    child: Text(
                      _itemLabel(items[index]),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _selectedItemIndex = value;
                    _supportController.text = _supportForItem(items[value]);
                  });
                }
              },
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _supportController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Support / matière',
              hintText: 'Ex. : bâche PVC, papier couché…',
              isDense: true,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                border: Border.all(color: theme.dividerColor),
              ),
              child: items.isEmpty
                  ? const SizedBox.shrink()
                  : _buildProductDetails(items[selectedIndex]),
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _addingFiles || items.isEmpty ? null : _addFiles,
              icon: _addingFiles
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.attach_file),
              label: Text(
                _addingFiles ? 'Ajout en cours…' : 'Joindre des fichiers',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductDetails(Map<String, dynamic> item) {
    final product = _asMap(item['product']) ?? {};
    final category = _asMap(product['category']) ?? {};
    final entries = <MapEntry<String, String>>[
      MapEntry(
        'Produit',
        product['name']?.toString() ?? item['designation']?.toString() ?? '—',
      ),
      MapEntry(
        'Catégorie',
        category['name']?.toString() ??
            product['category_name']?.toString() ??
            '—',
      ),
      MapEntry(
        'Dimensions',
        _dimensions(item).isEmpty ? '—' : _dimensions(item),
      ),
      MapEntry(
        'Support',
        _supportForItem(item).isEmpty ? 'À préciser' : _supportForItem(item),
      ),
      MapEntry('Quantité', item['quantity']?.toString() ?? '—'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final entry in entries) ...[
          Text(
            entry.key.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(entry.value),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _transferPane() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'POSTE DE RÉCEPTION',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Appairer un poste',
                onPressed: _openPairing,
                icon: const Icon(Icons.add_link, size: 19),
              ),
            ],
          ),
        ),
        if (_pairedPeers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: OutlinedButton.icon(
              onPressed: _openPairing,
              icon: const Icon(Icons.link),
              label: const Text('Appairer un poste'),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _selectedPeer?.deviceId,
              decoration: const InputDecoration(
                labelText: 'Destination',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final peer in _pairedPeers)
                  DropdownMenuItem(
                    value: peer.deviceId,
                    child: Text(peer.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() {
                _selectedDevice = value;
              }),
            ),
          ),
        const SizedBox(height: 14),
        ValueListenableBuilder<String?>(
          valueListenable: _service.status,
          builder: (context, status, _) => status == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    status,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: theme.dividerColor),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 5),
          child: Text(
            'TRANSFERTS',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
        Expanded(
          child: ValueListenableBuilder<List<TransferJob>>(
            valueListenable: _service.jobs,
            builder: (context, jobs, _) {
              final selectedOrderNumber = _orderDetails?['order_number']
                  ?.toString();
              final visible = jobs
                  .where(
                    (job) =>
                        selectedOrderNumber == null ||
                        job.metadata['order_number']?.toString() ==
                            selectedOrderNumber,
                  )
                  .toList()
                  .reversed
                  .toList();
              if (visible.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'Les fichiers ajoutés apparaîtront ici avec leur progression.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: visible.length,
                itemBuilder: (context, index) {
                  final job = visible[index];
                  return _jobTile(job);
                },
              );
            },
          ),
        ),
        Divider(height: 1, color: theme.dividerColor),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Text(
            'FICHIERS REÇUS SUR CE POSTE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
        SizedBox(
          height: 135,
          child: ValueListenableBuilder<List<ReceivedTransfer>>(
            valueListenable: _service.received,
            builder: (context, files, _) => files.isEmpty
                ? Center(
                    child: Text(
                      'Aucun fichier reçu.',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                : ListView.builder(
                    itemCount: math.min(files.length, 5),
                    itemBuilder: (context, index) {
                      final file = files[index];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.task_alt, size: 18),
                        title: Text(
                          file.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${file.orderNumber} • ${file.category}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _jobTile(TransferJob job) {
    final theme = Theme.of(context);
    final sent = job.status == TransferJobStatus.sent;
    final failed = job.status == TransferJobStatus.failed;
    final sending = job.status == TransferJobStatus.sending;
    final statusLabel = switch (job.status) {
      TransferJobStatus.queued => 'En attente',
      TransferJobStatus.sending => 'Envoi en cours',
      TransferJobStatus.sent => 'Transféré',
      TransferJobStatus.failed => 'Échec',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                sent
                    ? Icons.check_circle_outline
                    : failed
                    ? Icons.error_outline
                    : Icons.insert_drive_file_outlined,
                size: 18,
                color: failed
                    ? theme.colorScheme.error
                    : sent
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  job.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (failed)
                IconButton(
                  tooltip: 'Réessayer',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    try {
                      await _service.retryJob(job.id);
                    } catch (error) {
                      if (mounted) {
                        _showMessage(
                          'Nouvel essai impossible : $error',
                          isError: true,
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.refresh, size: 17),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 26),
            child: Text(
              job.error ?? statusLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: failed
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (sending) ...[
            const SizedBox(height: 5),
            LinearProgressIndicator(value: job.progress),
          ],
          const Divider(height: 14),
        ],
      ),
    );
  }

  String _supportForItem(Map<String, dynamic> item) {
    final product = _asMap(item['product']) ?? {};
    return item['support']?.toString() ??
        item['material']?.toString() ??
        product['support']?.toString() ??
        '';
  }

  String _itemLabel(Map<String, dynamic> item) {
    final product = _asMap(item['product']) ?? {};
    final category = _asMap(product['category']) ?? {};
    return [
      product['name']?.toString() ??
          item['designation']?.toString() ??
          'Produit',
      category['name']?.toString(),
    ].whereType<String>().where((text) => text.isNotEmpty).join(' • ');
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? 'Date inconnue' : _dateFormat.format(date.toLocal());
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<Map<String, dynamic>> _asMaps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }
}

class _DiscoveredReceiversDialog extends StatefulWidget {
  const _DiscoveredReceiversDialog({
    required this.service,
    required this.pairedIds,
    required this.onPair,
  });

  final LocalFileTransferService service;
  final Set<String> pairedIds;
  final Future<TransferPeer?> Function(TransferPeer) onPair;

  @override
  State<_DiscoveredReceiversDialog> createState() =>
      _DiscoveredReceiversDialogState();
}

class _DiscoveredReceiversDialogState
    extends State<_DiscoveredReceiversDialog> {
  bool _searching = false;

  Future<void> _searchByAddress() async {
    final controller = TextEditingController();
    final address = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rechercher par adresse IP'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Adresse IPv4 du poste atelier',
              hintText: '192.168.1.25',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Rechercher'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || address == null || address.trim().isEmpty) return;

    setState(() => _searching = true);
    try {
      await widget.service.discoverReceiverAt(address);
      await Future<void>.delayed(const Duration(seconds: 2));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Recherche impossible : $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _refresh() async {
    setState(() => _searching = true);
    try {
      await widget.service.discoverReceivers();
      await Future<void>.delayed(const Duration(seconds: 2));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Recherche impossible : $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Postes détectés sur le Wi-Fi'),
      content: SizedBox(
        width: 500,
        child: ValueListenableBuilder<List<TransferPeer>>(
          valueListenable: widget.service.peers,
          builder: (context, peers, _) {
            if (peers.isEmpty && _searching) {
              return const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (peers.isEmpty) {
              return const Text(
                'Aucun poste de réception détecté. Vérifiez que son application est ouverte, que la réception est activée et que les deux postes sont sur le même Wi-Fi.',
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final peer in peers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.desktop_windows_outlined),
                    title: Text(peer.name),
                    subtitle: Text(
                      widget.pairedIds.contains(peer.deviceId)
                          ? 'Déjà appairé • ${peer.address}'
                          : 'Nouveau poste • ${peer.address}',
                    ),
                    trailing: FilledButton(
                      onPressed: () async {
                        final result = await widget.onPair(peer);
                        if (result != null && context.mounted) {
                          Navigator.pop(context, result);
                        }
                      },
                      child: Text(
                        widget.pairedIds.contains(peer.deviceId)
                            ? 'Sélectionner'
                            : 'Appairer',
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _searching ? null : _refresh,
          icon: const Icon(Icons.refresh),
          label: Text(_searching ? 'Recherche…' : 'Rechercher'),
        ),
        TextButton.icon(
          onPressed: _searching ? null : _searchByAddress,
          icon: const Icon(Icons.lan_outlined),
          label: const Text('Par adresse IP'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
