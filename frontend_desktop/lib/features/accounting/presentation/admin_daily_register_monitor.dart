import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../shared/pagination_controls.dart';

class AdminDailyRegisterMonitor extends StatefulWidget {
  const AdminDailyRegisterMonitor({super.key});

  @override
  State<AdminDailyRegisterMonitor> createState() =>
      _AdminDailyRegisterMonitorState();
}

class _AdminDailyRegisterMonitorState extends State<AdminDailyRegisterMonitor> {
  static const _pageSize = 15;
  List<Map<String, dynamic>> _fiscalYears = [];
  List<Map<String, dynamic>> _registers = [];
  Map<String, dynamic> _summary = {};
  int? _fiscalYearId;
  String _status = 'all';
  int _page = 1;
  int _lastPage = 1;
  int _total = 0;
  bool _loading = true;
  String? _error;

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
      ).map((item) => Map<String, dynamic>.from(item as Map)).toList();
      if (!mounted) return;
      final activeYears = years.where((year) => year['is_active'] == true);
      setState(() {
        _fiscalYears = years;
        if (_fiscalYearId == null ||
            !years.any((year) => year['id'] == _fiscalYearId)) {
          _fiscalYearId = activeYears.isNotEmpty
              ? int.tryParse('${activeYears.first['id']}')
              : years.isNotEmpty
              ? int.tryParse('${years.first['id']}')
              : null;
        }
      });
      if (_fiscalYearId == null) {
        setState(() => _loading = false);
        return;
      }
      await _loadRegisters();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadRegisters({int page = 1}) async {
    final yearId = _fiscalYearId;
    if (yearId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final statusFilter = _status == 'all' ? '' : '&status=$_status';
      final response = await ApiClient().get(
        '${ApiEndpoints.adminDailyRegisters}?fiscal_year_id=$yearId&page=$page&per_page=$_pageSize$statusFilter',
      );
      final paginator = Map<String, dynamic>.from(response['registers'] as Map);
      if (!mounted) return;
      setState(() {
        _registers = ApiClient.extractList(
          response,
          'registers',
        ).map((item) => Map<String, dynamic>.from(item as Map)).toList();
        _summary = Map<String, dynamic>.from(response['summary'] as Map? ?? {});
        _page = int.tryParse('${paginator['current_page']}') ?? page;
        _lastPage = int.tryParse('${paginator['last_page']}') ?? 1;
        _total = int.tryParse('${paginator['total']}') ?? _registers.length;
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

  String _amount(dynamic value) {
    final amount = (double.tryParse('$value') ?? 0).round();
    return '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ' ')} F';
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  void _setStatus(String status) {
    setState(() {
      _status = status;
      _page = 1;
    });
    _loadRegisters();
  }

  @override
  Widget build(BuildContext context) {
    final currentYear = _fiscalYears.where(
      (year) => year['id'] == _fiscalYearId,
    );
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
                Icons.monitor_heart_outlined,
                color: AppColors.bleu,
                size: 23,
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Suivi des clôtures de caisse',
                      style: TextStyle(
                        color: AppColors.bleu,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'État des sessions, responsables, soldes théoriques et écarts constatés.',
                      style: TextStyle(color: AppColors.gris, fontSize: 11),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _fiscalYearId,
                  decoration: const InputDecoration(
                    labelText: 'Exercice fiscal',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: _fiscalYears.map((year) {
                    return DropdownMenuItem<int>(
                      value: int.tryParse('${year['id']}'),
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
                          setState(() {
                            _fiscalYearId = value;
                            _page = 1;
                          });
                          _loadRegisters();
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
                  Text(_error!, style: const TextStyle(color: AppColors.rouge)),
                  const SizedBox(height: 10),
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
                'Créez un exercice fiscal pour consulter le suivi des caisses.',
                style: TextStyle(color: AppColors.gris),
              ),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 15, 20, 8),
            child: Row(
              children: [
                _OverviewCard(
                  label: 'Caisses ouvertes',
                  value: '${_summary['open_count'] ?? 0}',
                  color: AppColors.vert,
                  icon: Icons.lock_open_outlined,
                ),
                const SizedBox(width: 10),
                _OverviewCard(
                  label: 'Clôtures enregistrées',
                  value: '${_summary['closed_count'] ?? 0}',
                  color: AppColors.bleu,
                  icon: Icons.lock_clock_outlined,
                ),
                const SizedBox(width: 10),
                _OverviewCard(
                  label: 'Journées avec écart',
                  value: '${_summary['discrepancies_count'] ?? 0}',
                  color: AppColors.rouge,
                  icon: Icons.warning_amber_outlined,
                ),
                const SizedBox(width: 10),
                _OverviewCard(
                  label: 'Total des écarts absolus',
                  value: _amount(_summary['discrepancies_total']),
                  color: AppColors.orange,
                  icon: Icons.compare_arrows_outlined,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
            child: Row(
              children: [
                _StatusFilter(
                  label: 'Toutes les journées',
                  selected: _status == 'all',
                  onTap: () => _setStatus('all'),
                ),
                const SizedBox(width: 7),
                _StatusFilter(
                  label: 'Ouvertes',
                  selected: _status == 'open',
                  onTap: () => _setStatus('open'),
                ),
                const SizedBox(width: 7),
                _StatusFilter(
                  label: 'Clôturées',
                  selected: _status == 'closed',
                  onTap: () => _setStatus('closed'),
                ),
                const Spacer(),
                if (currentYear.isNotEmpty)
                  Text(
                    '${currentYear.first['name'] ?? currentYear.first['code']}',
                    style: const TextStyle(color: AppColors.gris, fontSize: 11),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _registers.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_busy_outlined,
                          color: AppColors.gris,
                          size: 36,
                        ),
                        SizedBox(height: 9),
                        Text(
                          'Aucune session de caisse pour cet exercice.',
                          style: TextStyle(color: AppColors.gris),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Les ouvertures et clôtures enregistrées par les équipes apparaîtront ici.',
                          style: TextStyle(color: AppColors.gris, fontSize: 11),
                        ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                    child: Column(
                      children: [
                        Expanded(
                          child: _RegisterTable(
                            registers: _registers,
                            amount: _amount,
                            date: _date,
                            onOpen: _showDetails,
                          ),
                        ),
                        PaginationControls(
                          page: _page,
                          lastPage: _lastPage,
                          totalItems: _total,
                          pageSize: _pageSize,
                          itemCount: _registers.length,
                          onPageChanged: (page) => _loadRegisters(page: page),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ],
    );
  }

  void _showDetails(Map<String, dynamic> register) {
    final isOpen = register['status'] == 'open';
    final expected =
        register['live_theoretical_balance'] ??
        register['expected_closing_balance'];
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Caisse du ${_date(register['register_date'])}'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailRow('Responsable', '${register['user']?['name'] ?? '—'}'),
              _DetailRow('Statut', isOpen ? 'Ouverte' : 'Clôturée'),
              _DetailRow('Ouverture', _amount(register['opening_balance'])),
              _DetailRow(
                'Ventes en espèces',
                _amount(
                  register['live_cash_sales'] ?? register['cash_sales_total'],
                ),
              ),
              _DetailRow(
                'Autres encaissements',
                _amount(register['live_cash_in'] ?? register['cash_in_total']),
              ),
              _DetailRow(
                'Décaissements',
                _amount(
                  register['live_cash_out'] ?? register['cash_out_total'],
                ),
              ),
              _DetailRow('Solde théorique', _amount(expected)),
              if (!isOpen) ...[
                _DetailRow(
                  'Montant réellement compté',
                  _amount(register['actual_closing_balance']),
                ),
                _DetailRow(
                  'Écart',
                  _amount(register['discrepancy']),
                  valueColor:
                      (double.tryParse('${register['discrepancy']}') ?? 0) == 0
                      ? AppColors.vert
                      : AppColors.rouge,
                ),
              ],
              if (register['notes'] != null &&
                  '${register['notes']}'.isNotEmpty)
                _DetailRow('Note de clôture', '${register['notes']}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.bord),
      ),
      child: Row(
        children: [
          Icon(icon, size: 21, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppColors.gris, fontSize: 9),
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

class _StatusFilter extends StatelessWidget {
  const _StatusFilter({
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      visualDensity: VisualDensity.compact,
    ),
    child: Text(label, style: const TextStyle(fontSize: 10)),
  );
}

class _RegisterTable extends StatelessWidget {
  const _RegisterTable({
    required this.registers,
    required this.amount,
    required this.date,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> registers;
  final String Function(dynamic) amount;
  final String Function(dynamic) date;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.bord),
    ),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          color: const Color(0xFFF4F6F8),
          child: const Row(
            children: [
              _RegisterHeader('JOURNÉE', flex: 2),
              _RegisterHeader('RESPONSABLE', flex: 3),
              _RegisterHeader('STATUT', flex: 2),
              _RegisterHeader('FOND INITIAL', flex: 2),
              _RegisterHeader('ENCAISSÉ', flex: 2),
              _RegisterHeader('DÉCAISSÉ', flex: 2),
              _RegisterHeader('SOLDE ATTENDU', flex: 2),
              _RegisterHeader('ÉCART', flex: 2),
              _RegisterHeader('', flex: 1),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: registers.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.bord),
            itemBuilder: (context, index) {
              final register = registers[index];
              final isOpen = register['status'] == 'open';
              final discrepancy =
                  double.tryParse('${register['discrepancy']}') ?? 0;
              final cashIn =
                  (double.tryParse(
                        '${register['live_cash_sales'] ?? register['cash_sales_total']}',
                      ) ??
                      0) +
                  (double.tryParse(
                        '${register['live_cash_in'] ?? register['cash_in_total']}',
                      ) ??
                      0);
              final cashOut =
                  register['live_cash_out'] ?? register['cash_out_total'];
              final expected =
                  register['live_theoretical_balance'] ??
                  register['expected_closing_balance'];
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    _RegisterCell(date(register['register_date']), flex: 2),
                    _RegisterCell(
                      '${register['user']?['name'] ?? '—'}',
                      flex: 3,
                    ),
                    Expanded(
                      flex: 2,
                      child: Row(
                        children: [
                          Icon(
                            isOpen ? Icons.circle : Icons.check_circle_outline,
                            size: 12,
                            color: isOpen ? AppColors.vert : AppColors.gris,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isOpen ? 'Ouverte' : 'Clôturée',
                            style: TextStyle(
                              color: isOpen ? AppColors.vert : AppColors.gris,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _RegisterCell(amount(register['opening_balance']), flex: 2),
                    _RegisterCell(amount(cashIn), flex: 2),
                    _RegisterCell(amount(cashOut), flex: 2),
                    _RegisterCell(amount(expected), flex: 2),
                    Expanded(
                      flex: 2,
                      child: Text(
                        isOpen
                            ? '—'
                            : '${discrepancy > 0 ? '+' : ''}${amount(discrepancy)}',
                        style: TextStyle(
                          color: isOpen
                              ? AppColors.gris
                              : discrepancy.abs() < 0.01
                              ? AppColors.vert
                              : AppColors.rouge,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 1,
                      child: IconButton(
                        tooltip: 'Consulter le détail de la journée',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onOpen(register),
                        icon: const Icon(Icons.open_in_new, size: 16),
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

class _RegisterHeader extends StatelessWidget {
  const _RegisterHeader(this.label, {required this.flex});

  final String label;
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.gris,
        fontSize: 8,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _RegisterCell extends StatelessWidget {
  const _RegisterCell(this.value, {required this.flex});

  final String value;
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppColors.texte, fontSize: 9),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, {this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.gris, fontSize: 11),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? AppColors.texte,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
