import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/state/app_preferences.dart';
import '../../../core/state/auth_state.dart';

const double _savedProfileAvatarRadius = 15;
const double _savedProfileNameFontSize = 11;
const double _savedProfileLabelMaxWidth = 150;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  List<RememberedLoginProfile> _rememberedProfiles = [];
  bool _isLoading = false;
  bool _rememberMe = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadRememberedProfiles();
  }

  Future<void> _loadRememberedProfiles() async {
    try {
      final profiles = await AppPreferences.loadRememberedProfiles();
      if (!mounted) return;
      setState(() {
        _rememberedProfiles = profiles;
        if (_emailCtrl.text.isEmpty && profiles.isNotEmpty) {
          _emailCtrl.text = profiles.first.email;
        }
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Profils enregistrés indisponibles : $error',
        );
      }
    }
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final email = _emailCtrl.text.trim();
      final success = await AuthState().login(email, _passCtrl.text);
      final alreadyRemembered = _rememberedProfiles.any(
        (profile) => profile.email.toLowerCase() == email.toLowerCase(),
      );
      if (success && (_rememberMe || alreadyRemembered)) {
        try {
          final profiles = await AppPreferences.rememberProfile(
            email,
            AuthState().currentUser?.name ?? email,
          );
          if (mounted) setState(() => _rememberedProfiles = profiles);
        } catch (error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Connexion réussie, mais le profil n’a pas pu être mémorisé : $error',
                ),
              ),
            );
          }
        }
      } else if (!success && mounted) {
        setState(() => _errorMessage = 'Identifiants incorrects.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _removeRememberedProfile(String email) async {
    try {
      final profiles = await AppPreferences.removeRememberedProfile(email);
      if (mounted) setState(() => _rememberedProfiles = profiles);
    } catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Impossible de supprimer ce profil : $error',
        );
      }
    }
  }

  void _selectRememberedProfile(String email) {
    setState(() {
      _emailCtrl.text = email;
      _passCtrl.clear();
      _errorMessage = null;
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 860;
          return Row(
            children: [
              if (!compact)
                Expanded(
                  child: Container(
                    color: AppColors.bleu,
                    padding: const EdgeInsets.all(60),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 430,
                          padding: const EdgeInsets.all(10),
                          color: Colors.white,
                          child: Image.asset(
                            'assets/brand/logo.png',
                            height: 150,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.print_outlined,
                                  color: AppColors.bleu,
                                  size: 44,
                                ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Système de gestion intégré pour imprimerie.\nGestion de production, caisse et stocks.',
                          style: TextStyle(
                            color: Color(0xFF9FB4CC),
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              SizedBox(
                width: compact ? constraints.maxWidth : 450,
                child: Container(
                  color: AppColors.blanc,
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 28 : 50,
                    vertical: 40,
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Connexion',
                            style: TextStyle(
                              color: AppColors.bleu,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Identifiez-vous pour accéder à votre espace.',
                            style: TextStyle(
                              color: AppColors.gris,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 30),
                          if (_rememberedProfiles.isNotEmpty) ...[
                            const Text(
                              'Profils récents',
                              style: TextStyle(
                                color: AppColors.gris,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: _rememberedProfiles.map((profile) {
                                return InputChip(
                                  visualDensity: const VisualDensity(
                                    horizontal: -2,
                                    vertical: -2,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  avatar: CircleAvatar(
                                    backgroundColor: AppColors.bleu,
                                    radius: _savedProfileAvatarRadius,
                                    child: Text(
                                      profile.name
                                          .substring(0, 1)
                                          .toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                      ),
                                    ),
                                  ),
                                  label: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: _savedProfileLabelMaxWidth,
                                    ),
                                    child: Text(
                                      profile.name,
                                      style: const TextStyle(
                                        fontSize: _savedProfileNameFontSize,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  onPressed: _isLoading
                                      ? null
                                      : () => _selectRememberedProfile(
                                          profile.email,
                                        ),
                                  onDeleted: _isLoading
                                      ? null
                                      : () => _removeRememberedProfile(
                                          profile.email,
                                        ),
                                  deleteIcon: const Tooltip(
                                    message: 'Supprimer ce profil',
                                    child: Icon(Icons.close),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFEE2E2),
                                border: Border(
                                  left: BorderSide(
                                    color: AppColors.rouge,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: AppColors.rouge,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          const Text(
                            'Adresse e-mail',
                            style: TextStyle(
                              color: AppColors.gris,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              contentPadding: EdgeInsets.all(10),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 15),
                          const Text(
                            'Mot de passe',
                            style: TextStyle(
                              color: AppColors.gris,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscurePassword,
                            onSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              border: const OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                              contentPadding: const EdgeInsets.all(10),
                              isDense: true,
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Afficher le mot de passe'
                                    : 'Masquer le mot de passe',
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Material(
                            color: Colors.transparent,
                            child: CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _rememberMe,
                              onChanged: _isLoading
                                  ? null
                                  : (value) => setState(
                                      () => _rememberMe = value ?? false,
                                    ),
                              title: const Text(
                                'Se souvenir de moi',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 42,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.orange,
                                foregroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(),
                                elevation: 0,
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('SE CONNECTER'),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Divider(color: AppColors.bord),
                          const SizedBox(height: 10),
                          const Text(
                            'Les accès sont fournis par votre administrateur.',
                            style: TextStyle(
                              color: AppColors.gris,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
