import 'package:flutter/material.dart';

import 'core/constants/app_colors.dart';
import 'core/services/local_file_transfer_service.dart';
import 'core/state/auth_state.dart';
import 'core/state/app_preferences.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/navigation/app_shell.dart';

class ApcApp extends StatefulWidget {
  const ApcApp({super.key});

  @override
  State<ApcApp> createState() => _ApcAppState();
}

class _ApcAppState extends State<ApcApp> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  final _transferService = LocalFileTransferService.instance;
  final Map<String, String> _observedJobStates = {};
  final Set<String> _observedReceivedIds = {};

  @override
  void initState() {
    super.initState();
    for (final job in _transferService.jobs.value) {
      _observedJobStates[job.id] = _jobState(job);
    }
    _observedReceivedIds.addAll(
      _transferService.received.value.map((file) => file.id),
    );
    _transferService.jobs.addListener(_onJobsChanged);
    _transferService.received.addListener(_onReceivedChanged);
  }

  @override
  void dispose() {
    _transferService.jobs.removeListener(_onJobsChanged);
    _transferService.received.removeListener(_onReceivedChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppPreferences.themeMode,
      builder: (context, themeMode, _) => MaterialApp(
        scaffoldMessengerKey: _messengerKey,
        title: 'Africa Print Communication',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(Brightness.light),
        darkTheme: _buildTheme(Brightness.dark),
        themeMode: themeMode,
        home: ListenableBuilder(
          listenable: AuthState(),
          builder: (context, _) {
            if (AuthState().isAuthenticated) {
              return const AppShell();
            }
            return const LoginScreen();
          },
        ),
      ),
    );
  }

  void _onJobsChanged() {
    final activeIds = _transferService.jobs.value.map((job) => job.id).toSet();
    _observedJobStates.removeWhere((id, _) => !activeIds.contains(id));
    for (final job in _transferService.jobs.value) {
      final previous = _observedJobStates[job.id];
      final current = _jobState(job);
      _observedJobStates[job.id] = current;
      if (previous == null || previous == current) continue;

      if (job.status == TransferJobStatus.sent) {
        _showTransferNotice(
          'Fichier envoyé à ${job.peerName} : ${job.fileName}.',
        );
      } else if (job.status == TransferJobStatus.failed) {
        _showTransferNotice(
          'Échec du transfert de ${job.fileName} : '
          '${job.error ?? 'erreur inconnue'}.',
        );
      } else if (job.status == TransferJobStatus.queued && job.error != null) {
        _showTransferNotice(
          'Envoi en attente pour ${job.fileName} : ${job.error}.',
        );
      }
    }
  }

  void _onReceivedChanged() {
    for (final file in _transferService.received.value) {
      if (_observedReceivedIds.add(file.id)) {
        _showTransferNotice(
          'Nouveau fichier reçu pour ${file.orderNumber} : ${file.fileName}.',
        );
      }
    }
  }

  String _jobState(TransferJob job) => '${job.status.name}:${job.error ?? ''}';

  void _showTransferNotice(String message) {
    if (!mounted) return;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1F2937) : AppColors.blanc;
    final background = isDark ? const Color(0xFF111827) : AppColors.fond;
    final text = isDark ? const Color(0xFFF3F4F6) : AppColors.texte;
    final border = isDark ? const Color(0xFF4B5563) : AppColors.bord;

    return ThemeData(
      brightness: brightness,
      dividerColor: border,
      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(bodyColor: text, displayColor: text),
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.bleu,
        brightness: brightness,
        primary: isDark ? AppColors.bleu2 : AppColors.bleu,
        secondary: AppColors.orange,
        surface: surface,
        onSurface: text,
      ),
      fontFamily: 'Segoe UI',
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
      ),
      dialogTheme: DialogThemeData(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.orange,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.bleu2, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        filled: true,
        fillColor: surface,
      ),
    );
  }
}
