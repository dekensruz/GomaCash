import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/notifications.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../auth/auth_pages.dart';
import '../client/notifications_page.dart' show NotificationBell;

class _Item {
  final String path, label;
  final IconData icon, selectedIcon;
  final bool adminOnly;
  final int Function(NotificationCenter nc)? badge;
  const _Item(this.path, this.label, this.icon, this.selectedIcon, {this.adminOnly = false, this.badge});
}

final _items = [
  _Item('/admin', 'Tableau de bord', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
  _Item('/admin/cash', 'Caisse', Icons.point_of_sale_outlined, Icons.point_of_sale_rounded),
  _Item(
    '/admin/members',
    'Membres',
    Icons.people_outline_rounded,
    Icons.people_rounded,
    badge: (nc) => nc.count('pending_members'),
  ),
  _Item(
    '/admin/loans',
    'Crédits',
    Icons.request_quote_outlined,
    Icons.request_quote_rounded,
    badge: (nc) => nc.count('pending_loans') + nc.count('approved_loans'),
  ),
  _Item('/admin/transactions', 'Opérations', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  _Item('/admin/stats', 'Statistiques & rapports', Icons.insights_outlined, Icons.insights_rounded),
  _Item('/admin/products', 'Produits de crédit', Icons.inventory_2_outlined, Icons.inventory_2_rounded, adminOnly: true),
  _Item('/admin/broadcast', 'Annonces', Icons.campaign_outlined, Icons.campaign_rounded),
  _Item('/admin/profile', 'Mon profil', Icons.person_outline_rounded, Icons.person_rounded),
];

class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  int get _index {
    var best = 0;
    for (var i = 0; i < _items.length; i++) {
      final p = _items[i].path;
      if (location == p || (p != '/admin' && location.startsWith(p))) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final sidebar = _Sidebar(
      selected: _index,
      onSelect: (path) {
        if (!wide) Navigator.of(context).pop();
        context.go(path);
      },
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: 268, child: sidebar),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                children: [
                  _TopBar(title: _items[_index].label),
                  const Divider(),
                  Expanded(child: child),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(_items[_index].label, style: const TextStyle(fontSize: 18)),
        leading: Builder(
          builder: (c) => ListenableBuilder(
            listenable: NotificationCenter.instance,
            builder: (_, _) {
              final nc = NotificationCenter.instance;
              final total = _items.fold<int>(0, (s, i) => s + (i.badge?.call(nc) ?? 0));
              return IconButton(
                onPressed: () => Scaffold.of(c).openDrawer(),
                icon: CountBadge(count: total, child: const Icon(Icons.menu_rounded)),
              );
            },
          ),
        ),
        actions: const [NotificationBell(), SizedBox(width: 10)],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider()),
      ),
      drawer: Drawer(backgroundColor: AppColors.surface, child: sidebar),
      body: child,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile!;
    return Container(
      height: 68,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        children: [
          Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          const Spacer(),
          ListenableBuilder(
            listenable: NotificationCenter.instance,
            builder: (context, _) => NotificationCenter.instance.flag('cash_open')
                ? const StatusChip('Caisse ouverte', color: AppColors.success)
                : InkWell(
                    onTap: () => context.go('/admin/cash'),
                    child: const StatusChip('Caisse fermée', color: AppColors.muted),
                  ),
          ),
          const SizedBox(width: 14),
          const NotificationBell(),
          const SizedBox(width: 14),
          Avatar(name: p.displayName, url: p.avatarUrl, size: 36),
          const SizedBox(width: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              Text(roleLabels[p.role]!, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile!;
    return Container(
      color: AppColors.surface,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: NotificationCenter.instance,
          builder: (context, _) {
            final nc = NotificationCenter.instance;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: Align(alignment: Alignment.centerLeft, child: BrandLogo(size: 34)),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final (i, item) in _items.indexed)
                        if (!item.adminOnly || p.isAdmin)
                          _NavTile(
                            item: item,
                            selected: i == selected,
                            count: item.badge?.call(nc) ?? 0,
                            onTap: () => onSelect(item.path),
                          ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      Avatar(name: p.displayName, url: p.avatarUrl, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            Text(roleLabels[p.role]!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Se déconnecter',
                        icon: const Icon(Icons.logout_rounded, size: 20, color: AppColors.muted),
                        onPressed: () => AppSession.instance.signOut(),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.item, required this.selected, required this.count, required this.onTap});
  final _Item item;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? AppColors.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(selected ? item.selectedIcon : item.icon, size: 20, color: selected ? AppColors.primary : AppColors.body),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      fontSize: 14,
                      color: selected ? AppColors.primary : AppColors.body,
                    ),
                  ),
                ),
                CountPill(count),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Page de l'espace admin : contenu centré, actions en haut à droite.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.child, this.title, this.subtitle, this.actions = const [], this.scroll = true});
  final Widget child;
  final String? title;
  final String? subtitle;
  final List<Widget> actions;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final pad = EdgeInsets.symmetric(horizontal: wide ? 28 : 16);
    final hasHeader = subtitle != null || actions.isNotEmpty;
    final header = Padding(
      padding: pad.copyWith(top: wide ? 24 : 16, bottom: 18),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 12,
        spacing: 12,
        children: [
          if (subtitle != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Text(subtitle!, style: const TextStyle(color: AppColors.body, fontSize: 14.5, height: 1.4)),
            )
          else
            const SizedBox.shrink(),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
    final body = ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1320), child: child);
    return Material(
      color: AppColors.bg,
      child: scroll
          ? SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 40, top: hasHeader ? 0 : (wide ? 24 : 16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasHeader) header,
                  Padding(
                    padding: pad,
                    child: Align(alignment: Alignment.topLeft, child: body),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasHeader) header else SizedBox(height: wide ? 24 : 16),
                Expanded(
                  child: Padding(padding: pad, child: body),
                ),
              ],
            ),
    );
  }
}

/// Bouton compact pour les en-têtes de pages admin.
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.label, required this.icon, required this.onPressed, this.primary = false});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    const size = Size(0, 42);
    return primary
        ? FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: size, padding: const EdgeInsets.symmetric(horizontal: 16)),
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          )
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: size, padding: const EdgeInsets.symmetric(horizontal: 14)),
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
  }
}
