import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/core/state/app_preferences.dart';
import 'package:frontend_desktop/core/state/auth_state.dart';
import 'package:frontend_desktop/features/auth/presentation/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('remembered profile fills only email and password can be shown', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'remembered_login_profiles': [
        '{"name":"Awa K.","email":"cashier@example.com"}',
        '{"name":"Comptoir B","email":"second@example.com"}',
      ],
    });

    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(InputChip), findsNWidgets(2));
    expect(find.text('Awa K.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(InputChip).first,
        matching: find.text('cashier@example.com'),
      ),
      findsNothing,
    );
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller?.text, 'cashier@example.com');
    expect(fields[1].controller?.text, isEmpty);
    expect(fields[1].obscureText, isTrue);
    expect(
      tester.widget<CircleAvatar>(find.byType(CircleAvatar).first).radius,
      15,
    );
    expect(AuthState().isAuthenticated, isFalse);

    await tester.tap(find.text('Comptoir B'));
    await tester.pump();
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .first
          .controller
          ?.text,
      'second@example.com',
    );
    expect(AuthState().isAuthenticated, isFalse);

    await tester.tap(find.byTooltip('Afficher le mot de passe'));
    await tester.pump();
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .elementAt(1)
          .obscureText,
      isFalse,
    );

    await tester.tap(find.byTooltip('Supprimer ce profil').last);
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsOneWidget);
    expect(
      (await AppPreferences.loadRememberedProfiles()).map((p) => p.email),
      ['cashier@example.com'],
    );
  });
}
