import 'package:flutter/material.dart';

class CashierNumericKeypad extends StatelessWidget {
  const CashierNumericKeypad({
    required this.controller,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  void _press(String key) {
    final value = controller.value;
    final text = value.text;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: text.length);
    final start = selection.start;
    final end = selection.end;

    if (key == 'clear') {
      controller.clear();
      onChanged?.call('');
      return;
    }

    if (key == 'backspace') {
      if (!selection.isCollapsed) {
        final updated = text.replaceRange(start, end, '');
        controller.value = TextEditingValue(
          text: updated,
          selection: TextSelection.collapsed(offset: start),
        );
        onChanged?.call(updated);
      } else if (start > 0) {
        final updated = text.replaceRange(start - 1, start, '');
        controller.value = TextEditingValue(
          text: updated,
          selection: TextSelection.collapsed(offset: start - 1),
        );
        onChanged?.call(updated);
      }
      return;
    }

    final selectedAway = text.replaceRange(start, end, '');
    if (key == ',' &&
        selectedAway.contains(RegExp(r'[.,]'))) {
      return;
    }

    final insertion = key == ',' && selectedAway.isEmpty ? '0,' : key;
    final updated = text.replaceRange(start, end, insertion);
    final cursor = start + insertion.length;
    controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: cursor),
    );
    onChanged?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    final keys = [
      '7',
      '8',
      '9',
      '4',
      '5',
      '6',
      '1',
      '2',
      '3',
      'backspace',
      '0',
      ',',
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.4,
          children: keys.map((key) {
            return OutlinedButton(
              onPressed: () => _press(key),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: const RoundedRectangleBorder(),
              ),
              child: key == 'backspace'
                  ? const Icon(Icons.backspace_outlined, size: 18)
                  : Text(key, style: const TextStyle(fontSize: 17)),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _press('clear'),
              icon: const Icon(Icons.clear_all, size: 18),
              label: const Text('Effacer'),
            ),
          ),
        ),
      ],
    );
  }
}
