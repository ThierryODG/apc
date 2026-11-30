import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../models/customer.dart';

class InquiriesScreen extends StatefulWidget {
  const InquiriesScreen({super.key});

  @override
  State<InquiriesScreen> createState() => _InquiriesScreenState();
}

class _InquiriesScreenState extends State<InquiriesScreen> {
  List<Map<String, dynamic>> _inquiries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient().get(ApiEndpoints.secretaryInquiries);
      final list = ApiClient.extractList(res, 'inquiries');
      setState(() {
        _inquiries = list.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openNewInquiryDialog() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => const _NewInquiryDialog(),
    );
    if (ok == true) _load();
  }

  String _fmt(dynamic v) {
    final n = (double.tryParse('$v') ?? 0).toInt();
    if (n >= 1000) {
      final thousands = n ~/ 1000;
      final remainder = n % 1000;
      return '$thousands ${remainder.toString().padLeft(3, '0')} F';
    }
    return '$n F';
  }

  String _shortDate(dynamic value) {
    if (value == null) return '';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return '';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFE9EAEC),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Text(
                'Demandes de devis',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: _load,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.refresh, size: 19),
              ),
              OutlinedButton.icon(
                onPressed: _openNewInquiryDialog,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const RoundedRectangleBorder(),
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
              : _inquiries.isEmpty
              ? const Center(
                  child: Text(
                    'Aucune demande de devis.',
                    style: TextStyle(color: AppColors.gris, fontSize: 13),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: const BoxDecoration(
                        color: Color(0xFFDCDDDF),
                        border: Border(
                          bottom: BorderSide(color: AppColors.bord),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(flex: 2, child: _InquiryColumnHeader('N°')),
                          Expanded(
                            flex: 3,
                            child: _InquiryColumnHeader('Client'),
                          ),
                          Expanded(
                            flex: 5,
                            child: _InquiryColumnHeader('Objet'),
                          ),
                          Expanded(
                            flex: 2,
                            child: _InquiryColumnHeader('Date'),
                          ),
                          Expanded(
                            flex: 2,
                            child: _InquiryColumnHeader('Montant estimé'),
                          ),
                          Expanded(
                            flex: 3,
                            child: _InquiryColumnHeader('État'),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _inquiries.length,
                        itemBuilder: (context, index) {
                          final inquiry = _inquiries[index];
                          final status = inquiry['status'] ?? 'pending';
                          final converted =
                              status == 'converted' || status == 'completed';
                          return Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: const BoxDecoration(
                              color: AppColors.blanc,
                              border: Border(
                                bottom: BorderSide(color: AppColors.bord),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    inquiry['quote_number'] ??
                                        '#${inquiry['id']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    inquiry['customer']?['name'] ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Expanded(
                                  flex: 5,
                                  child: Text(
                                    inquiry['title'] ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    _shortDate(inquiry['created_at']),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    _fmt(inquiry['estimated_amount']),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    converted
                                        ? 'Converti en commande'
                                        : 'En attente',
                                    style: const TextStyle(fontSize: 12),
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
        ),
      ],
    );
  }
}

class _InquiryColumnHeader extends StatelessWidget {
  final String label;

  const _InquiryColumnHeader(this.label);

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
  );
}

class _NewInquiryDialog extends StatefulWidget {
  const _NewInquiryDialog();

  @override
  State<_NewInquiryDialog> createState() => _NewInquiryDialogState();
}

class _NewInquiryDialogState extends State<_NewInquiryDialog> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  List<Customer> _customers = [];
  Customer? _selectedCustomer;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    try {
      final res = await ApiClient().get(ApiEndpoints.secretaryCustomers);
      final list = ApiClient.extractList(res, 'customers');
      setState(() {
        _customers = list
            .map((c) => Customer.fromJson(c as Map<String, dynamic>))
            .toList();
        if (_customers.isNotEmpty) _selectedCustomer = _customers.first;
      });
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty || _selectedCustomer == null) {
      setState(() => _error = 'Client et objet du devis sont obligatoires.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ApiClient().post(ApiEndpoints.secretaryInquiries, {
        'customer_id': _selectedCustomer!.id,
        'title': _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'estimated_amount': double.tryParse(_amountCtrl.text.trim()) ?? 0.0,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: const RoundedRectangleBorder(),
      child: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: AppColors.bleu,
                borderRadius: BorderRadius.zero,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.request_quote_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Nouvelle Demande de Devis',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 16,
                    ),
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.rouge.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.rouge,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  const Text(
                    'Client demandeur *',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_customers.isEmpty)
                    const Text(
                      'Chargement des clients…',
                      style: TextStyle(fontSize: 12, color: AppColors.gris),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.bord),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<Customer>(
                          value: _selectedCustomer,
                          isExpanded: true,
                          items: _customers
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    '${c.name} (${c.code})',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _selectedCustomer = v),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  const Text(
                    'Objet / Prestation demandée *',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Ex: Impression 5000 Dépliants 3 volets',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Détails techniques & spécifications',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Grammage, dimensions, finitions souhaitées…',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Montant indicatif ou budget estimé (FCFA)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      hintText: '0',
                      suffixText: 'FCFA',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Transmettre à la Compta'),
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
}
