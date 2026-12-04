import 'package:flutter/material.dart';

import 'communications_screen.dart';

class CommunicationsEntryButton extends StatelessWidget {
  const CommunicationsEntryButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Communication locale',
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CommunicationsScreen()),
    ),
    icon: const Icon(Icons.forum_outlined),
  );
}
