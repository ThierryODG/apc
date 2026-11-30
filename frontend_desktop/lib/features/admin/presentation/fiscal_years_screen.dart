import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';

class FiscalYearsScreen extends StatefulWidget {
  const FiscalYearsScreen({super.key});

  @override
  State<FiscalYearsScreen> createState() => _FiscalYearsScreenState();
}

class _FiscalYearsScreenState extends State<FiscalYearsScreen> {
  List<Map<String, dynamic>> _years = [];
  Map<String, dynamic>? _selected;
  String _filter = 'all';
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> get _visibleYears => _years.where((year) {
    if (_filter == 'open') return year['status'] != 'closed';
    if (_filter == 'closed') return year['status'] == 'closed';
    return true;
  }).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().get(ApiEndpoints.adminFiscalYears);
      final years = ApiClient.extractList(
        response,
        'fiscal_years',
      ).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _years = years;
        _selected = years
            .where((year) => year['id'] == _selected?['id'])
            .firstOrNull;
        if (_filter != 'all' &&
            _selected != null &&
            ((_filter == 'closed') != (_selected!['status'] == 'closed'))) {
          _selected = null;
        }
        _selected ??= _visibleYears.firstOrNull;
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

  Future<void> _openEditor([Map<String, dynamic>? fiscalYear]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _FiscalYearDialog(fiscalYear: fiscalYear),
    );
    if (saved == true) await _load();
  }

  Future<void> _activate(Map<String, dynamic> year) async {
    try {
      await ApiClient().post(
        ApiEndpoints.adminFiscalYearActivate(year['id']),
        {},
      );
      await _load();
    } catch (error) {
      _showMessage('Impossible d’activer l’exercice : $error');
    }
  }

  Future<void> _close(Map<String, dynamic> year) async {
    final confirmed = await _confirm(
      title: 'Clôturer l’exercice ?',
      message:
          'L’exercice sera clôturé et ne pourra plus être modifié ou réactivé.',
      confirmLabel: 'Clôturer',
    );
    if (!confirmed) return;
    try {
      await ApiClient().post(ApiEndpoints.adminFiscalYearClose(year['id']), {});
      await _load();
    } catch (error) {
      _showMessage('Impossible de clôturer l’exercice : $error');
    }
  }

  Future<void> _delete(Map<String, dynamic> year) async {
    final confirmed = await _confirm(
      title: 'Supprimer l’exercice ?',
      message: 'Cette suppression est définitive et n’est possible que si aucune opération n’y est rattachée.',
      confirmLabel: 'Supprimer',
    );
    if (!confirmed) return;
    try {
      await ApiClient().delete(ApiEndpoints.adminFiscalYear(year['id']));
      if (_selected?['id'] == year['id']) _selected = null;
      await _load();
    } catch (error) {
      _showMessage('Impossible de supprimer l’exercice : $error');
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  int _activityCount(Map<String, dynamic> year) {
    return [
      'orders_count',
      'payments_count',
      'expenses_count',
      'cash_flows_count',
      'daily_registers_count',
    ].fold(0, (total, key) => total + (int.tryParse('${year[key]}') ?? 0));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleYears = _visibleYears;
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
                'Exercices fiscaux',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
              FilledButton.icon(
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Nouvel exercice'),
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
              const Icon(Icons.filter_list, size: 17, color: AppColors.gris),
              const SizedBox(width: 8),
              for (final filter in const [
                ('all', 'Tous'),
                ('open', 'Ouverts'),
                ('closed', 'Clôturés'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(filter.$2),
                    selected: _filter == filter.$1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _filter = filter.$1;
                      _selected = _visibleYears.firstOrNull;
                    }),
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
                      flex: 6,
                      child: visibleYears.isEmpty
                          ? const Center(child: Text('Aucun exercice fiscal.'))
                          : ListView.separated(
                              itemCount: visibleYears.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: AppColors.bord,
                              ),
                              itemBuilder: (context, index) {
                                final year = visibleYears[index];
                                final selected = _selected?['id'] == year['id'];
                                final active = year['is_active'] == true;
                                final closed = year['status'] == 'closed';
                                return Material(
                                  color: selected
                                      ? const Color(0xFFDCEAF7)
                                      : Colors.white,
                                  child: InkWell(
                                    onTap: () =>
                                        setState(() => _selected = year),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.calendar_month_outlined,
                                            color: active
                                                ? AppColors.vert
                                                : AppColors.gris,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${year['name'] ?? '—'}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                Text(
                                                  '${year['start_date'] ?? ''} → ${year['end_date'] ?? ''}',
                                                  style: const TextStyle(
                                                    color: AppColors.gris,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          _statusLabel(active, closed),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 4, child: _buildDetails(_selected, theme)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _statusLabel(bool active, bool closed) => Text(
    closed
        ? 'Clôturé'
        : active
        ? 'Actif'
        : 'Ouvert',
    style: TextStyle(
      color: closed
          ? AppColors.gris
          : active
          ? AppColors.vert
          : AppColors.bleu,
      fontSize: 10,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _buildDetails(Map<String, dynamic>? year, ThemeData theme) {
    if (year == null) {
      return const Center(
        child: Text('Sélectionnez un exercice pour afficher ses détails.'),
      );
    }
    final active = year['is_active'] == true;
    final closed = year['status'] == 'closed';
    final activityCount = _activityCount(year);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: const Text(
            'Détail de l’exercice',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                '${year['name'] ?? '—'}',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              _detail('Code', '${year['code'] ?? '—'}'),
              _detail('Début', '${year['start_date'] ?? '—'}'),
              _detail('Fin', '${year['end_date'] ?? '—'}'),
              _detail(
                'État',
                closed
                    ? 'Clôturé'
                    : active
                    ? 'Actif'
                    : 'Ouvert, inactif',
              ),
              const Divider(height: 24),
              _detail('Commandes', '${year['orders_count'] ?? 0}'),
              _detail('Paiements', '${year['payments_count'] ?? 0}'),
              _detail('Dépenses', '${year['expenses_count'] ?? 0}'),
              _detail('Opérations liées', '$activityCount'),
              if ((year['notes'] as String?)?.isNotEmpty == true)
                _detail('Notes', '${year['notes']}'),
              if (activityCount > 0 && !closed) ...[
                const SizedBox(height: 12),
                const Text(
                  'Les dates et le code sont verrouillés dès que des opérations sont enregistrées.',
                  style: TextStyle(color: AppColors.gris, fontSize: 10),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!closed)
                OutlinedButton.icon(
                  onPressed: () => _openEditor(year),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Modifier'),
                ),
              if (!closed && !active)
                OutlinedButton.icon(
                  onPressed: () => _activate(year),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Activer'),
                ),
              if (!closed && active)
                OutlinedButton.icon(
                  onPressed: () => _close(year),
                  icon: const Icon(Icons.lock_outline, size: 16),
                  label: const Text('Clôturer'),
                ),
              if (!active && activityCount == 0)
                TextButton.icon(
                  onPressed: () => _delete(year),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Supprimer'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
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

class _FiscalYearDialog extends StatefulWidget {
  const _FiscalYearDialog({this.fiscalYear});
  final Map<String, dynamic>? fiscalYear;

  @override
  State<_FiscalYearDialog> createState() => _FiscalYearDialogState();
}

class _FiscalYearDialogState extends State<_FiscalYearDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _startController;
  late final TextEditingController _endController;
  late final TextEditingController _notesController;
  bool _saving = false;
  String? _error;

  bool get _hasActivity {
    final year = widget.fiscalYear;
    if (year == null) return false;
    return [
      'orders_count',
      'payments_count',
      'expenses_count',
      'cash_flows_count',
      'daily_registers_count',
    ].any((key) => (int.tryParse('${year[key]}') ?? 0) > 0);
  }

  @override
  void initState() {
    super.initState();
    final year = widget.fiscalYear;
    _nameController = TextEditingController(text: '${year?['name'] ?? ''}');
    _codeController = TextEditingController(text: '${year?['code'] ?? ''}');
    _startController = TextEditingController(
      text: '${year?['start_date'] ?? ''}',
    );
    _endController = TextEditingController(text: '${year?['end_date'] ?? ''}');
    _notesController = TextEditingController(text: '${year?['notes'] ?? ''}');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _startController.dispose();
    _endController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameController.text.trim().isEmpty ||
        _codeController.text.trim().isEmpty ||
        _startController.text.trim().isEmpty ||
        _endController.text.trim().isEmpty) {
      setState(() => _error = 'Nom, code et dates sont obligatoires.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final payload = {
      'name': _nameController.text.trim(),
      'code': _codeController.text.trim(),
      'start_date': _startController.text.trim(),
      'end_date': _endController.text.trim(),
      'notes': _notesController.text.trim(),
    };
    try {
      final year = widget.fiscalYear;
      if (year == null) {
        await ApiClient().post(ApiEndpoints.adminFiscalYears, payload);
      } else {
        await ApiClient().put(
          ApiEndpoints.adminFiscalYear(year['id']),
          payload,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.fiscalYear != null;
    final locked = editing && _hasActivity;
    return AlertDialog(
      title: Text(editing ? 'Modifier l’exercice' : 'Créer un exercice'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.rouge),
                    ),
                  ),
                ),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nom'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _codeController,
                enabled: !locked,
                decoration: const InputDecoration(labelText: 'Code unique'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startController,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Date de début',
                        hintText: 'AAAA-MM-JJ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _endController,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Date de fin',
                        hintText: 'AAAA-MM-JJ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              if (locked)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Cet exercice contient déjà des opérations : son code et ses dates ne peuvent pas être modifiés.',
                    style: TextStyle(color: AppColors.gris, fontSize: 10),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
        ),
      ],
    );
  }
}
