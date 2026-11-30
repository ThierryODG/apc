import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../shared/pagination_controls.dart';

class CashFlowsScreen extends StatefulWidget {
  const CashFlowsScreen({super.key});

  @override
  State<CashFlowsScreen> createState() => _CashFlowsScreenState();
}

class _CashFlowsScreenState extends State<CashFlowsScreen> {
  static const _pageSize = 15;
  List<Map<String, dynamic>> _flows = [];
  Map<String, dynamic> _summary = {};
  bool _loading = true;
  String? _error;
  String _typeFilter = 'all';
  int _page = 1;
  int _lastPage = 1;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int page = 1}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final type = _typeFilter == 'all' ? '' : '&flow_type=$_typeFilter';
      final response = await ApiClient().get(
        '${ApiEndpoints.accountingCashFlows}?page=$page&per_page=$_pageSize$type',
      );
      final paginator = Map<String, dynamic>.from(
        response['cash_flows'] as Map,
      );
      if (!mounted) return;
      setState(() {
        _flows = ApiClient.extractList(
          response,
          'cash_flows',
        ).map((flow) => Map<String, dynamic>.from(flow as Map)).toList();
        _summary = Map<String, dynamic>.from(response['summary'] as Map? ?? {});
        _page = int.tryParse('${paginator['current_page']}') ?? page;
        _lastPage = int.tryParse('${paginator['last_page']}') ?? 1;
        _total = int.tryParse('${paginator['total']}') ?? _flows.length;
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
    return '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ' ')} F';
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _category(String? value) => switch (value) {
    'vente_comptoir' => 'Vente comptoir',
    'reglement_client' => 'Règlement client',
    'vente_remboursement' => 'Remboursement',
    'autre_entree' => 'Autre entrée',
    'autre_sortie' => 'Autre sortie',
    'achat_papier' => 'Achat de papier',
    'consommable' => 'Consommables',
    'maintenance' => 'Maintenance',
    'loyer' => 'Loyer',
    'salaire' => 'Salaire',
    _ => value?.replaceAll('_', ' ') ?? '—',
  };

  String _paymentMethod(String? value) => switch (value) {
    'cash' => 'Espèces',
    'mobile_money' => 'Mobile Money',
    'bank_transfer' => 'Virement',
    'check' => 'Chèque',
    _ => value ?? '—',
  };

  void _selectFilter(String value) {
    setState(() {
      _typeFilter = value;
      _page = 1;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.account_balance_outlined,
                color: AppColors.bleu,
                size: 22,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Journal de trésorerie',
                      style: TextStyle(
                        color: AppColors.bleu,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Suivi chronologique des encaissements et décaissements.',
                      style: TextStyle(color: AppColors.gris, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: _openCreateDialog,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Nouveau mouvement'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orange,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
        if (!_loading && _error == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Row(
              children: [
                _SummaryCard(
                  label: 'Total des encaissements',
                  value: _formatAmount(_summary['total_in']),
                  icon: Icons.south_west,
                  color: AppColors.vert,
                ),
                const SizedBox(width: 12),
                _SummaryCard(
                  label: 'Total des décaissements',
                  value: _formatAmount(_summary['total_out']),
                  icon: Icons.north_east,
                  color: AppColors.rouge,
                ),
                const SizedBox(width: 12),
                _SummaryCard(
                  label: 'Solde net des mouvements',
                  value: _formatAmount(_summary['net']),
                  icon: Icons.account_balance_wallet_outlined,
                  color: AppColors.bleu,
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            children: [
              _FilterButton(
                label: 'Toutes les opérations',
                selected: _typeFilter == 'all',
                onTap: () => _selectFilter('all'),
              ),
              const SizedBox(width: 8),
              _FilterButton(
                label: 'Encaissements',
                selected: _typeFilter == 'in',
                onTap: () => _selectFilter('in'),
              ),
              const SizedBox(width: 8),
              _FilterButton(
                label: 'Décaissements',
                selected: _typeFilter == 'out',
                onTap: () => _selectFilter('out'),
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
              : _flows.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        size: 38,
                        color: AppColors.gris,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _typeFilter == 'all'
                            ? 'Aucune opération de trésorerie sur cet exercice.'
                            : _typeFilter == 'in'
                            ? 'Aucun encaissement sur cet exercice.'
                            : 'Aucun décaissement sur cet exercice.',
                        style: const TextStyle(color: AppColors.gris),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Les règlements, remboursements et mouvements saisis apparaîtront ici.',
                        style: TextStyle(color: AppColors.gris, fontSize: 11),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Column(
                    children: [
                      Expanded(
                        child: _MovementTable(
                          flows: _flows,
                          formatAmount: _formatAmount,
                          formatDate: _formatDate,
                          category: _category,
                          paymentMethod: _paymentMethod,
                        ),
                      ),
                      PaginationControls(
                        page: _page,
                        lastPage: _lastPage,
                        totalItems: _total,
                        pageSize: _pageSize,
                        itemCount: _flows.length,
                        onPageChanged: (page) => _load(page: page),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _openCreateDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => const _CreateCashFlowDialog(),
    );
    if (created == true) _load(page: 1);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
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
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.bord),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppColors.gris, fontSize: 11),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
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
    ),
  );
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: selected ? Colors.white : AppColors.texte,
      backgroundColor: selected ? AppColors.bleu : Colors.white,
      side: BorderSide(color: selected ? AppColors.bleu : AppColors.bord),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      visualDensity: VisualDensity.compact,
    ),
    child: Text(label, style: const TextStyle(fontSize: 11)),
  );
}

class _MovementTable extends StatelessWidget {
  const _MovementTable({
    required this.flows,
    required this.formatAmount,
    required this.formatDate,
    required this.category,
    required this.paymentMethod,
  });

  final List<Map<String, dynamic>> flows;
  final String Function(dynamic) formatAmount;
  final String Function(dynamic) formatDate;
  final String Function(String?) category;
  final String Function(String?) paymentMethod;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          color: const Color(0xFFF4F6F8),
          child: const Row(
            children: [
              _TableHeader('DATE', flex: 2),
              _TableHeader('LIBELLÉ', flex: 4),
              _TableHeader('NATURE', flex: 2),
              _TableHeader('ORIGINE', flex: 2),
              _TableHeader('MODE', flex: 2),
              _TableHeader('RESPONSABLE', flex: 2),
              _TableHeader('MONTANT', flex: 2, alignEnd: true),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: flows.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.bord),
            itemBuilder: (context, index) {
              final flow = flows[index];
              final isIn = flow['flow_type'] == 'in';
              final color = isIn ? AppColors.vert : AppColors.rouge;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    _TableCell(formatDate(flow['flow_date']), flex: 2),
                    _TableCell('${flow['description'] ?? '—'}', flex: 4),
                    Expanded(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            isIn ? 'Encaissement' : 'Décaissement',
                            style: TextStyle(
                              color: color,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _TableCell(category(flow['category']?.toString()), flex: 2),
                    _TableCell(
                      paymentMethod(flow['payment_method']?.toString()),
                      flex: 2,
                    ),
                    _TableCell('${flow['user']?['name'] ?? '—'}', flex: 2),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${isIn ? '+' : '−'} ${formatAmount(flow['amount'])}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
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

class _TableHeader extends StatelessWidget {
  const _TableHeader(this.label, {required this.flex, this.alignEnd = false});

  final String label;
  final int flex;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Text(
      label,
      textAlign: alignEnd ? TextAlign.end : TextAlign.start,
      style: const TextStyle(
        color: AppColors.gris,
        fontSize: 9,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _TableCell extends StatelessWidget {
  const _TableCell(this.value, {required this.flex});

  final String value;
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppColors.texte, fontSize: 10),
    ),
  );
}

class _CreateCashFlowDialog extends StatefulWidget {
  const _CreateCashFlowDialog();

  @override
  State<_CreateCashFlowDialog> createState() => _CreateCashFlowDialogState();
}

class _CreateCashFlowDialogState extends State<_CreateCashFlowDialog> {
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();
  String _type = 'in';
  String _category = 'autre_entree';
  String _paymentMethod = 'cash';
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _descriptionController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', '.'),
    );
    if (_descriptionController.text.trim().isEmpty ||
        amount == null ||
        amount <= 0) {
      setState(
        () => _error = 'Saisissez un libellé et un montant supérieur à zéro.',
      );
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ApiClient().post(ApiEndpoints.accountingCashFlows, {
        'flow_type': _type,
        'description': _descriptionController.text.trim(),
        'amount': amount,
        'category': _category,
        'payment_method': _paymentMethod,
        'flow_date': DateTime.now().toIso8601String(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = _type == 'in'
        ? const {'autre_entree': 'Autre entrée'}
        : const {
            'autre_sortie': 'Autre sortie',
            'achat_papier': 'Achat de papier',
            'consommable': 'Consommables',
            'maintenance': 'Maintenance',
            'loyer': 'Loyer',
            'salaire': 'Salaire',
          };

    return AlertDialog(
      title: const Text('Enregistrer un mouvement de trésorerie'),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: AppColors.rouge)),
              const SizedBox(height: 10),
            ],
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'in', label: Text('Encaissement')),
                ButtonSegment(value: 'out', label: Text('Décaissement')),
              ],
              selected: {_type},
              onSelectionChanged: _loading
                  ? null
                  : (selection) => setState(() {
                      _type = selection.first;
                      _category = _type == 'in'
                          ? 'autre_entree'
                          : 'autre_sortie';
                    }),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(labelText: 'Libellé *'),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Montant *',
                suffixText: 'FCFA',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(
                labelText: 'Nature du mouvement *',
              ),
              items: categories.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: _loading
                  ? null
                  : (value) {
                      if (value != null) setState(() => _category = value);
                    },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod,
              decoration: const InputDecoration(
                labelText: 'Mode de paiement *',
              ),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Espèces')),
                DropdownMenuItem(
                  value: 'mobile_money',
                  child: Text('Mobile Money'),
                ),
                DropdownMenuItem(
                  value: 'bank_transfer',
                  child: Text('Virement bancaire'),
                ),
                DropdownMenuItem(value: 'check', child: Text('Chèque')),
              ],
              onChanged: _loading
                  ? null
                  : (value) {
                      if (value != null) setState(() => _paymentMethod = value);
                    },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _submit,
          icon: _loading
              ? const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 17),
          label: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
