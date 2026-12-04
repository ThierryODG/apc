import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/local_file_transfer_service.dart';
import '../../../core/state/auth_state.dart';
import '../../shared/pagination_controls.dart';

class ProductionWorkspaceScreen extends StatefulWidget {
  const ProductionWorkspaceScreen({super.key});

  @override
  State<ProductionWorkspaceScreen> createState() =>
      _ProductionWorkspaceScreenState();
}

class _ProductionWorkspaceScreenState extends State<ProductionWorkspaceScreen> {
  static const _refreshInterval = Duration(seconds: 10);
  static const _pageSize = 6;
  static const _queues = <(String, String)>[
    ('available', 'File d’attente'),
    ('mine', 'Mes travaux'),
    ('completed', 'Terminées'),
  ];

  final _searchController = TextEditingController();
  final _commentController = TextEditingController();
  Timer? _refreshTimer;
  Timer? _searchDebounce;
  Map<String, int> _summary = const {};
  List<Map<String, dynamic>> _orders = const [];
  Map<String, dynamic>? _selectedOrder;
  String _queueFilter = 'available';
  int _page = 1;
  int _lastPage = 1;
  int _totalOrders = 0;
  bool _loading = true;
  bool _listLoading = false;
  bool _detailLoading = false;
  bool _saving = false;
  int? _archivingOrderId;
  bool _refreshInFlight = false;
  bool _reloadRequested = false;
  bool _queuedListLoading = false;
  int? _queuedPage;
  String? _error;
  String? _refreshError;

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(_refreshInterval, (_) {
      if (!_refreshInFlight) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _load({
    bool silent = false,
    bool showListLoading = false,
    int? page,
  }) async {
    if (_refreshInFlight) {
      _reloadRequested = true;
      if (page != null) _queuedPage = page;
      if (showListLoading) {
        _queuedListLoading = true;
        if (mounted) setState(() => _listLoading = true);
      }
      return;
    }
    _refreshInFlight = true;
    final requestedPage = page ?? _queuedPage ?? _page;
    _queuedPage = null;
    final selectedId = _selectedOrder?['id'];
    if (showListLoading && mounted) {
      setState(() => _listLoading = true);
    } else if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final query = <String, String>{
        'per_page': '$_pageSize',
        'page': '$requestedPage',
        'queue': _queueFilter,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      };
      final response = await ApiClient().get(
        '${ApiEndpoints.productionOrders}?${Uri(queryParameters: query).query}',
      );
      final rawOrders = ApiClient.extractList(response, 'orders');
      final orders = rawOrders.cast<Map<String, dynamic>>();
      final pageData = response['orders'];
      final rawSummary = response['summary'];
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? requestedPage
            : requestedPage;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _totalOrders = pageData is Map
            ? int.tryParse('${pageData['total']}') ?? orders.length
            : orders.length;
        _summary = rawSummary is Map
            ? rawSummary.map(
                (key, value) => MapEntry('$key', int.tryParse('$value') ?? 0),
              )
            : const {};
        _error = null;
        _refreshError = null;
        _loading = false;
        _listLoading = _queuedListLoading;
      });

      if (selectedId != null &&
          orders.any((order) => order['id'] == selectedId)) {
        await _loadOrderDetails(selectedId as int, silent: true);
      } else if (selectedId != null) {
        setState(() => _selectedOrder = null);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _listLoading = _queuedListLoading;
        if (silent) {
          _refreshError = error.toString();
        } else {
          _error = error.toString();
        }
      });
    } finally {
      _refreshInFlight = false;
      if (_reloadRequested && mounted) {
        _reloadRequested = false;
        final nextPage = _queuedPage;
        final showListLoading = _queuedListLoading;
        _queuedPage = null;
        _queuedListLoading = false;
        unawaited(
          _load(silent: true, showListLoading: showListLoading, page: nextPage),
        );
      }
    }
  }

  Future<void> _loadOrderDetails(int orderId, {bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _detailLoading = true;
        _selectedOrder = _orders.firstWhere(
          (order) => order['id'] == orderId,
          orElse: () => {'id': orderId},
        );
      });
    }
    try {
      final response = await ApiClient().get(
        ApiEndpoints.productionOrder(orderId),
      );
      if (!mounted || _selectedOrder?['id'] != orderId) return;
      setState(() {
        _selectedOrder = Map<String, dynamic>.from(response['order'] as Map);
        _detailLoading = false;
      });
    } catch (error) {
      if (!mounted || _selectedOrder?['id'] != orderId) return;
      setState(() => _detailLoading = false);
      _showMessage('Impossible de charger la commande : $error');
    }
  }

  Future<void> _updateWorkflow({String? status}) async {
    final order = _selectedOrder;
    if (order == null || _saving) return;
    final comment = _commentController.text.trim();
    if (status == null && comment.isEmpty) {
      _showMessage('Ajoutez un commentaire avant de l’enregistrer.');
      return;
    }

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{};
      if (status != null) payload['status'] = status;
      if (comment.isNotEmpty) payload['comment'] = comment;
      final response = await ApiClient().patch(
        ApiEndpoints.productionOrderWorkflow(order['id'] as int),
        payload,
      );
      if (!mounted) return;
      final updatedOrder = Map<String, dynamic>.from(response['order'] as Map);
      final assignee = updatedOrder['production_assignee'];
      final isAssignedToCurrentUser =
          assignee is Map && assignee['id'] == AuthState().currentUser?.id;
      final targetQueue = status == 'completed' && isAssignedToCurrentUser
          ? 'completed'
          : status == 'in_progress' && _queueFilter == 'completed'
          ? 'mine'
          : _queueFilter == 'available' && isAssignedToCurrentUser
          ? 'mine'
          : _queueFilter;
      final queueChanged = targetQueue != _queueFilter;
      setState(() {
        _selectedOrder = updatedOrder;
        _commentController.clear();
        _saving = false;
        if (queueChanged) {
          _queueFilter = targetQueue;
          _page = 1;
        }
      });
      await _load(
        silent: true,
        showListLoading: true,
        page: queueChanged ? 1 : null,
      );
      _showMessage('${response['message'] ?? 'Suivi mis à jour.'}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('Impossible de mettre à jour le suivi : $error');
    }
  }

  Future<void> _archiveOrder(int orderId) async {
    if (_archivingOrderId != null) return;
    setState(() => _archivingOrderId = orderId);
    try {
      final response = await ApiClient().patch(
        ApiEndpoints.productionOrderArchive(orderId),
      );
      if (!mounted) return;
      setState(() => _archivingOrderId = null);
      final nextPage = _orders.length == 1 && _page > 1 ? _page - 1 : _page;
      await _load(silent: true, showListLoading: true, page: nextPage);
      _showMessage('${response['message'] ?? 'Travail archivé.'}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _archivingOrderId = null);
      _showMessage('Impossible d’archiver le travail : $error');
    }
  }

  Future<void> _revealFile(ReceivedTransfer transfer) async {
    try {
      final file = File(transfer.path);
      if (!await file.exists()) {
        throw FileSystemException(
          'Le fichier reçu est introuvable.',
          file.path,
        );
      }
      if (Platform.isWindows) {
        await Process.start('explorer.exe', ['/select,${file.absolute.path}']);
      } else if (Platform.isMacOS) {
        await Process.start('open', ['-R', file.path]);
      } else {
        await Process.start('xdg-open', [file.parent.path]);
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('Impossible d’ouvrir l’emplacement du fichier : $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(String? status) => switch (status) {
    'new' => 'Nouvelle',
    'in_progress' => 'En cours',
    'waiting' => 'En attente',
    'completed' => 'Terminée',
    _ => status ?? '—',
  };

  Color _statusColor(String? status, ColorScheme colors) => switch (status) {
    'new' => colors.primary,
    'in_progress' => const Color(0xFF167D6A),
    'waiting' => const Color(0xFFB36B00),
    'completed' => const Color(0xFF4F6475),
    _ => colors.onSurfaceVariant,
  };

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse('$value')?.toLocal();
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  String _formatSize(int size) {
    if (size < 1024) return '$size o';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} Ko';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        if (_refreshError != null)
          MaterialBanner(
            content: Text('Actualisation impossible : $_refreshError'),
            actions: [
              TextButton(
                onPressed: () => _load(silent: true, showListLoading: true),
                child: const Text('Réessayer'),
              ),
            ],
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
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _load(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer'),
                      ),
                    ],
                  ),
                )
              : _buildWorkspace(theme),
        ),
      ],
    );
  }

  Widget _buildWorkspace(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.precision_manufacturing_outlined,
                color: theme.colorScheme.primary,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Exécution des commandes',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Organisez le travail et suivez chaque fabrication.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.sync,
                size: 17,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Actualisation automatique · 10 s',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Actualiser maintenant',
                onPressed: _loading
                    ? null
                    : () => _load(silent: true, showListLoading: true),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildSummary(theme),
          const SizedBox(height: 14),
          _buildQueueAndSearch(theme),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: _buildOrderList(theme)),
                const SizedBox(width: 14),
                Expanded(flex: 7, child: _buildOrderDetails(theme)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(ThemeData theme) {
    final entries = <(String, String, IconData, Color)>[
      ('new', 'À traiter', Icons.fiber_new_outlined, theme.colorScheme.primary),
      (
        'in_progress',
        'En fabrication',
        Icons.settings_outlined,
        const Color(0xFF167D6A),
      ),
      (
        'waiting',
        'En attente',
        Icons.pause_circle_outline,
        const Color(0xFFB36B00),
      ),
      (
        'completed',
        'Terminées',
        Icons.task_alt_outlined,
        const Color(0xFF4F6475),
      ),
    ];
    return SizedBox(
      height: 90,
      child: Row(
        children: [
          for (var index = 0; index < entries.length; index++) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(
              child: _SummaryCard(
                label: entries[index].$2,
                value: _summary[entries[index].$1] ?? 0,
                icon: entries[index].$3,
                color: entries[index].$4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQueueAndSearch(ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _queues.map((queue) {
                  final selected = _queueFilter == queue.$1;
                  return InkWell(
                    onTap: () => _selectQueue(queue.$1),
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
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
                        queue.$2,
                        style: TextStyle(
                          color: selected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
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
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 250,
          height: 38,
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            onSubmitted: (_) {
              _searchDebounce?.cancel();
              _load(silent: true, showListLoading: true, page: 1);
            },
            decoration: InputDecoration(
              hintText: 'Commande, client ou produit',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer la recherche',
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close, size: 18),
                    ),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _load(silent: true, showListLoading: true, page: 1),
    );
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  void _selectQueue(String queue) {
    if (_queueFilter == queue) return;
    setState(() {
      _queueFilter = queue;
      _page = 1;
      _selectedOrder = null;
    });
    _load(silent: true, showListLoading: true, page: 1);
  }

  Widget _buildOrderList(ThemeData theme) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _queues.firstWhere((queue) => queue.$1 == _queueFilter).$2,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '$_totalOrders',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_listLoading) const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(
            child: _orders.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inbox_outlined,
                          size: 38,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _queueFilter == 'available'
                              ? 'Aucune commande disponible.'
                              : 'Aucun travail ne vous est attribué.',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: _orders.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final order = _orders[index];
                      final selected = order['id'] == _selectedOrder?['id'];
                      final customer = order['customer'] as Map?;
                      final services = (order['services'] as List? ?? const [])
                          .map((service) => '$service'.trim())
                          .where((service) => service.isNotEmpty)
                          .toSet()
                          .join(' · ');
                      return Material(
                        color: selected
                            ? theme.colorScheme.primaryContainer.withValues(
                                alpha: 0.45,
                              )
                            : theme.colorScheme.surface,
                        child: InkWell(
                          onTap: () => _loadOrderDetails(order['id'] as int),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: _statusColor(
                                      order['production_status'] as String?,
                                      theme.colorScheme,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              services.isEmpty
                                                  ? 'Service non renseigné'
                                                  : services,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                            ),
                                          ),
                                          _StatusBadge(
                                            label: _statusLabel(
                                              order['production_status']
                                                  as String?,
                                            ),
                                            color: _statusColor(
                                              order['production_status']
                                                  as String?,
                                              theme.colorScheme,
                                            ),
                                          ),
                                          if (_queueFilter == 'completed' &&
                                              order['production_status'] ==
                                                  'completed')
                                            IconButton(
                                              tooltip:
                                                  'Archiver sans supprimer',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed:
                                                  _archivingOrderId ==
                                                      order['id']
                                                  ? null
                                                  : () => _archiveOrder(
                                                      order['id'] as int,
                                                    ),
                                              icon:
                                                  _archivingOrderId ==
                                                      order['id']
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                          ),
                                                    )
                                                  : const Icon(
                                                      Icons.close,
                                                      size: 18,
                                                    ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Réf. ${order['order_number'] ?? '—'}'
                                        ' · ${customer?['name'] ?? 'Client non renseigné'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.schedule_outlined,
                                            size: 13,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _formatDate(order['order_date']),
                                            style: TextStyle(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                          ),
                                          const Spacer(),
                                          Icon(
                                            Icons.inventory_2_outlined,
                                            size: 13,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${order['items_count'] ?? 0}',
                                            style: TextStyle(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (order['production_assignee'] is Map)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 5,
                                          ),
                                          child: Text(
                                            'Pris par ${order['production_assignee']['name']}',
                                            style: TextStyle(
                                              color: theme.colorScheme.primary,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.chevron_right,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          PaginationControls(
            page: _page,
            lastPage: _lastPage,
            totalItems: _totalOrders,
            pageSize: _pageSize,
            itemCount: _orders.length,
            onPageChanged: (page) =>
                _load(silent: true, showListLoading: true, page: page),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderDetails(ThemeData theme) {
    final order = _selectedOrder;
    if (order == null) {
      return Card(
        margin: EdgeInsets.zero,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.touch_app_outlined,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                'Sélectionnez une commande pour la traiter.',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }
    final customer = order['customer'] as Map?;
    final items = order['items'] as List? ?? const [];
    final updates = order['production_updates'] as List? ?? const [];
    final assignee = order['production_assignee'] as Map?;
    final currentUserId = AuthState().currentUser?.id;
    final assignedElsewhere =
        assignee != null && assignee['id'] != currentUserId;
    final delivered = order['status'] == 'delivered';
    final status = order['production_status'] as String? ?? 'new';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order['order_number'] ?? 'Commande'}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Reçue le ${_formatDate(order['order_date'])}',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(
                  label: _statusLabel(status),
                  color: _statusColor(status, theme.colorScheme),
                ),
                IconButton(
                  tooltip: 'Recharger les détails',
                  onPressed: _detailLoading
                      ? null
                      : () => _loadOrderDetails(order['id'] as int),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          if (_detailLoading) const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              children: [
                _sectionTitle(theme, 'Client et demande'),
                const SizedBox(height: 9),
                _infoRow(
                  theme,
                  Icons.person_outline,
                  '${customer?['name'] ?? 'Client non renseigné'}',
                ),
                if (customer?['phone'] case final phone?)
                  _infoRow(theme, Icons.phone_outlined, '$phone'),
                if (customer?['address'] case final address?)
                  _infoRow(theme, Icons.place_outlined, '$address'),
                if ((order['notes']?.toString() ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _NoteCard(
                      text: '${order['notes']}',
                      color: theme.colorScheme.secondaryContainer,
                    ),
                  ),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'Travaux demandés · ${items.length}'),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  const Text('Aucun détail de fabrication renseigné.')
                else
                  for (final rawItem in items)
                    _buildItem(
                      theme,
                      Map<String, dynamic>.from(rawItem as Map),
                    ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: _sectionTitle(theme, 'Fichiers reçus')),
                    Text(
                      '${_filesForOrder(order).length}',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildFiles(theme, order),
                const SizedBox(height: 18),
                _sectionTitle(theme, 'Journal de production'),
                const SizedBox(height: 8),
                if (updates.isEmpty)
                  Text(
                    'Aucune action enregistrée pour le moment.',
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  )
                else
                  for (final rawUpdate in updates)
                    _buildUpdate(
                      theme,
                      Map<String, dynamic>.from(rawUpdate as Map),
                    ),
                const SizedBox(height: 14),
                if (assignedElsewhere)
                  _NoteCard(
                    text:
                        'Cette commande est prise en charge par ${assignee['name']}.',
                    color: theme.colorScheme.errorContainer,
                  ),
                if (delivered)
                  _NoteCard(
                    text: 'Cette commande est livrée et consultable en lecture seule.',
                    color: theme.colorScheme.surfaceContainerHighest,
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: _commentController,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 5000,
                  enabled: !delivered && !assignedElsewhere,
                  decoration: const InputDecoration(
                    labelText: 'Commentaire (facultatif)',
                    hintText: 'Précision, blocage ou consigne de fabrication…',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (status != 'waiting' && status != 'completed')
                      OutlinedButton.icon(
                        onPressed: _saving || assignedElsewhere || delivered
                            ? null
                            : () => _updateWorkflow(status: 'waiting'),
                        icon: const Icon(Icons.pause_circle_outline),
                        label: const Text('Mettre en attente'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _saving || assignedElsewhere || delivered
                          ? null
                          : () => _updateWorkflow(),
                      icon: const Icon(Icons.mode_comment_outlined),
                      label: const Text('Ajouter un commentaire'),
                    ),
                    if (status == 'waiting')
                      OutlinedButton.icon(
                        onPressed: _saving || assignedElsewhere || delivered
                            ? null
                            : () => _updateWorkflow(status: 'in_progress'),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Reprendre le travail'),
                      ),
                    FilledButton.icon(
                      onPressed: _saving || assignedElsewhere || delivered
                          ? null
                          : () => _updateWorkflow(
                              status: status == 'completed'
                                  ? 'in_progress'
                                  : status == 'new'
                                  ? 'in_progress'
                                  : 'completed',
                            ),
                      icon: Icon(
                        status == 'completed'
                            ? Icons.restart_alt
                            : status == 'new'
                            ? Icons.play_arrow
                            : Icons.task_alt,
                      ),
                      label: Text(
                        status == 'completed'
                            ? 'Reprendre le travail'
                            : status == 'new'
                            ? 'Prendre en charge'
                            : 'Marquer terminée',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(ThemeData theme, Map<String, dynamic> item) {
    final product = item['product'] as Map?;
    final name = product?['name'] ?? item['designation'] ?? 'Article';
    final details = <String>[
      'Quantité : ${item['quantity'] ?? 1} ${item['unit'] ?? ''}'.trim(),
      if (item['length'] != null || item['width'] != null)
        'Dimensions : ${item['length'] ?? '—'} × ${item['width'] ?? '—'}',
      if (item['surface_area'] != null) 'Surface : ${item['surface_area']} m²',
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$name', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            details.join('  ·  '),
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          if ((item['notes']?.toString() ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('${item['notes']}', style: const TextStyle(fontSize: 12)),
          ],
        ],
      ),
    );
  }

  List<ReceivedTransfer> _filesForOrder(Map<String, dynamic> order) {
    final orderNumber = '${order['order_number'] ?? ''}'.trim().toLowerCase();
    if (orderNumber.isEmpty) return const [];
    return LocalFileTransferService.instance.received.value
        .where((file) => file.orderNumber.trim().toLowerCase() == orderNumber)
        .toList();
  }

  Widget _buildFiles(ThemeData theme, Map<String, dynamic> order) {
    return ValueListenableBuilder<List<ReceivedTransfer>>(
      valueListenable: LocalFileTransferService.instance.received,
      builder: (context, _, _) {
        final files = _filesForOrder(order);
        if (files.isEmpty) {
          return Text(
            'Aucun fichier reçu pour cette commande sur ce poste.',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          );
        }
        return Column(
          children: [
            for (final file in files)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: Text(
                  file.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${file.category} · ${_formatSize(file.size)} · ${_formatDate(file.receivedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Afficher dans le dossier',
                  onPressed: () => _revealFile(file),
                  icon: const Icon(Icons.folder_open_outlined),
                ),
                dense: true,
              ),
          ],
        );
      },
    );
  }

  Widget _buildUpdate(ThemeData theme, Map<String, dynamic> update) {
    final status = update['status'] as String?;
    final comment = update['comment']?.toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            status == null ? Icons.chat_bubble_outline : Icons.circle,
            size: status == null ? 16 : 9,
            color: status == null
                ? theme.colorScheme.onSurfaceVariant
                : _statusColor(status, theme.colorScheme),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${update['user'] ?? 'Utilisateur'}'
                  '${status == null ? ' · commentaire' : ' · ${_statusLabel(status)}'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (comment != null && comment.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(comment, style: const TextStyle(fontSize: 12)),
                ],
                Text(
                  _formatDate(update['created_at']),
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) => Text(
    title,
    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
  );

  Widget _infoRow(ThemeData theme, IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$value',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Icon(icon, color: color.withValues(alpha: 0.8), size: 22),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}
