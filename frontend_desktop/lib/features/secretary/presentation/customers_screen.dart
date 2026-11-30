import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../models/customer.dart';
import '../../shared/pagination_controls.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  static const _pageSize = 6;
  static const _customerTypes = <(String, String)>[
    ('all', 'Tous'),
    ('entreprise', 'Entreprises'),
    ('ong', 'ONG'),
    ('institution', 'Institutions'),
    ('pme', 'PME'),
    ('particulier', 'Particuliers'),
  ];

  List<Customer> _customers = [];
  List<Customer> _filtered = [];
  Customer? _selectedCustomer;
  bool _loading = true;
  String? _error;
  String _customerType = 'all';
  int _page = 1;
  int _lastPage = 1;
  int _totalCustomers = 0;
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final requestedPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '$requestedPage',
        'per_page': '$_pageSize',
        if (_customerType != 'all') 'customer_type': _customerType,
        if (_searchCtrl.text.trim().isNotEmpty)
          'search': _searchCtrl.text.trim(),
      };
      final res = await ApiClient().get(
        '${ApiEndpoints.secretaryCustomers}?${Uri(queryParameters: query).query}',
      );
      final pageData = res['customers'];
      final list = ApiClient.extractList(res, 'customers');
      if (!mounted) return;
      setState(() {
        _customers = list
            .map((c) => Customer.fromJson(c as Map<String, dynamic>))
            .toList();
        _filtered = List.from(_customers);
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? requestedPage
            : requestedPage;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _totalCustomers = pageData is Map
            ? int.tryParse('${pageData['total']}') ?? _customers.length
            : _customers.length;
        _selectedCustomer = _customers
            .where((customer) => customer.id == _selectedCustomer?.id)
            .firstOrNull;
        _selectedCustomer ??= _customers.firstOrNull;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openCreateOrEditDialog([Customer? customer]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _CustomerFormDialog(customer: customer),
    );
    if (result == true) _load(page: 1);
  }

  Future<void> _confirmDelete(Customer c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Désactiver ce client ?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Voulez-vous désactiver la fiche de "${c.name}" ? Il ne sera plus proposé au guichet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.rouge),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ApiClient().delete(ApiEndpoints.secretaryCustomer(c.id));
        if (_selectedCustomer?.id == c.id) _selectedCustomer = null;
        _load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur: $e'),
              backgroundColor: AppColors.rouge,
            ),
          );
      }
    }
  }

  Future<void> _exportCsv() async {
    final location = await getSaveLocation(
      suggestedName: 'clients.csv',
      confirmButtonText: 'Enregistrer',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Fichier CSV', extensions: ['csv']),
      ],
    );
    if (location == null) return;

    try {
      final rows = <List<String>>[
        ['Code', 'Nom', 'Téléphone', 'Email', 'N° IFU'],
        ..._filtered.map(
          (customer) => [
            customer.code,
            customer.name,
            customer.phone ?? '',
            customer.email ?? '',
            customer.ifuNumber ?? '',
          ],
        ),
      ];
      String escapeCell(String value) => '"${value.replaceAll('"', '""')}"';
      final csv = rows.map((row) => row.map(escapeCell).join(';')).join('\r\n');
      await File(location.path)
          .writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_filtered.length} client(s) exporté(s) en CSV.'),
          backgroundColor: AppColors.vert,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Échec de l’export CSV : $e'),
          backgroundColor: AppColors.rouge,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFE9EAEC),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Text(
                'Clients & fournisseurs',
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
                onPressed: _selectedCustomer == null
                    ? null
                    : () => _openCreateOrEditDialog(_selectedCustomer),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Modifier'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: _selectedCustomer == null
                    ? null
                    : () => _confirmDelete(_selectedCustomer!),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Désactiver'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: _exportCsv,
                icon: const Icon(Icons.file_download_outlined, size: 16),
                label: const Text('Exporter'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => _openCreateOrEditDialog(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Ajouter'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 220,
                height: 34,
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _load(page: 1),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher clients et fournisseurs',
                    prefixIcon: Icon(Icons.search, size: 17),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF4F5F6),
            border: Border(bottom: BorderSide(color: AppColors.bord)),
          ),
          child: Row(
            children: [
              const Icon(Icons.filter_list, size: 17, color: AppColors.gris),
              const SizedBox(width: 8),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: _customerTypes.map((type) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(type.$2),
                        selected: _customerType == type.$1,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _customerType = type.$1);
                          _load(page: 1);
                        },
                      ),
                    );
                  }).toList(),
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
                      flex: 7,
                      child: _filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'Aucun client enregistré.',
                                style: TextStyle(color: AppColors.gris),
                              ),
                            )
                          : Column(
                              children: [
                                Container(
                                  height: 34,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFDCDDDF),
                                    border: Border(
                                      bottom: BorderSide(color: AppColors.bord),
                                    ),
                                  ),
                                  child: const Row(
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: _CustomerColumnHeader('Code'),
                                      ),
                                      Expanded(
                                        flex: 4,
                                        child: _CustomerColumnHeader('Nom'),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: _CustomerColumnHeader(
                                          'Téléphone',
                                        ),
                                      ),
                                      Expanded(
                                        flex: 4,
                                        child: _CustomerColumnHeader('Email'),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: _CustomerColumnHeader('N° IFU'),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: ListView.builder(
                                    itemCount: _filtered.length,
                                    itemBuilder: (context, index) {
                                      final customer = _filtered[index];
                                      final selected =
                                          _selectedCustomer?.id == customer.id;
                                      return InkWell(
                                        onTap: () => setState(
                                          () => _selectedCustomer = customer,
                                        ),
                                        onDoubleTap: () =>
                                            _openCreateOrEditDialog(customer),
                                        child: Container(
                                          height: 36,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? const Color(0xFFDCEAF7)
                                                : AppColors.blanc,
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
                                                  customer.code,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 4,
                                                child: Text(
                                                  customer.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 3,
                                                child: Text(
                                                  customer.phone ?? '',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 4,
                                                child: Text(
                                                  customer.email ?? '',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                flex: 2,
                                                child: Text(
                                                  customer.ifuNumber ?? '',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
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
                                  totalItems: _totalCustomers,
                                  pageSize: _pageSize,
                                  itemCount: _filtered.length,
                                  onPageChanged: (page) => _load(page: page),
                                ),
                              ],
                            ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(flex: 4, child: _buildCustomerDetails()),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildCustomerDetails() {
    final customer = _selectedCustomer;
    if (customer == null) {
      return const Center(
        child: Text('Sélectionnez un client pour afficher sa fiche.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.centerLeft,
          color: const Color(0xFFF4F5F6),
          child: Text(
            customer.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _customerDetail('Code', customer.code),
              _customerDetail(
                'Type',
                _customerTypeLabel(customer.customerType),
              ),
              _customerDetail('Téléphone', customer.phone ?? '—'),
              _customerDetail('E-mail', customer.email ?? '—'),
              _customerDetail('N° IFU', customer.ifuNumber ?? '—'),
              _customerDetail('Adresse', _customerAddress(customer)),
              if (customer.notes?.isNotEmpty == true)
                _customerDetail('Notes', customer.notes!),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openCreateOrEditDialog(customer),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Modifier'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _confirmDelete(customer),
                  icon: const Icon(Icons.block_outlined, size: 16),
                  label: const Text('Désactiver'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _customerDetail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.gris),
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

  String _customerTypeLabel(String? type) => switch (type) {
    'entreprise' => 'Entreprise',
    'ong' => 'ONG',
    'institution' => 'Institution',
    'pme' => 'PME',
    'particulier' => 'Particulier',
    _ => type ?? '—',
  };

  String _customerAddress(Customer customer) {
    final address = [
      customer.address,
      customer.city,
    ].where((part) => part != null && part.isNotEmpty).join(', ');
    return address.isEmpty ? '—' : address;
  }
}

class _CustomerColumnHeader extends StatelessWidget {
  final String label;

  const _CustomerColumnHeader(this.label);

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
  );
}

class _CustomerFormDialog extends StatefulWidget {
  final Customer? customer;
  const _CustomerFormDialog({this.customer});

  @override
  State<_CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _ifuCtrl = TextEditingController();
  String _customerType = 'entreprise';
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.customer != null) {
      _nameCtrl.text = widget.customer!.name;
      _phoneCtrl.text = widget.customer!.phone ?? '';
      _emailCtrl.text = widget.customer!.email ?? '';
      _ifuCtrl.text = widget.customer!.ifuNumber ?? '';
      _customerType = widget.customer!.customerType ?? 'entreprise';
    }
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Le nom du client est obligatoire.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final body = {
        'name': _nameCtrl.text.trim(),
        'customer_type': _customerType,
        'phone': _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
        'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        'ifu_number': _ifuCtrl.text.trim().isEmpty
            ? null
            : _ifuCtrl.text.trim(),
      };

      if (widget.customer == null) {
        await ApiClient().post(ApiEndpoints.secretaryCustomers, body);
      } else {
        await ApiClient().put(
          ApiEndpoints.secretaryCustomer(widget.customer!.id),
          body,
        );
      }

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
    final isEdit = widget.customer != null;
    return Dialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                color: AppColors.bleu,
                borderRadius: BorderRadius.zero,
              ),
              child: Row(
                children: [
                  Icon(
                    isEdit ? Icons.edit_rounded : Icons.person_add_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isEdit ? 'Modifier la fiche client' : 'Nouveau Client',
                    style: const TextStyle(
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
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.rouge.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.rouge.withOpacity(0.3),
                        ),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.rouge,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const Text(
                    'Raison Sociale / Nom complet *',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Ex: Entreprise Bénin SARL',
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _customerType,
                    decoration: const InputDecoration(
                      labelText: 'Type de client',
                    ),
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
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _customerType = value);
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Téléphone',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _phoneCtrl,
                    decoration: const InputDecoration(
                      hintText: '+229 01 23 45 67',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Adresse Email',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _emailCtrl,
                    decoration: const InputDecoration(
                      hintText: 'contact@client.bj',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Numéro IFU (Identifiant Fiscal)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.bleu,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _ifuCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Numéro IFU légal',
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
                          : Text(isEdit ? 'Mettre à jour' : 'Enregistrer'),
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
