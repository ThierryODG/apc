import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/constants/api_endpoints.dart';

const _adminPaymentOptions = [
  _AdminPaymentOption(
    key: 'cash',
    label: 'Espèces',
    description: 'Paiement en espèces au guichet.',
    icon: LucideIcons.banknote,
  ),
  _AdminPaymentOption(
    key: 'mobile_money',
    label: 'Mobile Money',
    description: 'Orange Money, Moov Money et services similaires.',
    icon: LucideIcons.smartphone,
  ),
  _AdminPaymentOption(
    key: 'card',
    label: 'Carte bancaire',
    description: 'Paiement par carte bancaire.',
    icon: LucideIcons.creditCard,
  ),
  _AdminPaymentOption(
    key: 'bank_transfer',
    label: 'Virement bancaire',
    description: 'Paiement par virement bancaire.',
    icon: LucideIcons.landmark,
  ),
  _AdminPaymentOption(
    key: 'check',
    label: 'Chèque',
    description: 'Paiement par chèque.',
    icon: LucideIcons.receiptText,
  ),
  _AdminPaymentOption(
    key: 'credit',
    label: 'Crédit client',
    description: 'Paiement différé ou compte client.',
    icon: LucideIcons.fileText,
  ),
];

class CompanySettingsScreen extends StatefulWidget {
  const CompanySettingsScreen({super.key});
  @override
  State<CompanySettingsScreen> createState() => _CompanySettingsScreenState();
}

