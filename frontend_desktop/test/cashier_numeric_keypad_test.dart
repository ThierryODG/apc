import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend_desktop/features/secretary/presentation/widgets/cashier_numeric_keypad.dart';

void main() {
  testWidgets('numeric keypad edits decimal amounts and clears the field', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CashierNumericKeypad(controller: controller)),
      ),
    );

    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text(','));
    await tester.tap(find.text('3'));
    expect(controller.text, '12,3');

    await tester.tap(find.byIcon(Icons.backspace_outlined));
    expect(controller.text, '12,');

    await tester.tap(find.text('Effacer'));
    expect(controller.text, isEmpty);
  });

  testWidgets('numeric keypad only accepts one decimal separator', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CashierNumericKeypad(controller: controller)),
      ),
    );

    await tester.tap(find.text(','));
    await tester.tap(find.text(','));

    expect(controller.text, '0,');
  });
}
