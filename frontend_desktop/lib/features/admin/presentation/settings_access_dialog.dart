import 'package:flutter/material.dart';

class SettingsAccessDialog extends StatefulWidget {
  const SettingsAccessDialog({super.key});

  @override
  State<SettingsAccessDialog> createState() => _SettingsAccessDialogState();
}

class _SettingsAccessDialogState extends State<SettingsAccessDialog> {
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Accès aux paramètres'),
    content: TextField(
      controller: _passwordController,
      autofocus: true,
      obscureText: true,
      onSubmitted: (value) => Navigator.of(context).pop(value),
      decoration: const InputDecoration(
        labelText: 'Mot de passe',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_passwordController.text),
        child: const Text('Déverrouiller'),
      ),
    ],
  );
}
