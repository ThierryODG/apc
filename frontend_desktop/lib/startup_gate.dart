import 'package:flutter/material.dart';

import 'app.dart';
import 'core/network/api_client.dart';
import 'core/services/local_file_transfer_service.dart';
import 'core/state/app_preferences.dart';

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  bool _ready = false;
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await AppPreferences.load();
      await LocalFileTransferService.instance.initialize();
      await ApiClient().checkServerReadiness();
      if (!mounted) return;
      setState(() {
        _ready = true;
        _checking = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const ApcApp();

    return MaterialApp(
      title: 'Africa Print Communication',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFF4F6F8),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/brand/logo.png',
                    width: 220,
                    height: 110,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.print_rounded,
                      size: 72,
                      color: Color(0xFF0B3C6E),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    _checking
                        ? 'Préparation de votre espace…'
                        : 'Connexion impossible',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF0B3C6E),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_checking)
                    const LinearProgressIndicator()
                  else ...[
                    Text(
                      _error ?? 'Vérifiez que le serveur est démarré.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF6B7280)),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _initialize,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Réessayer'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
