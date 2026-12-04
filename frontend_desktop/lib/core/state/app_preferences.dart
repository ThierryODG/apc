import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences {
  static const _themeKey = 'app_theme_mode';
  static const _calculatorKey = 'calculator_enabled';
  static const _localCommunicationsKey = 'local_communications_enabled';
  static const _printerUrlKey = 'receipt_printer_url';
  static const _paperSizeKey = 'receipt_paper_size';
  static const _copiesKey = 'receipt_copies';
  static const _autoPrintKey = 'receipt_auto_print';
  static const _receiptHeaderKey = 'receipt_custom_header';
  static const _receiptFooterKey = 'receipt_custom_footer';
  static const _receiptLogoPathKey = 'receipt_logo_path';
  static const _receiptLogoWidthKey = 'receipt_logo_width_mm';
  static const _rememberedProfilesKey = 'remembered_login_profiles';
  static const _rememberedEmailsKey = 'remembered_login_emails';

  static final ValueNotifier<ThemeMode> themeMode = ValueNotifier(
    ThemeMode.light,
  );
  static final ValueNotifier<bool> calculatorEnabled = ValueNotifier(true);
  static final ValueNotifier<bool> localCommunicationsEnabled = ValueNotifier(
    true,
  );
  static final ValueNotifier<PrintPreferences?> printSettings = ValueNotifier(
    null,
  );

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    themeMode.value = preferences.getString(_themeKey) == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;
    calculatorEnabled.value = preferences.getBool(_calculatorKey) ?? true;
    localCommunicationsEnabled.value =
        preferences.getBool(_localCommunicationsKey) ?? true;
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _themeKey,
      mode == ThemeMode.dark ? 'dark' : 'light',
    );
    themeMode.value = mode;
  }

  static Future<void> setCalculatorEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_calculatorKey, enabled);
    calculatorEnabled.value = enabled;
  }

  static Future<void> setLocalCommunicationsEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_localCommunicationsKey, enabled);
    localCommunicationsEnabled.value = enabled;
  }

  static Future<List<RememberedLoginProfile>> loadRememberedProfiles() async {
    final preferences = await SharedPreferences.getInstance();
    final savedProfiles = preferences.getStringList(_rememberedProfilesKey);
    if (savedProfiles != null) {
      return _uniqueProfiles(
        savedProfiles.map((value) {
          final profile = jsonDecode(value);
          if (profile is! Map<String, dynamic>) {
            throw const FormatException('Profil mémorisé invalide.');
          }
          return RememberedLoginProfile(
            name: profile['name']?.toString() ?? '',
            email: profile['email']?.toString() ?? '',
          );
        }),
      );
    }

    return _uniqueProfiles(
      (preferences.getStringList(_rememberedEmailsKey) ?? []).map((email) {
        return RememberedLoginProfile(
          name: email.split('@').first,
          email: email,
        );
      }),
    );
  }

  static Future<List<RememberedLoginProfile>> rememberProfile(
    String email,
    String name,
  ) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty) return loadRememberedProfiles();

    final preferences = await SharedPreferences.getInstance();
    final existing = await loadRememberedProfiles();
    final profile = RememberedLoginProfile(
      name: name.trim().isEmpty
          ? normalizedEmail.split('@').first
          : name.trim(),
      email: normalizedEmail,
    );
    final profiles = _uniqueProfiles([
      profile,
      ...existing.where(
        (savedProfile) =>
            savedProfile.email.toLowerCase() != normalizedEmail.toLowerCase(),
      ),
    ]);
    await preferences.setStringList(
      _rememberedProfilesKey,
      profiles.map((profile) => jsonEncode(profile.toJson())).toList(),
    );
    await preferences.remove(_rememberedEmailsKey);
    return profiles;
  }

  static Future<List<RememberedLoginProfile>> removeRememberedProfile(
    String email,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final profiles = (await loadRememberedProfiles())
        .where((profile) => profile.email.toLowerCase() != email.toLowerCase())
        .toList();
    if (profiles.isEmpty) {
      await preferences.remove(_rememberedProfilesKey);
      await preferences.remove(_rememberedEmailsKey);
    } else {
      await preferences.setStringList(
        _rememberedProfilesKey,
        profiles.map((profile) => jsonEncode(profile.toJson())).toList(),
      );
      await preferences.remove(_rememberedEmailsKey);
    }
    return profiles;
  }

  static List<RememberedLoginProfile> _uniqueProfiles(
    Iterable<RememberedLoginProfile> values,
  ) {
    final profiles = <RememberedLoginProfile>[];
    final seen = <String>{};
    for (final profile in values) {
      final email = profile.email.trim();
      if (email.isNotEmpty && seen.add(email.toLowerCase())) {
        profiles.add(
          RememberedLoginProfile(
            name: profile.name.trim().isEmpty
                ? email.split('@').first
                : profile.name.trim(),
            email: email,
          ),
        );
      }
      if (profiles.length == 3) break;
    }
    return profiles;
  }

  static Future<PrintPreferences> loadPrintPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    final settings = PrintPreferences(
      printerUrl: preferences.getString(_printerUrlKey),
      paperSize: preferences.getString(_paperSizeKey) ?? '80mm',
      copies: preferences.getInt(_copiesKey) ?? 1,
      autoPrint: preferences.getBool(_autoPrintKey) ?? false,
      headerText: preferences.getString(_receiptHeaderKey),
      footerText: preferences.getString(_receiptFooterKey),
      logoPath: preferences.getString(_receiptLogoPathKey),
      logoWidthMm: preferences.getDouble(_receiptLogoWidthKey) ?? 30,
    );
    printSettings.value = settings;
    return settings;
  }

  static Future<void> savePrintPreferences(PrintPreferences settings) async {
    final preferences = await SharedPreferences.getInstance();
    if (settings.printerUrl == null) {
      await preferences.remove(_printerUrlKey);
    } else {
      await preferences.setString(_printerUrlKey, settings.printerUrl!);
    }
    await preferences.setString(_paperSizeKey, settings.paperSize);
    await preferences.setInt(_copiesKey, settings.copies);
    await preferences.setBool(_autoPrintKey, settings.autoPrint);
    if (settings.headerText == null) {
      await preferences.remove(_receiptHeaderKey);
    } else {
      await preferences.setString(_receiptHeaderKey, settings.headerText!);
    }
    if (settings.footerText == null) {
      await preferences.remove(_receiptFooterKey);
    } else {
      await preferences.setString(_receiptFooterKey, settings.footerText!);
    }
    if (settings.logoPath == null) {
      await preferences.remove(_receiptLogoPathKey);
    } else {
      await preferences.setString(_receiptLogoPathKey, settings.logoPath!);
    }
    await preferences.setDouble(_receiptLogoWidthKey, settings.logoWidthMm);
    printSettings.value = settings;
  }
}

class PrintPreferences {
  const PrintPreferences({
    required this.printerUrl,
    required this.paperSize,
    required this.copies,
    required this.autoPrint,
    this.headerText,
    this.footerText,
    this.logoPath,
    this.logoWidthMm = 30,
  });

  final String? printerUrl;
  final String paperSize;
  final int copies;
  final bool autoPrint;
  final String? headerText;
  final String? footerText;
  final String? logoPath;
  final double logoWidthMm;
}

class RememberedLoginProfile {
  const RememberedLoginProfile({required this.name, required this.email});

  final String name;
  final String email;

  Map<String, String> toJson() => {'name': name, 'email': email};
}
