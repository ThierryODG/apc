import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/state/app_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('saved print settings notify screens without an app restart', () async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.printSettings.value = null;
    final updates = <PrintPreferences?>[];
    void listener() => updates.add(AppPreferences.printSettings.value);

    AppPreferences.printSettings.addListener(listener);
    addTearDown(() => AppPreferences.printSettings.removeListener(listener));

    final settings = PrintPreferences(
      printerUrl: null,
      paperSize: '80mm',
      copies: 1,
      autoPrint: false,
      logoWidthMm: 48,
    );
    await AppPreferences.savePrintPreferences(settings);

    expect(AppPreferences.printSettings.value, same(settings));
    expect(updates, [settings]);
  });

  test('calculator visibility preference is saved and reloaded', () async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.calculatorEnabled.value = true;

    await AppPreferences.setCalculatorEnabled(false);
    expect(AppPreferences.calculatorEnabled.value, isFalse);

    await AppPreferences.load();
    expect(AppPreferences.calculatorEnabled.value, isFalse);
  });

  test('local communications preference is saved and reloaded', () async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.localCommunicationsEnabled.value = true;

    await AppPreferences.setLocalCommunicationsEnabled(false);
    expect(AppPreferences.localCommunicationsEnabled.value, isFalse);

    await AppPreferences.load();
    expect(AppPreferences.localCommunicationsEnabled.value, isFalse);
  });

  test(
    'remembered profiles keep only the three most recent profiles',
    () async {
      SharedPreferences.setMockInitialValues({});

      await AppPreferences.rememberProfile('one@example.com', 'One');
      await AppPreferences.rememberProfile('two@example.com', 'Two');
      await AppPreferences.rememberProfile('three@example.com', 'Three');
      final profiles = await AppPreferences.rememberProfile(
        'four@example.com',
        'Four',
      );

      expect(profiles.map((profile) => profile.email).toList(), [
        'four@example.com',
        'three@example.com',
        'two@example.com',
      ]);
      expect(profiles.map((profile) => profile.name).toList(), [
        'Four',
        'Three',
        'Two',
      ]);

      final remaining = await AppPreferences.removeRememberedProfile(
        'three@example.com',
      );
      expect(remaining.map((profile) => profile.email).toList(), [
        'four@example.com',
        'two@example.com',
      ]);
    },
  );

  test('legacy remembered emails become profile labels', () async {
    SharedPreferences.setMockInitialValues({
      'remembered_login_emails': ['operator@example.com'],
    });

    final profiles = await AppPreferences.loadRememberedProfiles();

    expect(profiles.map((profile) => profile.name), ['operator']);
    expect(profiles.map((profile) => profile.email), ['operator@example.com']);
  });
}
