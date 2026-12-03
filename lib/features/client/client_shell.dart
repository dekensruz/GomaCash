import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../core/notifications.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ClientShell extends StatelessWidget {
  const ClientShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: ListenableBuilder(
        listenable: NotificationCenter.instance,
        builder: (context, _) {
          final nc = NotificationCenter.instance;
          NavigationDestination dest(IconData icon, IconData selected, String label, int count) => NavigationDestination(
            icon: CountBadge(count: count, child: Icon(icon)),
            selectedIcon: CountBadge(count: count, child: Icon(selected)),
            label: label,
          );
          return Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
              destinations: [
                dest(LucideIcons.house, LucideIcons.house, 'Accueil', nc.unread),
                dest(LucideIcons.wallet, LucideIcons.wallet, 'Épargne', 0),
                dest(LucideIcons.handCoins, LucideIcons.handCoins, 'Crédits', nc.count('due_installments')),
                dest(LucideIcons.user, LucideIcons.user, 'Profil', 0),
              ],
            ),
          );
        },
      ),
    );
  }
}
