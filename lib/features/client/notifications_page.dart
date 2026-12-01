import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  static IconData _icon(String type) => switch (type) {
        'transaction' => Icons.swap_vert_rounded,
        'loan' => Icons.request_quote_outlined,
        'reminder' => Icons.event_outlined,
        'overdue' => Icons.warning_amber_rounded,
        'announcement' => Icons.campaign_outlined,
        'account' => Icons.verified_user_outlined,
        _ => Icons.notifications_none_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(onPressed: () => runAction(context, Api.markAllRead), child: const Text('Tout lire')),
          const SizedBox(width: 8),
        ],
      ),
      body: StreamBuilder<List<AppNotification>>(
        stream: Api.notificationsStream(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final items = snap.data!;
          if (items.isEmpty) {
            return const EmptyState(
                icon: Icons.notifications_none_rounded, title: 'Aucune notification', message: 'Vous êtes à jour.');
          }
          return Constrained(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final n = items[i];
                final color = n.type == 'overdue' ? AppColors.danger : AppColors.primary;
                return PaddedCard(
                  onTap: () {
                    if (!n.isRead) Api.markRead(n.id);
                    final loanId = n.data['loan_id'];
                    if (loanId != null) {
                      final staff = AppSession.instance.profile?.isStaff ?? false;
                      context.push(staff ? '/admin/loans/$loanId' : '/app/loans/$loanId');
                    }
                  },
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                      child: Icon(_icon(n.type), color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(
                            child: Text(n.title,
                                style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700)),
                          ),
                          if (!n.isRead)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                            ),
                        ]),
                        const SizedBox(height: 4),
                        Text(n.body, style: const TextStyle(color: AppColors.muted, height: 1.35)),
                        const SizedBox(height: 6),
                        Text(relative(n.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      ]),
                    ),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
