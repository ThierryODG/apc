import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:printing/printing.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/local_file_transfer_service.dart';
import '../../../core/state/app_preferences.dart';
import '../../../core/state/auth_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _headerController = TextEditingController();
  final _footerController = TextEditingController();
  final _settingsPasswordController = TextEditingController();
  List<Printer> _printers = [];
  String? _printerUrl;
  String? _logoPath;
  String _paperSize = '80mm';
  int _copies = 1;
  double _logoWidthMm = 30;
  bool _autoPrint = false;
  bool _customHeaderEnabled = false;
  bool _customFooterEnabled = false;
  bool _loading = true;
  bool _saving = false;
  String? _printerError;
  ThemeMode _themeMode = ThemeMode.light;
  bool _calculatorEnabled = true;
  bool _localCommunicationsEnabled = true;
  String _selectedCategory = 'appearance';
  final _transferNameController = TextEditingController(text: 'Poste APC');
  String? _transferDirectory;
  String? _transferPairingCode;
  bool _receiverEnabled = false;
  bool _savingTransferSettings = false;
  bool _databaseBusy = false;
  bool _settingsPasswordConfigured = false;
  bool _savingSettingsPassword = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final transfers = LocalFileTransferService.instance;
    final preferences = await AppPreferences.loadPrintPreferences();
    var settingsPasswordConfigured = false;
    if (AuthState().isAdmin) {
      try {
        final response = await ApiClient().get(
          ApiEndpoints.adminSettingsAccessPassword,
        );
        settingsPasswordConfigured = response['configured'] == true;
      } catch (error) {
        if (mounted) {
          _showMessage(
            'Impossible de charger la sécurité des paramètres : $error',
          );
        }
      }
    }
    String? pairingCode;
    if (transfers.receiverEnabled) {
      try {
        pairingCode = await transfers.receiverPairingCode();
      } catch (error) {
        if (mounted) {
          _showMessage('Impossible de charger le code d’appairage : $error');
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _printerUrl = preferences.printerUrl;
      _paperSize = preferences.paperSize;
      _copies = preferences.copies.clamp(1, 5).toInt();
      _headerController.text = preferences.headerText ?? '';
      _footerController.text = preferences.footerText ?? '';
      _customHeaderEnabled = preferences.headerText != null;
      _customFooterEnabled = preferences.footerText != null;
      _logoPath = preferences.logoPath;
      _logoWidthMm = preferences.logoWidthMm.clamp(16, 80).toDouble();
      _autoPrint = preferences.autoPrint;
      _themeMode = AppPreferences.themeMode.value;
      _calculatorEnabled = AppPreferences.calculatorEnabled.value;
      _localCommunicationsEnabled =
          AppPreferences.localCommunicationsEnabled.value;
      _receiverEnabled = transfers.receiverEnabled;
      _transferDirectory = transfers.receiverDirectory;
      _transferNameController.text = transfers.deviceName;
      _transferPairingCode = pairingCode;
      _settingsPasswordConfigured = settingsPasswordConfigured;
      _loading = false;
    });

    try {
      final printers = await Printing.listPrinters();
      if (!mounted) return;
      setState(() {
        _printers = printers;
        _printerError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _printerError = 'Impossible de charger les imprimantes : $error';
      });
    }
  }

  Future<void> _refreshPrinters() async {
    try {
      final printers = await Printing.listPrinters();
      if (!mounted) return;
      setState(() {
        _printers = printers;
        _printerError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _printerError = 'Impossible de charger les imprimantes : $error';
      });
    }
  }

  Future<void> _setTheme(ThemeMode mode) async {
    try {
      await AppPreferences.setThemeMode(mode);
      if (mounted) setState(() => _themeMode = mode);
    } catch (error) {
      if (mounted) _showMessage('Impossible d’enregistrer le thème : $error');
    }
  }

  Future<void> _setCalculatorEnabled(bool enabled) async {
    try {
      await AppPreferences.setCalculatorEnabled(enabled);
      if (mounted) setState(() => _calculatorEnabled = enabled);
    } catch (error) {
      if (mounted) _showMessage('Impossible d’enregistrer le réglage : $error');
    }
  }

  Future<void> _setLocalCommunicationsEnabled(bool enabled) async {
    try {
      await AppPreferences.setLocalCommunicationsEnabled(enabled);
      if (mounted) setState(() => _localCommunicationsEnabled = enabled);
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible d’enregistrer le réglage : $error');
      }
    }
  }

  Future<void> _savePrintSettings() async {
    setState(() => _saving = true);
    try {
      await AppPreferences.savePrintPreferences(
        PrintPreferences(
          printerUrl: _printerUrl,
          paperSize: _paperSize,
          copies: _copies,
          autoPrint: _autoPrint,
          headerText: _customHeaderEnabled
              ? _headerController.text.trim()
              : null,
          footerText: _customFooterEnabled
              ? _footerController.text.trim()
              : null,
          logoPath: _logoPath,
          logoWidthMm: _logoWidthMm,
        ),
      );
      if (mounted) _showMessage('Préférences d’impression enregistrées.');
    } catch (error) {
      if (mounted) _showMessage('Impossible d’enregistrer : $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveSettingsAccessPassword({bool disable = false}) async {
    if (!AuthState().isAdmin || _savingSettingsPassword) return;
    final password = disable ? '' : _settingsPasswordController.text.trim();
    if (password.isNotEmpty && password.length < 8) {
      _showMessage('Le mot de passe doit contenir au moins 8 caractères.');
      return;
    }
    setState(() => _savingSettingsPassword = true);
    try {
      final response = await ApiClient().put(
        ApiEndpoints.adminSettingsAccessPassword,
        {'password': password.isEmpty ? null : password},
      );
      if (!mounted) return;
      setState(() {
        _settingsPasswordConfigured = response['configured'] == true;
        _settingsPasswordController.clear();
        _savingSettingsPassword = false;
      });
      _showMessage('${response['message'] ?? 'Sécurité mise à jour.'}');
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingSettingsPassword = false);
      _showMessage('Impossible d’enregistrer le mot de passe : $error');
    }
  }

  Future<void> _pickLogo() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Image', extensions: ['png', 'jpg', 'jpeg']),
        ],
      );
      if (file == null || !mounted) return;
      setState(() => _logoPath = file.path);
    } catch (error) {
      if (mounted) _showMessage('Impossible de sélectionner le logo : $error');
    }
  }

  Future<void> _pickTransferDirectory() async {
    try {
      final directory = await getDirectoryPath();
      if (directory != null && mounted) {
        setState(() => _transferDirectory = directory);
      }
    } catch (error) {
      if (mounted) _showMessage('Impossible de choisir le dossier : $error');
    }
  }

  Future<void> _saveTransferSettings() async {
    setState(() => _savingTransferSettings = true);
    try {
      final transfers = LocalFileTransferService.instance;
      await transfers.initialize();
      await transfers.configureReceiver(
        enabled: _receiverEnabled,
        directory: _transferDirectory ?? '',
        name: _transferNameController.text,
      );
      if (_receiverEnabled) {
        _transferPairingCode = await transfers.receiverPairingCode();
      } else {
        _transferPairingCode = null;
      }
      if (mounted) _showMessage('Réception locale enregistrée.');
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible d’enregistrer la réception : $error');
      }
    } finally {
      if (mounted) setState(() => _savingTransferSettings = false);
    }
  }

  Future<void> _rotateTransferPairingCode() async {
    try {
      final code = await LocalFileTransferService.instance
          .rotateReceiverPairingCode();
      if (mounted) setState(() => _transferPairingCode = code);
    } catch (error) {
      if (mounted) _showMessage('Impossible de renouveler le code : $error');
    }
  }

  Future<void> _copyTransferPairingCode() async {
    final code = _transferPairingCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) _showMessage('Code d’appairage copié.');
  }

  String get _databaseBackupDirectoryPath {
    final home =
        Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        Directory.current.path;
    return '$home\\Documents\\APC\\Sauvegardes';
  }

  Future<Directory> _databaseBackupDirectory() async {
    final directory = Directory(_databaseBackupDirectoryPath);
    await directory.create(recursive: true);
    return directory;
  }

  Future<void> _backupDatabase() async {
    if (!AuthState().isAdmin || _databaseBusy) return;
    setState(() => _databaseBusy = true);
    try {
      final bytes = await ApiClient().getBytes(
        ApiEndpoints.adminDatabaseBackup,
      );
      final directory = await _databaseBackupDirectory();
      final now = DateTime.now();
      final timestamp =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-'
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final file = File('${directory.path}\\apc-database-$timestamp.apcdb');
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        _showMessage('Sauvegarde enregistrée : ${file.path}');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible de sauvegarder la base : $error');
      }
    } finally {
      if (mounted) setState(() => _databaseBusy = false);
    }
  }

  Future<void> _restoreDatabase() async {
    if (!AuthState().isAdmin || _databaseBusy) return;
    setState(() => _databaseBusy = true);
    try {
      final directory = await _databaseBackupDirectory();
      final file = await openFile(
        initialDirectory: directory.path,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Sauvegarde APC', extensions: ['apcdb']),
        ],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final preview = await ApiClient().postFile(
        ApiEndpoints.adminDatabaseRestorePreview,
        bytes,
        file.name,
      );
      final summary = _asMap(preview['summary']);
      final rowsToAdd = int.tryParse('${summary['rows_to_add']}') ?? 0;
      final alreadyPresent = int.tryParse('${summary['already_present']}') ?? 0;
      final conflicts = int.tryParse('${summary['conflicts']}') ?? 0;
      final previewToken = preview['preview_token']?.toString();
      if (previewToken == null || previewToken.isEmpty) {
        throw StateError(
          'Le serveur n’a pas préparé l’aperçu de restauration.',
        );
      }

      if (!mounted) return;
      if (rowsToAdd == 0) {
        _showMessage(
          'Aucune nouvelle donnée à ajouter. '
          '$alreadyPresent élément(s) existent déjà et $conflicts conflit(s) '
          'seront conservés côté serveur.',
        );
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Confirmer la restauration'),
          content: Text(
            '$rowsToAdd nouvel(le)(s) enregistrement(s) seront ajouté(s). '
            '$alreadyPresent existent déjà et seront conservés. '
            '$conflicts conflit(s) seront ignorés au profit des données du serveur.\n\n'
            'Aucune donnée existante ne sera remplacée ou supprimée.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Ajouter les nouvelles données'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;

      final result = await ApiClient().postFile(
        ApiEndpoints.adminDatabaseRestore,
        bytes,
        file.name,
        fields: {'preview_token': previewToken},
      );
      final inserted = int.tryParse('${result['inserted']}') ?? 0;
      final skipped = int.tryParse('${result['skipped']}') ?? 0;
      if (mounted) {
        _showMessage(
          'Restauration terminée : $inserted ajout(s), $skipped élément(s) conservé(s).',
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible de restaurer la base : $error');
      }
    } finally {
      if (mounted) setState(() => _databaseBusy = false);
    }
  }

  Future<void> _openDatabaseBackupDirectory() async {
    try {
      final directory = await _databaseBackupDirectory();
      final executable = Platform.isWindows
          ? 'explorer.exe'
          : Platform.isMacOS
          ? 'open'
          : 'xdg-open';
      await Process.start(executable, [
        directory.path,
      ], mode: ProcessStartMode.detached);
    } catch (error) {
      if (mounted) {
        _showMessage('Impossible d’ouvrir le dossier de sauvegarde : $error');
      }
    }
  }

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};

  Widget _licenseField(String label) => SizedBox(
    width: 240,
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      child: const Text('Non configuré'),
    ),
  );

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _headerController.dispose();
    _footerController.dispose();
    _settingsPasswordController.dispose();
    _transferNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final border = theme.dividerColor;
    final printerSelectionIsValid =
        _printerUrl == null ||
        _printers.any((printer) => printer.url == _printerUrl);

    return Column(
      children: [
        Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: border)),
          ),
          alignment: Alignment.centerLeft,
          child: Text(
            'Paramètres de l’application',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Row(
                  children: [
                    SizedBox(width: 245, child: _categoryNavigation(theme)),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1250),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_selectedCategory == 'appearance')
                                  _section(
                                    title: 'APPARENCE',
                                    subtitle: 'Choisissez le thème utilisé dans toute l’application.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SegmentedButton<ThemeMode>(
                                          segments: const [
                                            ButtonSegment(
                                              value: ThemeMode.light,
                                              icon: Icon(
                                                Icons.light_mode_outlined,
                                              ),
                                              label: Text('Clair'),
                                            ),
                                            ButtonSegment(
                                              value: ThemeMode.dark,
                                              icon: Icon(
                                                Icons.dark_mode_outlined,
                                              ),
                                              label: Text('Sombre'),
                                            ),
                                          ],
                                          selected: {_themeMode},
                                          onSelectionChanged: (selection) =>
                                              _setTheme(selection.first),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (_selectedCategory == 'tools')
                                  _section(
                                    title: 'OUTILS DE L’APPLICATION',
                                    subtitle: 'Activez les raccourcis locaux utiles à votre poste.',
                                    child: Platform.isWindows
                                        ? Material(
                                            color: theme.colorScheme.surface,
                                            child: Column(
                                              children: [
                                                SwitchListTile(
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  title: const Text(
                                                    'Afficher le bouton Calculatrice',
                                                  ),
                                                  subtitle: const Text(
                                                    'Ouvre la calculatrice Windows depuis la barre d’outils.',
                                                  ),
                                                  value: _calculatorEnabled,
                                                  onChanged:
                                                      _setCalculatorEnabled,
                                                ),
                                                const Divider(height: 1),
                                                SwitchListTile(
                                                  contentPadding:
                                                      EdgeInsets.zero,
                                                  title: const Text(
                                                    'Activer la communication locale',
                                                  ),
                                                  subtitle: const Text(
                                                    'Affiche le bouton de conversation et connecte ce poste au réseau local.',
                                                  ),
                                                  value:
                                                      _localCommunicationsEnabled,
                                                  onChanged:
                                                      _setLocalCommunicationsEnabled,
                                                ),
                                              ],
                                            ),
                                          )
                                        : const Text(
                                            'Aucun outil supplémentaire n’est disponible sur cette plateforme.',
                                          ),
                                  ),
                                if (_selectedCategory == 'files')
                                  _section(
                                    title: 'RÉCEPTION DE FICHIERS',
                                    subtitle: 'Configurez ce poste comme destination locale des fichiers envoyés par le secrétariat.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SwitchListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: const Text(
                                            'Recevoir les fichiers sur ce poste',
                                          ),
                                          subtitle: const Text(
                                            'L’application doit rester ouverte pour recevoir les envois.',
                                          ),
                                          value: _receiverEnabled,
                                          onChanged: _savingTransferSettings
                                              ? null
                                              : (value) => setState(
                                                  () =>
                                                      _receiverEnabled = value,
                                                ),
                                        ),
                                        const SizedBox(height: 8),
                                        TextField(
                                          controller: _transferNameController,
                                          decoration: const InputDecoration(
                                            labelText: 'Nom de ce poste',
                                            hintText:
                                                'Ex. : Atelier grand format',
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: InputDecorator(
                                                decoration:
                                                    const InputDecoration(
                                                      labelText: 'Dossier de réception',
                                                      border:
                                                          OutlineInputBorder(),
                                                    ),
                                                child: Text(
                                                  _transferDirectory ??
                                                      'Aucun dossier choisi',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton.icon(
                                              onPressed: _pickTransferDirectory,
                                              icon: const Icon(
                                                Icons.folder_open_outlined,
                                              ),
                                              label: const Text('Parcourir'),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        if (_receiverEnabled &&
                                            _transferPairingCode != null) ...[
                                          InputDecorator(
                                            decoration: const InputDecoration(
                                              labelText: 'Code d’appairage (à saisir sur le poste émetteur)',
                                              border: OutlineInputBorder(),
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: SelectableText(
                                                    _transferPairingCode!,
                                                  ),
                                                ),
                                                IconButton(
                                                  tooltip: 'Copier le code',
                                                  onPressed:
                                                      _copyTransferPairingCode,
                                                  icon: const Icon(
                                                    Icons.copy_outlined,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: TextButton.icon(
                                              onPressed:
                                                  _rotateTransferPairingCode,
                                              icon: const Icon(
                                                Icons.refresh,
                                                size: 16,
                                              ),
                                              label: const Text(
                                                'Renouveler le code',
                                              ),
                                            ),
                                          ),
                                        ],
                                        ValueListenableBuilder<String?>(
                                          valueListenable:
                                              LocalFileTransferService
                                                  .instance
                                                  .status,
                                          builder: (context, status, _) =>
                                              status == null
                                              ? const SizedBox.shrink()
                                              : Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 8,
                                                      ),
                                                  child: Text(
                                                    status,
                                                    style: TextStyle(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                        const SizedBox(height: 12),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: FilledButton.icon(
                                            onPressed: _savingTransferSettings
                                                ? null
                                                : _saveTransferSettings,
                                            icon: _savingTransferSettings
                                                ? const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons.save_outlined,
                                                  ),
                                            label: const Text('Enregistrer'),
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Au premier démarrage du récepteur, autorisez l’application sur le réseau privé dans le Pare-feu Windows. Les réseaux Wi-Fi avec isolation des appareils ne permettent pas cette liaison.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (_selectedCategory == 'printing') ...[
                                  _section(
                                    title: 'IMPRESSION • IMPRIMANTE',
                                    subtitle: 'Sélectionnez le périphérique utilisé pour les tickets.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        if (_printerError != null) ...[
                                          _notice(_printerError!, theme),
                                          const SizedBox(height: 10),
                                        ],
                                        Row(
                                          children: [
                                            Expanded(
                                              child: DropdownButtonFormField<String>(
                                                initialValue:
                                                    printerSelectionIsValid
                                                    ? _printerUrl ?? ''
                                                    : '',
                                                decoration:
                                                    const InputDecoration(
                                                      labelText: 'Imprimante par défaut',
                                                    ),
                                                hint: Text(
                                                  _printers.isEmpty
                                                      ? 'Aucune imprimante détectée'
                                                      : 'Choisir une imprimante',
                                                ),
                                                items: [
                                                  const DropdownMenuItem<
                                                    String
                                                  >(
                                                    value: '',
                                                    child: Text(
                                                      'Choisir au moment d’imprimer',
                                                    ),
                                                  ),
                                                  ..._printers
                                                      .where(
                                                        (printer) =>
                                                            printer.isAvailable,
                                                      )
                                                      .map(
                                                        (
                                                          printer,
                                                        ) => DropdownMenuItem<String>(
                                                          value: printer.url,
                                                          child: Text(
                                                            '${printer.name}${printer.isDefault ? ' • Par défaut' : ''}',
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                          ),
                                                        ),
                                                      ),
                                                ],
                                                onChanged: (value) =>
                                                    setState(() {
                                                      _printerUrl =
                                                          value == null ||
                                                              value.isEmpty
                                                          ? null
                                                          : value;
                                                    }),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            IconButton(
                                              tooltip:
                                                  'Actualiser les imprimantes',
                                              onPressed: _refreshPrinters,
                                              icon: const Icon(Icons.refresh),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 14),
                                        Row(
                                          children: [
                                            Expanded(
                                              child:
                                                  DropdownButtonFormField<
                                                    String
                                                  >(
                                                    initialValue: _paperSize,
                                                    decoration:
                                                        const InputDecoration(
                                                          labelText: 'Format du ticket',
                                                        ),
                                                    items: const [
                                                      DropdownMenuItem(
                                                        value: '58mm',
                                                        child: Text(
                                                          'Thermique 58 mm',
                                                        ),
                                                      ),
                                                      DropdownMenuItem(
                                                        value: '80mm',
                                                        child: Text(
                                                          'Thermique 80 mm',
                                                        ),
                                                      ),
                                                      DropdownMenuItem(
                                                        value: 'a5',
                                                        child: Text('A5'),
                                                      ),
                                                      DropdownMenuItem(
                                                        value: 'a4',
                                                        child: Text('A4'),
                                                      ),
                                                    ],
                                                    onChanged: (value) {
                                                      if (value != null) {
                                                        setState(
                                                          () => _paperSize =
                                                              value,
                                                        );
                                                      }
                                                    },
                                                  ),
                                            ),
                                            const SizedBox(width: 14),
                                            SizedBox(
                                              width: 150,
                                              child:
                                                  DropdownButtonFormField<int>(
                                                    initialValue: _copies,
                                                    decoration:
                                                        const InputDecoration(
                                                          labelText: 'Copies',
                                                        ),
                                                    items: List.generate(
                                                      5,
                                                      (index) =>
                                                          DropdownMenuItem(
                                                            value: index + 1,
                                                            child: Text(
                                                              '${index + 1}',
                                                            ),
                                                          ),
                                                    ),
                                                    onChanged: (value) {
                                                      if (value != null) {
                                                        setState(
                                                          () => _copies = value,
                                                        );
                                                      }
                                                    },
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Material(
                                          color: theme.colorScheme.surface,
                                          child: SwitchListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Imprimer automatiquement après paiement',
                                            ),
                                            value: _autoPrint,
                                            onChanged: (value) => setState(
                                              () => _autoPrint = value,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  _section(
                                    title: 'PERSONNALISATION DU TICKET',
                                    subtitle: 'Adaptez l’en-tête, le pied de page et le logo du reçu sur ce poste.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Material(
                                          color: theme.colorScheme.surface,
                                          child: SwitchListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Personnaliser l’en-tête',
                                            ),
                                            subtitle: const Text(
                                              'Remplace l’en-tête défini dans la fiche de l’entreprise.',
                                            ),
                                            value: _customHeaderEnabled,
                                            onChanged: (value) => setState(
                                              () =>
                                                  _customHeaderEnabled = value,
                                            ),
                                          ),
                                        ),
                                        if (_customHeaderEnabled) ...[
                                          TextField(
                                            controller: _headerController,
                                            minLines: 1,
                                            maxLines: 3,
                                            decoration: const InputDecoration(
                                              labelText: 'En-tête du reçu',
                                              hintText: 'Ex. : slogan ou informations complémentaires',
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                        ],
                                        Material(
                                          color: theme.colorScheme.surface,
                                          child: SwitchListTile(
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Personnaliser le pied de page',
                                            ),
                                            subtitle: const Text(
                                              'Remplace le pied de page défini dans la fiche de l’entreprise.',
                                            ),
                                            value: _customFooterEnabled,
                                            onChanged: (value) => setState(
                                              () =>
                                                  _customFooterEnabled = value,
                                            ),
                                          ),
                                        ),
                                        if (_customFooterEnabled) ...[
                                          TextField(
                                            controller: _footerController,
                                            minLines: 2,
                                            maxLines: 4,
                                            decoration: const InputDecoration(
                                              labelText: 'Pied de page du reçu',
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                        ],
                                        Row(
                                          children: [
                                            Container(
                                              width: 120,
                                              height: 80,
                                              alignment: Alignment.center,
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              child:
                                                  _logoPath != null &&
                                                      File(_logoPath!)
                                                          .existsSync()
                                                  ? Image.file(
                                                      File(_logoPath!),
                                                      width: 110,
                                                      height: 70,
                                                      fit: BoxFit.contain,
                                                    )
                                                  : Text(
                                                      _logoPath == null
                                                          ? 'Aucun logo'
                                                          : 'Fichier introuvable',
                                                      style: TextStyle(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: [
                                                  OutlinedButton.icon(
                                                    onPressed: _pickLogo,
                                                    icon: const Icon(
                                                      Icons.image_outlined,
                                                    ),
                                                    label: Text(
                                                      _logoPath == null
                                                          ? 'Choisir un logo'
                                                          : 'Remplacer le logo',
                                                    ),
                                                  ),
                                                  if (_logoPath != null)
                                                    TextButton.icon(
                                                      onPressed: () => setState(
                                                        () => _logoPath = null,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.delete_outline,
                                                      ),
                                                      label: const Text(
                                                        'Retirer',
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Slider(
                                                min: 16,
                                                max: 80,
                                                divisions: 16,
                                                value: _logoWidthMm,
                                                label:
                                                    '${_logoWidthMm.round()} mm',
                                                onChanged: (value) => setState(
                                                  () => _logoWidthMm = value,
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 70,
                                              child: Text(
                                                '${_logoWidthMm.round()} mm',
                                                textAlign: TextAlign.end,
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: FilledButton.icon(
                                            onPressed: _saving
                                                ? null
                                                : _savePrintSettings,
                                            icon: _saving
                                                ? const SizedBox(
                                                    width: 16,
                                                    height: 16,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons.save_outlined,
                                                  ),
                                            label: const Text('Enregistrer'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (_selectedCategory == 'security' &&
                                    AuthState().isAdmin)
                                  _section(
                                    title: 'SÉCURITÉ DES PARAMÈTRES',
                                    subtitle: 'Un mot de passe protège les préférences pour tous les utilisateurs non administrateurs.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _settingsPasswordConfigured
                                              ? 'Protection activée. Saisissez une nouvelle valeur pour la modifier, ou utilisez le bouton ci-dessous pour la désactiver.'
                                              : 'La protection n’est pas encore activée. Définissez un mot de passe d’au moins 8 caractères.',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 14),
                                        SizedBox(
                                          width: 420,
                                          child: TextField(
                                            controller:
                                                _settingsPasswordController,
                                            obscureText: true,
                                            enabled: !_savingSettingsPassword,
                                            decoration: const InputDecoration(
                                              labelText: 'Nouveau mot de passe',
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        FilledButton.icon(
                                          onPressed: _savingSettingsPassword
                                              ? null
                                              : _saveSettingsAccessPassword,
                                          icon: _savingSettingsPassword
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : const Icon(Icons.save_outlined),
                                          label: Text(
                                            _settingsPasswordConfigured
                                                ? 'Mettre à jour la protection'
                                                : 'Activer la protection',
                                          ),
                                        ),
                                        if (_settingsPasswordConfigured) ...[
                                          const SizedBox(height: 8),
                                          OutlinedButton.icon(
                                            onPressed: _savingSettingsPassword
                                                ? null
                                                : () =>
                                                      _saveSettingsAccessPassword(
                                                        disable: true,
                                                      ),
                                            icon: const Icon(
                                              Icons.lock_open_outlined,
                                            ),
                                            label: const Text(
                                              'Désactiver le mot de passe',
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                if (_selectedCategory == 'database' &&
                                    AuthState().isAdmin)
                                  _section(
                                    title: 'BASE DE DONNÉES EN LIGNE',
                                    subtitle:
                                        'Serveur cible : ${ApiEndpoints.serverOrigin}. Les fichiers de sauvegarde sont chiffrés pour ce serveur.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'La restauration compare les enregistrements : ceux déjà présents ou en conflit restent inchangés. Aucune donnée en ligne ne sera supprimée.',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 16),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            FilledButton.icon(
                                              onPressed: _databaseBusy
                                                  ? null
                                                  : _backupDatabase,
                                              icon: _databaseBusy
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                          ),
                                                    )
                                                  : const Icon(
                                                      Icons.backup_outlined,
                                                    ),
                                              label: const Text(
                                                'Sauvegarder la base',
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: _databaseBusy
                                                  ? null
                                                  : _restoreDatabase,
                                              icon: const Icon(
                                                Icons.restore_outlined,
                                              ),
                                              label: const Text(
                                                'Restaurer une sauvegarde',
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed:
                                                  _openDatabaseBackupDirectory,
                                              icon: const Icon(
                                                Icons.folder_open_outlined,
                                              ),
                                              label: const Text(
                                                'Ouvrir l’emplacement',
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        SelectableText(
                                          'Dossier local : $_databaseBackupDirectoryPath',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (_selectedCategory == 'license' &&
                                    AuthState().isAdmin)
                                  _section(
                                    title: 'LICENCE',
                                    subtitle: 'Informations de licence — configuration à venir.',
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Wrap(
                                          spacing: 12,
                                          runSpacing: 12,
                                          children: [
                                            _licenseField('E-mail du Store'),
                                            _licenseField('Store ID'),
                                            _licenseField('Licence ID'),
                                            _licenseField('Clé d’activation'),
                                          ],
                                        ),
                                        const SizedBox(height: 18),
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: DataTable(
                                            columns: const [
                                              DataColumn(
                                                label: Text('Product ID'),
                                              ),
                                              DataColumn(label: Text('Nom')),
                                              DataColumn(
                                                label: Text('Licence'),
                                              ),
                                              DataColumn(label: Text('Type')),
                                              DataColumn(label: Text('Valide')),
                                              DataColumn(label: Text('Droits')),
                                            ],
                                            rows: const [
                                              DataRow(
                                                cells: [
                                                  DataCell(Text('—')),
                                                  DataCell(
                                                    Text(
                                                      'Aucune licence configurée',
                                                    ),
                                                  ),
                                                  DataCell(Text('—')),
                                                  DataCell(Text('—')),
                                                  DataCell(Text('—')),
                                                  DataCell(Text('—')),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (_selectedCategory == 'about')
                                  _section(
                                    title: 'À PROPOS',
                                    subtitle: 'Informations sur l’application.',
                                    child: const Text(
                                      'Cette section sera complétée ultérieurement.',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _categoryNavigation(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
            child: Text(
              'PRÉFÉRENCES LOCALES',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          _categoryTile(
            theme,
            id: 'appearance',
            label: 'Apparence',
            subtitle: 'Thème de l’application',
            icon: Icons.palette_outlined,
          ),
          const SizedBox(height: 6),
          _categoryTile(
            theme,
            id: 'printing',
            label: 'Impression',
            subtitle: 'Imprimante et ticket',
            icon: Icons.print_outlined,
          ),
          const SizedBox(height: 6),
          _categoryTile(
            theme,
            id: 'tools',
            label: 'Outils',
            subtitle: 'Calculatrice et accès rapides',
            icon: Icons.build_outlined,
          ),
          const SizedBox(height: 6),
          _categoryTile(
            theme,
            id: 'files',
            label: 'Fichiers',
            subtitle: 'Réception locale',
            icon: Icons.folder_open_outlined,
          ),
          if (AuthState().isAdmin) ...[
            const SizedBox(height: 6),
            _categoryTile(
              theme,
              id: 'security',
              label: 'Sécurité',
              subtitle: 'Accès aux paramètres',
              icon: Icons.lock_outline,
            ),
            const SizedBox(height: 6),
            _categoryTile(
              theme,
              id: 'database',
              label: 'Base de données',
              subtitle: 'Sauvegarde et restauration',
              icon: Icons.storage_outlined,
            ),
            const SizedBox(height: 6),
            _categoryTile(
              theme,
              id: 'license',
              label: 'Licence',
              subtitle: 'Informations de licence',
              icon: Icons.key_outlined,
            ),
          ],
          const SizedBox(height: 6),
          _categoryTile(
            theme,
            id: 'about',
            label: 'À propos',
            subtitle: 'Informations sur l’application',
            icon: Icons.info_outline,
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(
    ThemeData theme, {
    required String id,
    required String label,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _selectedCategory == id;
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.09)
          : Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _selectedCategory = id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.chevron_right,
                  size: 17,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _notice(String message, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        border: Border.all(color: theme.colorScheme.error),
      ),
      child: Text(
        message,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
  }
}
