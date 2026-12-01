import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../models/models.dart';
import '../auth/auth_pages.dart';
import '../client/home_page.dart' show NotificationBell;

class _Item {
  final String path, label;
  final IconData icon;
  final bool adminOnly;
  const _Item(this.path, this.label, this.icon, {this.adminOnly = false});
}

const _items = [
  _Item('/admin', 'Tableau de bord', Icons.space_dashboard_outlined),
  _Item('/admin/members', 'Membres', Icons.people_outline_rounded),
  _Item('/admin/loans', 'Crédits', Icons.request_quote_outlined),
  _Item('/admin/transactions', 'Opérations', Icons.swap_vert_rounded),
  _Item('/admin/products', 'Produits de crédit', Icons.inventory_2_outlined, adminOnly: true),
  _Item('/admin/broadcast', 'Annonces', Icons.campaign_outlined),
  _Item('/admin/profile', 'Mon profil', Icons.person_outline_rounded),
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
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final sidebar = _Sidebar(selected: _index, onSelect: (path) {
      if (!wide) Navigator.of(context).pop();
      context.go(path);
    });

    if (wide) {
      return Scaffold(
        body: Row(children: [
          SizedBox(width: 260, child: sidebar),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_items[_index].label),
        actions: const [NotificationBell(), SizedBox(width: 8)],
      ),
      drawer: Drawer(backgroundColor: AppColors.surface, child: sidebar),
      body: child,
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
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 20),
            child: Row(children: [
              const BrandMark(size: 36),
              const SizedBox(width: 10),
              const Expanded(child: Text('Goma Cash', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
              if (MediaQuery.sizeOf(context).width >= 960) const NotificationBell(),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final (i, item) in _items.indexed)
                  if (!item.adminOnly || p.isAdmin)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: ListTile(
                        dense: true,
                        selected: i == selected,
                        selectedTileColor: AppColors.primary.withValues(alpha: 0.08),
                        selectedColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        leading: Icon(item.icon, size: 21),
                        title: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        onTap: () => onSelect(item.path),
                      ),
                    ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: Avatar(name: p.displayName, url: p.avatarUrl, size: 36),
            title: Text(p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: Text(roleLabels[p.role]!, style: const TextStyle(fontSize: 12)),
            trailing: IconButton(
              tooltip: 'Se déconnecter',
              icon: const Icon(Icons.logout_rounded, size: 20),
              onPressed: () => AppSession.instance.signOut(),
            ),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

/// En-tête de page pour l'espace admin (titre + actions), masqué sur mobile où l'AppBar suffit.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.title, required this.child, this.actions = const [], this.scroll = true});
  final String title;
  final Widget child;
  final List<Widget> actions;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final pad = EdgeInsets.symmetric(horizontal: wide ? 32 : 16);
    final header = Padding(
      padding: pad.copyWith(top: wide ? 28 : 12, bottom: 16),
      child: Row(children: [
        if (wide)
          Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)))
        else
          const Spacer(),
        ...actions,
      ]),
    );
    return Material(
      color: AppColors.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide || actions.isNotEmpty) header,
        Expanded(
          child: scroll
              ? SingleChildScrollView(padding: pad.copyWith(bottom: 32), child: child)
              : Padding(padding: pad, child: child),
        ),
      ]),
    );
  }
}
