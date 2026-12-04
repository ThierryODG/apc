import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';

class AdminProductionMonitorScreen extends StatefulWidget {
  const AdminProductionMonitorScreen({super.key});

  @override
  State<AdminProductionMonitorScreen> createState() =>
      _AdminProductionMonitorScreenState();
}

class _AdminProductionMonitorScreenState
    extends State<AdminProductionMonitorScreen> {
  static const _stages = <(String, String, IconData, Color)>[
    ('new', 'À traiter', Icons.inbox_outlined, AppColors.bleu),
    ('in_progress', 'En cours', Icons.settings_outlined, AppColors.orange),
    ('waiting', 'En attente', Icons.pause_circle_outline, AppColors.rouge),
    ('completed', 'Terminées', Icons.task_alt_outlined, AppColors.vert),
  ];

  final _searchController = TextEditingController();
  final Map<String, List<Map<String, dynamic>>> _orders = {};
  final Map<String, int> _counts = {};
  final Map<String, int> _pages = {};
  final Map<String, int> _lastPages = {};
  final Map<String, bool> _loading = {};
  final Map<String, String> _errors = {};
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    for (final (status, _, _, _) in _stages) {
      _orders[status] = [];
      _counts[status] = 0;
      _pages[status] = 1;
      _lastPages[status] = 1;
      _loading[status] = true;
    }
    _loadBoard();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBoard() async {
    await Future.wait(_stages.map((stage) => _loadColumn(stage.$1)));
  }

  Future<void> _loadColumn(String status, {int? page}) async {
    final currentPage = page ?? _pages[status] ?? 1;
    setState(() {
      _loading[status] = true;
      _errors.remove(status);
    });
    try {
      final query = <String, String>{
        'status': status,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
        'page': '$currentPage',
        'per_page': '8',
      };
      final response = await ApiClient().get(
        Uri.parse(ApiEndpoints.adminProductionMonitor)
            .replace(queryParameters: query)
            .toString(),
      );
      final summary = response['summary'] as Map? ?? const {};
      final paginator = response['orders'] as Map? ?? const {};
      final rows = (paginator['data'] as List? ?? const [])
          .map((order) => Map<String, dynamic>.from(order as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _orders[status] = rows;
        _pages[status] =
            int.tryParse('${paginator['current_page']}') ?? currentPage;
        _lastPages[status] = int.tryParse('${paginator['last_page']}') ?? 1;
        for (final (stage, _, _, _) in _stages) {
          _counts[stage] = int.tryParse('${summary[stage]}') ?? 0;
        }
        _loading[status] = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errors[status] = error.toString();
        _loading[status] = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      for (final (status, _, _, _) in _stages) {
        _pages[status] = 1;
      }
      _loadBoard();
    });
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(date);
  }

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _updates(Map<String, dynamic> order) =>
      (order['production_updates'] as List? ?? const [])
          .map((update) => Map<String, dynamic>.from(update as Map))
          .toList();

  String _statusLabel(String? value) => switch (value) {
    'new' => 'À traiter',
    'in_progress' => 'En cours',
    'waiting' => 'En attente',
    'completed' => 'Terminée',
    _ => value?.replaceAll('_', ' ') ?? '—',
  };

  void _showOrderHistory(Map<String, dynamic> order) {
    final customer = _asMap(order['customer']);
    final assignee = _asMap(order['production_assignee']);
    final services = (order['services'] as List? ?? const [])
        .map((service) => '$service')
        .toList();
    final updates = _updates(order);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${order['order_number'] ?? 'Commande'} · Suivi atelier'),
        content: SizedBox(
          width: 560,
          child: ListView(
            shrinkWrap: true,
            children: [
              _infoLine(
                'Service',
                services.isEmpty ? 'Non renseigné' : services.join(', '),
              ),
              _infoLine('Client', '${customer['name'] ?? 'Comptoir'}'),
              _infoLine(
                'État',
                order['status'] == 'draft'
                    ? 'En attente (secrétariat)'
                    : _statusLabel(order['production_status']?.toString()),
              ),
              _infoLine(
                'Exécutant',
                '${assignee['name'] ?? 'Pas encore attribuée'}',
              ),
              _infoLine(
                'Prise en charge',
                _formatDate(order['production_assigned_at']),
              ),
              const Divider(height: 24),
              const Text(
                'Historique et commentaires',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (updates.isEmpty)
                const Text(
                  'Aucune mise à jour ni justification enregistrée.',
                  style: TextStyle(color: AppColors.gris),
                )
              else
                ...updates.map((update) {
                  final comment = update['comment']?.toString().trim() ?? '';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history, color: AppColors.bleu),
                    title: Text(
                      '${_statusLabel(update['status']?.toString())} · ${update['user'] ?? 'Exécutant'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${_formatDate(update['created_at'])}\n${comment.isEmpty ? 'Aucun commentaire ajouté.' : comment}',
                    ),
                  );
                }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _infoLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 125,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.gris, fontSize: 12),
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

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: AppColors.bord)),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Suivi de production',
                    style: TextStyle(
                      color: AppColors.bleu,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Vue de supervision des travaux, responsables et mises à jour.',
                    style: TextStyle(color: AppColors.gris, fontSize: 11),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 260,
              height: 36,
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: const InputDecoration(
                  hintText: 'Ticket, service ou client',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Actualiser le suivi',
              onPressed: _loadBoard,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
        child: Row(
          children: _stages
              .map((stage) => Expanded(child: _summaryCard(stage)))
              .toList(),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _stages.map(_buildColumn).toList(),
          ),
        ),
      ),
    ],
  );

  Widget _summaryCard((String, String, IconData, Color) stage) {
    final (status, title, icon, color) = stage;
    return Container(
      height: 72,
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: AppColors.gris, fontSize: 11),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_counts[status] ?? 0}',
                  style: TextStyle(
                    color: color,
                    fontSize: 19,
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

  Widget _buildColumn((String, String, IconData, Color) stage) {
    final (status, title, icon, color) = stage;
    final orders = _orders[status] ?? const <Map<String, dynamic>>[];
    return Container(
      width: 280,
      margin: const EdgeInsets.only(right: 12),
      decoration: const BoxDecoration(
        color: Color(0xFFF3F5F7),
        border: Border(top: BorderSide(color: AppColors.bord)),
      ),
      child: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: AppColors.bord),
                top: BorderSide(color: color, width: 3),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 17),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  '${_counts[status] ?? 0}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading[status] == true
                ? const Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _errors[status] != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _errors[status]!,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.rouge,
                              fontSize: 11,
                            ),
                          ),
                          TextButton(
                            onPressed: () => _loadColumn(status),
                            child: const Text('Réessayer'),
                          ),
                        ],
                      ),
                    ),
                  )
                : orders.isEmpty
                ? const Center(
                    child: Text(
                      'Aucun travail',
                      style: TextStyle(color: AppColors.gris, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(9),
                    itemCount: orders.length,
                    itemBuilder: (context, index) =>
                        _buildOrderCard(orders[index], color),
                  ),
          ),
          if ((_lastPages[status] ?? 1) > 1)
            Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.bord)),
              ),
              child: Row(
                children: [
                  Text(
                    'Page ${_pages[status]} / ${_lastPages[status]}',
                    style: const TextStyle(color: AppColors.gris, fontSize: 10),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Page précédente',
                    onPressed: (_pages[status] ?? 1) <= 1
                        ? null
                        : () => _loadColumn(status, page: _pages[status]! - 1),
                    icon: const Icon(Icons.chevron_left, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Page suivante',
                    onPressed:
                        (_pages[status] ?? 1) >= (_lastPages[status] ?? 1)
                        ? null
                        : () => _loadColumn(status, page: _pages[status]! + 1),
                    icon: const Icon(Icons.chevron_right, size: 19),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order, Color color) {
    final services = (order['services'] as List? ?? const [])
        .map((service) => '$service')
        .toList();
    final customer = _asMap(order['customer']);
    final assignee = _asMap(order['production_assignee']);
    final updates = _updates(order);
    final latestComment = updates
        .map((update) => update['comment']?.toString().trim() ?? '')
        .firstWhere((comment) => comment.isNotEmpty, orElse: () => '');
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      color: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)),
        side: BorderSide(color: AppColors.bord),
      ),
      child: InkWell(
        onTap: () => _showOrderHistory(order),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                services.isEmpty
                    ? 'Service non renseigné'
                    : services.join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.bleu,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${order['order_number'] ?? 'Ticket'}',
                style: const TextStyle(
                  color: AppColors.gris,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Divider(height: 16),
              Text(
                '${customer['name'] ?? 'Client comptoir'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 14,
                    color: AppColors.gris,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${assignee['name'] ?? 'Non attribuée'}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ],
              ),
              if (order['production_assigned_at'] != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Prise en charge ${_formatDate(order['production_assigned_at'])}',
                  style: const TextStyle(color: AppColors.gris, fontSize: 9),
                ),
              ],
              if (latestComment.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  latestComment,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.open_in_new, size: 13, color: color),
                  const SizedBox(width: 4),
                  Text(
                    'Voir l’historique',
                    style: TextStyle(
                      color: color,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
