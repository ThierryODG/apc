import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/features/admin/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings are organized by selectable categories', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SettingsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('CATÉGORIES'), findsNothing);
    expect(find.text('PRÉFÉRENCES LOCALES'), findsOneWidget);
    expect(find.text('Apparence'), findsOneWidget);
    expect(find.text('APPARENCE'), findsOneWidget);

    await tester.tap(find.text('Impression').first);
    await tester.pumpAndSettle();

    expect(find.text('IMPRESSION • IMPRIMANTE'), findsOneWidget);
    expect(find.text('PERSONNALISATION DU TICKET'), findsOneWidget);
    expect(find.text('APPARENCE'), findsNothing);

    await tester.tap(find.text('Outils'));
    await tester.pumpAndSettle();

    expect(find.text('OUTILS DE L’APPLICATION'), findsOneWidget);
    expect(find.text('Afficher le bouton Calculatrice'), findsOneWidget);
  });
}
