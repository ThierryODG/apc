import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';

class RolesScreen extends StatefulWidget {
  const RolesScreen({super.key});

  @override
  State<RolesScreen> createState() => _RolesScreenState();
}

class _RolesScreenState extends State<RolesScreen> {
  final _nameController = TextEditingController();
  List<Map<String, dynamic>> _roles = [];
  Map<String, String> _modules = {};
  Map<String, dynamic>? _selectedRole;
  Map<String, Map<String, bool>> _permissions = {};
  String? _error;
  String? _formError;
  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().get(ApiEndpoints.adminRoles);
      if (!mounted) return;
      final rawModules = response['modules'];
      final rawRoles = response['roles'];
      setState(() {
        _modules = rawModules is Map
            ? rawModules.map((key, value) => MapEntry('$key', '$value'))
            : {};
        _roles = rawRoles is List ? rawRoles.cast<Map<String, dynamic>>() : [];
        _selectedRole = _roles
            .where((role) => role['slug'] == _selectedRole?['slug'])
            .firstOrNull;
        _selectedRole ??= _roles.firstOrNull;
        _permissions = _parsePermissions(_selectedRole?['permissions']);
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

  void _selectRole(Map<String, dynamic> role) {
    final rawPermissions = role['permissions'];
    _nameController.text = '${role['name'] ?? ''}';
    setState(() {
      _selectedRole = role;
      _editing = false;
      _creating = false;
      _formError = null;
      _permissions = _parsePermissions(rawPermissions);
    });
  }

  Map<String, Map<String, bool>> _parsePermissions(dynamic raw) {
    final result = <String, Map<String, bool>>{};
    for (final module in _modules.keys) {
      final values = raw is Map ? raw[module] : null;
      result[module] = {
        'view': values is Map && values['view'] == true,
        'manage': values is Map && values['manage'] == true,
      };
    }
    return result;
  }

  void _startCreate() {
    _nameController.clear();
    setState(() {
      _selectedRole = null;
      _editing = true;
      _creating = true;
      _formError = null;
      _permissions = _parsePermissions(const {});
    });
  }

  void _startEdit() {
    final role = _selectedRole;
    if (role == null || role['is_system'] == true) return;
    _nameController.text = '${role['name'] ?? ''}';
    setState(() {
      _editing = true;
      _creating = false;
      _formError = null;
      _permissions = _parsePermissions(role['permissions']);
    });
  }

  void _setPermission(String module, String action, bool value) {
    setState(() {
      final permissions = Map<String, bool>.from(_permissions[module] ?? {});
      permissions[action] = value;
      if (action == 'manage' && value) permissions['view'] = true;
      if (action == 'view' && !value) permissions['manage'] = false;
      _permissions[module] = permissions;
    });
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _formError = 'Le nom du rôle est requis.');
      return;
    }
    final roleSlug = _selectedRole?['slug'];
    if (!_creating && (roleSlug is! String || roleSlug.isEmpty)) {
      setState(() => _formError = 'Le rôle sélectionné est introuvable.');
      return;
    }
    setState(() {
      _saving = true;
      _formError = null;
    });
    final payload = {'name': name, 'permissions': _permissions};

    try {
      Map<String, dynamic> response;
      if (_creating) {
        response = await ApiClient().post(ApiEndpoints.adminRoles, payload);
      } else {
        response = await ApiClient().put(
          ApiEndpoints.adminRole(roleSlug as String),
          payload,
        );
      }
      if (!mounted) return;
      setState(() {
        if (response['role'] is Map) {
          _selectedRole = Map<String, dynamic>.from(response['role'] as Map);
        }
        _editing = false;
        _creating = false;
        _saving = false;
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _formError = error.toString();
        _saving = false;
      });
    }
  }

  Future<void> _delete() async {
    final role = _selectedRole;
    if (role == null || role['is_system'] == true) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer ce rôle ?'),
        content: Text('Le rôle « ${role['name']} » sera supprimé.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final slug = role['slug'];
    if (slug is! String || slug.isEmpty) {
      _showMessage('Impossible de supprimer ce rôle : identifiant invalide.');
      return;
    }
    try {
      await ApiClient().delete(ApiEndpoints.adminRole(slug));
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Impossible de supprimer ce rôle : $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: AppColors.rouge)),
      );
    }

    return Row(
      children: [
        SizedBox(
          width: 310,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Rôles disponibles',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualiser',
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      tooltip: 'Créer un rôle',
                      onPressed: _startCreate,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: _roles.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: theme.dividerColor),
                  itemBuilder: (context, index) {
                    final role = _roles[index];
                    final selected = role['slug'] == _selectedRole?['slug'];
                    return ListTile(
                      selected: selected,
                      title: Text('${role['name'] ?? role['slug']}'),
                      subtitle: Text(
                        role['is_system'] == true
                            ? 'Rôle système'
                            : '${role['users_count'] ?? 0} utilisateur(s)',
                      ),
                      onTap: () => _selectRole(role),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        VerticalDivider(width: 1, color: theme.dividerColor),
        Expanded(child: _buildDetails(theme)),
      ],
    );
  }

  Widget _buildDetails(ThemeData theme) {
    if (_editing) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _creating ? 'Créer un rôle' : 'Modifier un rôle',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Nom du rôle'),
            ),
            if (_formError != null) ...[
              const SizedBox(height: 10),
              Text(
                _formError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            _permissionTable(theme, editable: true),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            _editing = false;
                            _creating = false;
                          }),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final role = _selectedRole;
    if (role == null) {
      return const Center(child: Text('Sélectionnez un rôle.'));
    }
    final systemRole = role['is_system'] == true;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${role['name'] ?? 'Rôle'}', style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(systemRole ? 'Rôle système' : 'Rôle personnalisé'),
          const SizedBox(height: 18),
          Expanded(
            child: SingleChildScrollView(
              child: _permissionTable(theme, editable: false),
            ),
          ),
          if (!systemRole) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _startEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Modifier le rôle'),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'Supprimer le rôle',
                  onPressed: _delete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'La caisse/POS reste réservée au profil Secrétariat.',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _permissionTable(ThemeData theme, {required bool editable}) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          color: theme.colorScheme.surfaceContainerHighest,
          child: const Row(
            children: [
              Expanded(child: Text('MODULE')),
              SizedBox(
                width: 96,
                child: Text(
                  'CONSULTER',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              SizedBox(width: 8),
              SizedBox(
                width: 88,
                child: Text(
                  'GÉRER',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final entry in _modules.entries)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(entry.value)),
                SizedBox(
                  width: 96,
                  child: Center(
                    child: editable
                        ? Checkbox(
                            value: _permissions[entry.key]?['view'] ?? false,
                            onChanged: (value) => _setPermission(
                              entry.key,
                              'view',
                              value ?? false,
                            ),
                          )
                        : Icon(
                            _permissions[entry.key]?['view'] == true
                                ? Icons.check
                                : Icons.remove,
                            size: 18,
                          ),
                  ),
                ),
                SizedBox(width: 8),
                SizedBox(
                  width: 88,
                  child: Center(
                    child: editable
                        ? Checkbox(
                            value: _permissions[entry.key]?['manage'] ?? false,
                            onChanged: (value) => _setPermission(
                              entry.key,
                              'manage',
                              value ?? false,
                            ),
                          )
                        : Icon(
                            _permissions[entry.key]?['manage'] == true
                                ? Icons.check
                                : Icons.remove,
                            size: 18,
                          ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
