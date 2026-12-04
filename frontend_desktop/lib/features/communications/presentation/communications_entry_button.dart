import 'package:flutter/material.dart';

import '../../../core/state/app_preferences.dart';
import '../data/local_communications_service.dart';
import 'communications_screen.dart';

class CommunicationsEntryButton extends StatelessWidget {
  const CommunicationsEntryButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: AppPreferences.localCommunicationsEnabled,
    builder: (context, enabled, _) {
      if (!enabled) return const SizedBox.shrink();
      return AnimatedBuilder(
        animation: LocalCommunicationsService.instance,
        builder: (context, _) {
          final service = LocalCommunicationsService.instance;
          final unread = service.unreadMessageCount;
          final badgeCount = unread + service.pendingApprovalCount;
          return IconButton(
            tooltip:
                'Communication locale${badgeCount == 0 ? '' : ' · $badgeCount notification(s)'}',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CommunicationsScreen(),
              ),
            ),
            icon: Badge(
              isLabelVisible: badgeCount > 0,
              label: Text(badgeCount > 99 ? '99+' : '$badgeCount'),
              backgroundColor: Colors.red,
              textColor: Colors.white,
              child: const Icon(Icons.forum_outlined),
            ),
          );
        },
      );
    },
  );
}
