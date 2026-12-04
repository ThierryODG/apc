import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_client.dart';
import '../../../core/state/auth_state.dart';
import 'settings_access_dialog.dart';

class SettingsAccessGate {
  const SettingsAccessGate._();

  static Future<bool> request(BuildContext context) async {
    final auth = AuthState();
    if (auth.currentUser == null) return false;
    if (auth.isAdmin || auth.settingsUnlocked) return true;

    try {
      final status = await ApiClient().get(
        ApiEndpoints.settingsAccessPasswordStatus,
      );
      if (!context.mounted) return false;

      final configured = status['configured'];
      if (configured is! bool) {
        throw const FormatException(
          'Le serveur n’a pas indiqué si la protection est activée.',
        );
      }

      if (configured) {
        final password = await showDialog<String>(
          context: context,
          builder: (_) => const SettingsAccessDialog(),
        );
        if (password == null || !context.mounted) return false;
        await ApiClient().post(ApiEndpoints.settingsAccessPasswordVerify, {
          'password': password,
        });
        if (!context.mounted) return false;
      }

      auth.unlockSettings();
      return true;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('Accès refusé : $error')));
      }
      return false;
    }
  }
}
