import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/auth_state.dart';
import '../../shared/pagination_controls.dart';
import 'roles_screen.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  static const _pageSize = 6;
  static const _roles = <_RoleFilter>[
    _RoleFilter('all', 'Tous les comptes'),
    _RoleFilter('admin', 'Administrateurs'),
    _RoleFilter('secretary', 'Secrétariat'),
    _RoleFilter('accounting', 'Comptabilité'),
    _RoleFilter('production', 'Production / Atelier'),
  ];

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _availableRoles = [];
  Map<String, dynamic>? _selectedUser;
  String _roleFilter = 'all';
  String _formRole = 'secretary';
  String? _error;
  String? _formError;
  bool _loading = true;
  bool _saving = false;
  bool _editing = false;
  bool _creating = false;
  bool _showRoles = false;
  int _page = 1;
  int _lastPage = 1;
  int _totalUsers = 0;
  int _loadRequestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadRoleOptions();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final requestId = ++_loadRequestId;
    final requestedPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = <String, String>{
        'page': '$requestedPage',
        'per_page': '$_pageSize',
        if (_roleFilter != 'all') 'role': _roleFilter,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      };
      final response = await ApiClient().get(
        '${ApiEndpoints.adminUsers}?${Uri(queryParameters: query).query}',
      );
      final pageData = response['users'];
      final list = ApiClient.extractList(response, 'users');
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _users = list.cast<Map<String, dynamic>>();
        _page = pageData is Map
            ? int.tryParse('${pageData['current_page']}') ?? requestedPage
            : requestedPage;
        _lastPage = pageData is Map
            ? int.tryParse('${pageData['last_page']}') ?? 1
            : 1;
        _totalUsers = pageData is Map
            ? int.tryParse('${pageData['total']}') ?? _users.length
            : _users.length;
        _selectedUser = _users
            .where((user) => user['id'] == _selectedUser?['id'])
            .firstOrNull;
        _selectedUser ??= _users.firstOrNull;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _loadRequestId) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final requestId = ++_loadRequestId;
    setState(() {});

    if (value.trim().isEmpty) {
      _load(page: 1);
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || requestId != _loadRequestId) return;
      _load(page: 1);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  Future<void> _loadRoleOptions() async {
    try {
      final response = await ApiClient().get(ApiEndpoints.adminRoles);
      final roles = response['roles'];
      if (!mounted || roles is! List) return;
      setState(() {
        _availableRoles = roles.cast<Map<String, dynamic>>();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Impossible de charger les rôles : $error');
    }
  }

  List<_RoleFilter> get _roleFilters => [
    ..._roles,
    for (final role in _availableRoles.where(
      (role) => role['is_system'] != true,
    ))
      _RoleFilter('${role['slug']}', '${role['name']}'),
  ];

  void _selectRole(String role) {
    setState(() {
      _roleFilter = role;
      _selectedUser = null;
      _editing = false;
      _creating = false;
    });
    _load(page: 1);
  }

  void _selectUser(Map<String, dynamic> user) {
    setState(() {
      _selectedUser = user;
      _editing = false;
      _creating = false;
      _formError = null;
    });
  }

  void _startCreate() {
    _nameController.clear();
    _emailController.clear();
    _phoneController.clear();
    _passwordController.clear();
    setState(() {
      _formRole = _roleFilter == 'all' ? 'secretary' : _roleFilter;
      _selectedUser = null;
      _editing = true;
      _creating = true;
      _formError = null;
    });
  }

  void _startEdit() {
    final user = _selectedUser;
    if (user == null) return;
    _nameController.text = '${user['name'] ?? ''}';
    _emailController.text = '${user['email'] ?? ''}';
    _phoneController.text = '${user['phone'] ?? ''}';
    _passwordController.clear();
    setState(() {
      _formRole = '${user['role'] ?? 'secretary'}';
      _editing = true;
      _creating = false;
      _formError = null;
    });
  }

  Future<void> _saveUser() async {
    if (_nameController.text.trim().isEmpty ||
        _emailController.text.trim().isEmpty ||
        (_creating && _passwordController.text.isEmpty)) {
      setState(() => _formError = 'Nom et e-mail sont requis.');
      return;
    }
    if (_passwordController.text.isNotEmpty &&
        _passwordController.text.length < 6) {
      setState(
        () =>
            _formError = 'Le mot de passe doit contenir 6 caractères minimum.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _formError = null;
    });
    final payload = <String, dynamic>{
      'name': _nameController.text.trim(),
      'email': _emailController.text.trim(),
      'phone': _phoneController.text.trim().isEmpty
          ? null
          : _phoneController.text.trim(),
      'role': _formRole,
      if (_creating || _passwordController.text.isNotEmpty)
        'password': _passwordController.text,
    };

    try {
      if (_creating) {
        await ApiClient().post(ApiEndpoints.adminUsers, payload);
      } else {
        final id = _selectedUser?['id'];
        await ApiClient().put(ApiEndpoints.adminUser(id), payload);
      }
      if (!mounted) return;
      setState(() {
        _roleFilter = _formRole;
        _editing = false;
        _creating = false;
        _saving = false;
      });
      await _load(page: 1);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _formError = error.toString();
        _saving = false;
      });
    }
  }

  Future<void> _toggleActive() async {
    final user = _selectedUser;
    if (user == null) return;
    try {
      await ApiClient().patch(ApiEndpoints.adminUserToggleActive(user['id']));
      await _load();
    } catch (error) {
      if (!mounted) return;
      _showMessage('Impossible de modifier le statut : $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _roleLabel(String? role) {
    final custom = _availableRoles.where((item) => item['slug'] == role);
    if (custom.isNotEmpty) return '${custom.first['name']}';
    switch (role) {
      case 'admin':
        return 'Administrateur';
      case 'secretary':
        return 'Secrétaire';
      case 'accounting':
        return 'Comptable';
      default:
        return role ?? '—';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              TextButton(
                onPressed: () {
                  setState(() => _showRoles = false);
                  _loadRoleOptions();
                  _load(page: 1);
                },
                child: Text(
                  'Utilisateurs',
                  style: TextStyle(
                    color: !_showRoles
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _showRoles = true),
                child: Text(
                  'Rôles',
                  style: TextStyle(
                    color: _showRoles
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              if (!_showRoles)
                SizedBox(
                  width: 220,
                  height: 36,
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) {
                      _searchDebounce?.cancel();
                      _load(page: 1);
                    },
                    decoration: InputDecoration(
                      hintText: 'Rechercher un compte',
                      prefixIcon: Icon(Icons.search, size: 17),
                      isDense: true,
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Effacer la recherche',
                              onPressed: _clearSearch,
                              icon: const Icon(Icons.close, size: 16),
                            ),
                    ),
                  ),
                ),
              if (!_showRoles) const SizedBox(width: 8),
              if (!_showRoles)
                IconButton(
                  tooltip: 'Actualiser',
                  onPressed: _loading ? null : () => _load(),
                  icon: const Icon(Icons.refresh, size: 19),
                ),
              if (!_showRoles) const SizedBox(width: 6),
              if (!_showRoles)
                FilledButton.icon(
                  onPressed: _startCreate,
                  icon: const Icon(Icons.person_add_alt_1, size: 16),
                  label: const Text('Nouvel utilisateur'),
                ),
            ],
          ),
        ),
        if (_showRoles)
          const Expanded(child: RolesScreen())
        else ...[
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _roleFilters.map((role) {
                  final selected = role.value == _roleFilter;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: TextButton(
                      onPressed: () => _selectRole(role.value),
                      style: TextButton.styleFrom(
                        foregroundColor: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        backgroundColor: selected
                            ? theme.colorScheme.primary.withValues(alpha: 0.1)
                            : Colors.transparent,
                      ),
                      child: Text(role.label),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(flex: 7, child: _buildUserList(theme)),
                VerticalDivider(width: 1, color: theme.dividerColor),
                Expanded(flex: 4, child: _buildDetails(theme)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUserList(ThemeData theme) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: AppColors.rouge)),
      );
    }
    if (_users.isEmpty) {
      return const Center(
        child: Text('Aucun utilisateur dans cette catégorie.'),
      );
    }

    return Column(
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: const Row(
            children: [
              Expanded(flex: 4, child: _ColumnLabel('UTILISATEUR')),
              Expanded(flex: 4, child: _ColumnLabel('E-MAIL')),
              Expanded(flex: 2, child: _ColumnLabel('RÔLE')),
              Expanded(flex: 2, child: _ColumnLabel('STATUT')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: _users.length,
            separatorBuilder: (_, _) =>
                Divider(height: 1, color: theme.dividerColor),
            itemBuilder: (context, index) {
              final user = _users[index];
              final isSelected = user['id'] == _selectedUser?['id'];
              final active = user['is_active'] == true;
              return Material(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(alpha: 0.08)
                    : theme.colorScheme.surface,
                child: InkWell(
                  onTap: () => _selectUser(user),
                  child: SizedBox(
                    height: 58,
                    child: Row(
                      children: [
                        _userCell(
                          theme,
                          flex: 4,
                          child: Text(
                            '${user['name'] ?? '—'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _userCell(
                          theme,
                          flex: 4,
                          child: Text(
                            '${user['email'] ?? '—'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        _userCell(
                          theme,
                          flex: 2,
                          child: Text(
                            _roleLabel(user['role']?.toString()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        _userCell(
                          theme,
                          flex: 2,
                          child: Text(
                            active ? 'Actif' : 'Désactivé',
                            style: TextStyle(
                              color: active
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.error,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        PaginationControls(
          page: _page,
          lastPage: _lastPage,
          totalItems: _totalUsers,
          pageSize: _pageSize,
          itemCount: _users.length,
          onPageChanged: (page) => _load(page: page),
        ),
      ],
    );
  }

  Widget _userCell(
    ThemeData theme, {
    required int flex,
    required Widget child,
  }) {
    return Expanded(
      flex: flex,
      child: Container(
        height: double.infinity,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: theme.dividerColor)),
        ),
        child: child,
      ),
    );
  }

  Widget _buildDetails(ThemeData theme) {
    if (_editing) return _buildEditor(theme);
    final user = _selectedUser;
    if (user == null) {
      return Center(
        child: Text(
          'Sélectionnez un utilisateur pour afficher sa fiche.',
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }
    final currentUserId = AuthState().currentUser?.id;
    final isCurrentUser = user['id'] == currentUserId;
    final active = user['is_active'] == true;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Fiche utilisateur',
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          CircleAvatar(
            radius: 28,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.1),
            child: Text(
              _initial('${user['name'] ?? ''}'),
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${user['name'] ?? '—'}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _roleLabel(user['role']?.toString()),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          const Divider(height: 28),
          _DetailLine(label: 'E-mail', value: '${user['email'] ?? '—'}'),
          _DetailLine(label: 'Téléphone', value: '${user['phone'] ?? '—'}'),
          _DetailLine(
            label: 'Fin de service',
            value: '${user['service_end_time'] ?? '—'}',
          ),
          _DetailLine(label: 'Statut', value: active ? 'Actif' : 'Désactivé'),
          const Spacer(),
          FilledButton.icon(
            onPressed: _startEdit,
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('Modifier le compte'),
          ),
          if (!isCurrentUser) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _toggleActive,
              icon: Icon(
                active ? Icons.person_off_outlined : Icons.person_outline,
                size: 17,
              ),
              label: Text(
                active ? 'Désactiver le compte' : 'Réactiver le compte',
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Un compte désactivé reste conservé pour préserver l’historique des opérations.',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditor(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _creating ? 'Créer un utilisateur' : 'Modifier un utilisateur',
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          if (_formError != null) ...[
            Text(
              _formError!,
              style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
            ),
            const SizedBox(height: 12),
          ],
          _formField(_nameController, 'Nom complet'),
          const SizedBox(height: 12),
          _formField(
            _emailController,
            'Adresse e-mail',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          _formField(_phoneController, 'Téléphone'),
          if (_creating || _editing) ...[
            const SizedBox(height: 12),
            _formField(
              _passwordController,
              _creating
                  ? 'Mot de passe (6 caractères minimum)'
                  : 'Nouveau mot de passe (facultatif)',
              obscureText: true,
            ),
            if (!_creating)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Le mot de passe actuel est protégé et ne peut pas être affiché. Laissez vide pour le conserver.',
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _formRole,
            decoration: const InputDecoration(labelText: 'Rôle'),
            items: _availableRoles
                .map(
                  (role) => DropdownMenuItem(
                    value: '${role['slug']}',
                    child: Text('${role['name']}'),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _formRole = value);
            },
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                          _editing = false;
                          _creating = false;
                          _formError = null;
                        }),
                  child: const Text('Annuler'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _saving ? null : _saveUser,
                  child: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _formField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      decoration: InputDecoration(labelText: label),
    );
  }

  String _initial(String name) {
    final value = name.trim();
    return value.isEmpty ? 'U' : value[0].toUpperCase();
  }
}

class _RoleFilter {
  const _RoleFilter(this.value, this.label);

  final String value;
  final String label;
}

class _ColumnLabel extends StatelessWidget {
  const _ColumnLabel(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Text(
    value,
    style: TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 10,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.5,
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 11))),
      ],
    ),
  );
}
