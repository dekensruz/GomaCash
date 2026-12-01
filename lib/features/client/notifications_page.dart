import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/notifications.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

/// Cloche avec pastille du nombre de notifications non lues (temps réel).
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, this.light = false});
  final bool light;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationCenter.instance,
      builder: (context, _) => IconButton(
        tooltip: 'Notifications',
        style: IconButton.styleFrom(
          backgroundColor: light ? Colors.white.withValues(alpha: 0.12) : AppColors.surface,
          side: light ? null : const BorderSide(color: AppColors.border),
        ),
        onPressed: () => context.push('/notifications'),
        icon: CountBadge(
          count: NotificationCenter.instance.unread,
          child: Icon(Icons.notifications_none_rounded, color: light ? Colors.white : AppColors.text),
        ),
      ),
    );
  }
}

void openNotificationTarget(BuildContext context, Map<String, dynamic> data) {
  final staff = AppSession.instance.profile?.isStaff ?? false;
  final loanId = data['loan_id'];
  final memberId = data['member_id'];
  if (loanId != null) {
    context.push(staff ? '/admin/loans/$loanId' : '/app/loans/$loanId');
  } else if (staff && memberId != null) {
    context.push('/admin/members/$memberId');
  } else if (staff && data['session_id'] != null) {
    context.push('/admin/cash');
  } else if (!staff && (data['transaction_id'] != null || data['payment_id'] != null)) {
    context.go('/app/savings');
  }
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  static (IconData, Color) _style(String type) => switch (type) {
    'transaction' => (Icons.swap_vert_rounded, AppColors.success),
    'payment' => (Icons.phone_iphone_rounded, AppColors.danger),
    'loan' => (Icons.request_quote_rounded, AppColors.primary),
    'reminder' => (Icons.event_rounded, AppColors.info),
    'overdue' || 'staff_overdue' => (Icons.warning_amber_rounded, AppColors.danger),
    'announcement' => (Icons.campaign_rounded, AppColors.warning),
    'account' => (Icons.verified_user_rounded, AppColors.success),
    'staff_member' => (Icons.person_add_alt_1_rounded, AppColors.primary),
    'staff_loan' => (Icons.assignment_rounded, AppColors.warning),
    'staff_payment' => (Icons.payments_rounded, AppColors.success),
    'staff_cash' => (Icons.point_of_sale_rounded, AppColors.danger),
    _ => (Icons.notifications_rounded, AppColors.muted),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton.icon(
            onPressed: () => runAction(context, Api.markAllRead),
            icon: const Icon(Icons.done_all_rounded, size: 18),
            label: const Text('Tout lire'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListenableBuilder(
        listenable: NotificationCenter.instance,
        builder: (context, _) {
          final items = NotificationCenter.instance.items;
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'Aucune notification',
              message: 'Vous êtes à jour.',
            );
          }
          final today = DateTime.now();
          bool isToday(DateTime d) {
            final l = d.toLocal();
            return l.year == today.year && l.month == today.month && l.day == today.day;
          }

          final groups = <(String, List<AppNotification>)>[
            ('Aujourd\'hui', items.where((n) => isToday(n.createdAt)).toList()),
            ('Plus tôt', items.where((n) => !isToday(n.createdAt)).toList()),
          ].where((g) => g.$2.isNotEmpty);

          return Constrained(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                for (final (label, list) in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                    child: Text(
                      label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, n) in list.indexed) ...[
                          if (i > 0) const Divider(indent: 72),
                          _NotifTile(n: n, style: _style(n.type)),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  const _NotifTile({required this.n, required this.style});
  final AppNotification n;
  final (IconData, Color) style;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        if (!n.isRead) Api.markRead(n.id);
        openNotificationTarget(context, n.data);
      },
      child: Container(
        color: n.isRead ? null : AppColors.primarySoft.withValues(alpha: 0.45),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(style.$1, color: style.$2, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: TextStyle(fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800, color: AppColors.text),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(relative(n.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(n.body, style: const TextStyle(color: AppColors.body, height: 1.4, fontSize: 13.5)),
                ],
              ),
            ),
            if (!n.isRead) ...[
              const SizedBox(width: 8),
              Container(
                margin: const EdgeInsets.only(top: 6),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