class _CompanySettingsScreenState extends State<CompanySettingsScreen> {
  final _nameCtrl = TextEditingController();
  final _legalFormCtrl = TextEditingController();
  final _ifuCtrl = TextEditingController();
  final _rccmCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _phonePrimaryCtrl = TextEditingController();
  final _phoneSecondaryCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController(text: 'FCFA');
  final _receiptHeaderCtrl = TextEditingController();
  final _receiptFooterCtrl = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _savingPaymentMethods = false;
  String? _error;
  String? _success;
  String? _paymentMethodsError;
  Map<String, bool> _paymentMethods = {
    'cash': false,
    'mobile_money': true,
    'card': true,
    'bank_transfer': true,
    'check': true,
    'credit': true,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final responses = await Future.wait([
        ApiClient().get(ApiEndpoints.adminCompany),
        ApiClient().get(ApiEndpoints.adminPaymentMethods),
      ]);
      final res = responses[0];
      final rawMethods = responses[1]['payment_methods'];
      final methods = Map<String, bool>.from(_paymentMethods);
      if (rawMethods is Map) {
        for (final entry in rawMethods.entries) {
          methods[entry.key.toString()] = entry.value == true;
        }
      }
      final c = res['company'] ?? res;
      setState(() {
        _paymentMethods = methods;
        _nameCtrl.text = c['name'] ?? '';
        _legalFormCtrl.text = c['legal_form'] ?? '';
        _ifuCtrl.text = c['ifu_number'] ?? '';
        _rccmCtrl.text = c['rccm_number'] ?? '';
        _addressCtrl.text = c['address'] ?? '';
        _cityCtrl.text = c['city'] ?? '';
        _phonePrimaryCtrl.text = c['phone_primary'] ?? '';
        _phoneSecondaryCtrl.text = c['phone_secondary'] ?? '';
        _emailCtrl.text = c['email'] ?? '';
        _currencyCtrl.text = c['currency'] ?? 'FCFA';
        _receiptHeaderCtrl.text = c['receipt_header'] ?? '';
        _receiptFooterCtrl.text = c['receipt_footer'] ?? '';
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _setPaymentMethod(String method, bool enabled) async {
    final previous = Map<String, bool>.from(_paymentMethods);
    final updated = Map<String, bool>.from(_paymentMethods)..[method] = enabled;
    setState(() {
      _paymentMethods = updated;
      _savingPaymentMethods = true;
      _paymentMethodsError = null;
    });

    try {
      final response = await ApiClient().put(ApiEndpoints.adminPaymentMethods, {
        'payment_methods': updated,
      });
      final rawMethods = response['payment_methods'];
      if (rawMethods is! Map) {
        throw const FormatException(
          'Réponse de configuration des paiements invalide.',
        );
      }
      final saved = Map<String, bool>.from(_paymentMethods);
      for (final entry in rawMethods.entries) {
        saved[entry.key.toString()] = entry.value == true;
      }
      if (mounted) {
        setState(() => _paymentMethods = saved);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _paymentMethods = previous;
          _paymentMethodsError = error.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _savingPaymentMethods = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });
    try {
      await ApiClient().put(ApiEndpoints.adminCompany, {
        'name': _nameCtrl.text.trim(),
        'legal_form': _legalFormCtrl.text.trim(),
        'ifu_number': _ifuCtrl.text.trim(),
        'rccm_number': _rccmCtrl.text.trim(),
        'phone_primary': _phonePrimaryCtrl.text.trim(),
        'phone_secondary': _phoneSecondaryCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'currency': _currencyCtrl.text.trim(),
        'receipt_header': _receiptHeaderCtrl.text.trim(),
        'receipt_footer': _receiptFooterCtrl.text.trim(),
      });
      setState(() {
        _success = 'Informations de l\'entreprise enregistrées avec succès.';
        _saving = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ScreenHeader(
          title: 'Fiche Entreprise & Identifiants Légaux',
          icon: Icons.business_rounded,
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_error != null)
                            _AlertBanner(
                              message: _error!,
                              color: AppColors.rouge,
                            ),
                          if (_success != null)
                            _AlertBanner(
                              message: _success!,
                              color: AppColors.vert,
                            ),

                          // Aperçu du logo de l'entreprise
                          Container(
                            padding: const EdgeInsets.all(16),
                            margin: const EdgeInsets.only(bottom: 24),
                            decoration: BoxDecoration(
                              color: AppColors.blanc,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.bord),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.asset(
                                    'assets/brand/logo.png',
                                    height: 52,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.business,
                                      size: 40,
                                      color: AppColors.bleu,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Logo officiel de l\'entreprise',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.bleu,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Ce logo est automatiquement affiché sur la barre latérale, les reçus et les devis.',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.gris,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          _SectionTitle('IDENTITÉ JURIDIQUE ET FISCALE'),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel(
                                      'Raison sociale / Nom complet *',
                                    ),
                                    _Input(
                                      controller: _nameCtrl,
                                      hint: 'Africa Print Communication',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Forme juridique'),
                                    _Input(
                                      controller: _legalFormCtrl,
                                      hint:
                                          'SARL, SA, entreprise individuelle…',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Numéro IFU'),
                                    _Input(
                                      controller: _ifuCtrl,
                                      hint: 'Identifiant Fiscal Unique',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Numéro RCCM'),
                                    _Input(
                                      controller: _rccmCtrl,
                                      hint: 'Registre du Commerce',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Adresse'),
                                    _Input(
                                      controller: _addressCtrl,
                                      hint: 'Rue, quartier, repère',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Ville'),
                                    _Input(
                                      controller: _cityCtrl,
                                      hint: 'Ville',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Devise'),
                                    _Input(
                                      controller: _currencyCtrl,
                                      hint: 'FCFA',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          _SectionTitle('CONTACTS TÉLÉPHONIQUES'),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _Input(
                                  controller: _phonePrimaryCtrl,
                                  hint: 'Téléphone principal',
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _Input(
                                  controller: _phoneSecondaryCtrl,
                                  hint: 'Téléphone secondaire',
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 20),

                          _SectionTitle('ADRESSE E-MAIL'),
                          const SizedBox(height: 8),
                          _Input(
                            controller: _emailCtrl,
                            hint: 'contact@africaprint.com',
                          ),

                          const SizedBox(height: 24),
                          _paymentMethodsPanel(),

                          const SizedBox(height: 24),

                          _SectionTitle('PIED DE PAGE DES REÇUS & FACTURES'),
                          const SizedBox(height: 10),
                          const _FieldLabel('En-tête imprimé (facultatif)'),
                          _Input(
                            controller: _receiptHeaderCtrl,
                            hint: 'Texte affiché en haut des reçus',
                            maxLines: 2,
                          ),
                          const SizedBox(height: 10),
                          const _FieldLabel(
                            'Mention légale & remerciements imprimés',
                          ),
                          _Input(
                            controller: _receiptFooterCtrl,
                            hint: 'Ex: Les marchandises vendues ne sont ni reprises ni échangées. Merci pour votre confiance !',
                            maxLines: 3,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Ce texte apparaît tout en bas de chaque ticket de caisse et reçu imprimé.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.gris,
                            ),
                          ),
                          const SizedBox(height: 28),

                          // Bouton Enregistrer unique en bas de formulaire
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.check_circle_rounded,
                                      size: 18,
                                    ),
                              label: const Text(
                                'ENREGISTRER LA FICHE ENTREPRISE',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.bleu,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _paymentMethodsPanel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.blanc,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.bord),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionTitle('MODES DE PAIEMENT ACCEPTÉS'),
          const SizedBox(height: 4),
          const Text(
            'Seuls les modes activés seront proposés et acceptés à la caisse.',
            style: TextStyle(fontSize: 11, color: AppColors.gris),
          ),
          const SizedBox(height: 8),
          if (_paymentMethodsError != null)
            _AlertBanner(
              message: _paymentMethodsError!,
              color: AppColors.rouge,
            ),
          ..._adminPaymentOptions.map(
            (option) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(option.icon, size: 19, color: AppColors.bleu),
              title: Text(
                option.label,
                style: const TextStyle(
                  color: AppColors.texte,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Text(
                option.description,
                style: const TextStyle(fontSize: 10, color: AppColors.gris),
              ),
              value: _paymentMethods[option.key] ?? false,
              activeTrackColor: AppColors.bleu,
              onChanged: _savingPaymentMethods
                  ? null
                  : (enabled) => _setPaymentMethod(option.key, enabled),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminPaymentOption {
  final String key;
  final String label;
  final String description;
  final IconData icon;

  const _AdminPaymentOption({
    required this.key,
    required this.label,
    required this.description,
    required this.icon,
  });
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.5,
      color: AppColors.bleu,
    ),
  );
}

class _AlertBanner extends StatelessWidget {
  final String message;
  final Color color;
  const _AlertBanner({required this.message, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withOpacity(0.3)),
    ),
    child: Text(
      message,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

class _ScreenHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _ScreenHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
    decoration: const BoxDecoration(
      color: AppColors.blanc,
      border: Border(bottom: BorderSide(color: AppColors.bord)),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.bleu.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: AppColors.bleu),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: AppColors.bleu,
          ),
        ),
      ],
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  final String label;
  const _FieldLabel(this.label);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: AppColors.bleu,
      ),
    ),
  );
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;

  const _Input({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLines: maxLines,
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.gris, fontSize: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.bord),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: AppColors.bord),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      isDense: true,
    ),
    style: const TextStyle(fontSize: 13),
  );
}
