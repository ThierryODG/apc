import 'package:flutter/material.dart';

import '../../../../core/state/auth_state.dart';
import '../../../communications/presentation/communications_entry_button.dart';

class PosTopbar extends StatelessWidget {
  const PosTopbar({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthState();
    final userName = auth.currentUser?.name ?? 'Utilisateur';
    final userRole = switch (auth.currentUser?.role) {
      'admin' => 'Administrateur',
      'secretary' => 'Secrétariat',
      'accounting' => 'Comptabilité',
      final role => role ?? '',
    };

    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFDDE3EA))),
      ),
      child: Row(
        children: [
          const Spacer(),
          const CommunicationsEntryButton(),
          CircleAvatar(
            radius: 14,
            backgroundColor: const Color(0xFF1E6FD9),
            child: Text(
              userName.isEmpty ? 'U' : userName.substring(0, 1).toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF0B3C6E),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  userRole,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF6B7280), fontSize: 9),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Déconnexion',
            onPressed: auth.logout,
            icon: const Icon(Icons.logout, size: 17, color: Color(0xFF6B7280)),
          ),
        ],
      ),
    );
  }
}
