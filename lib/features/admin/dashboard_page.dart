import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import 'admin_shell.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile!;
    return AdminPage(
      subtitle: 'Bonjour ${p.firstName}, voici l\'activité de Goma Cash aujourd\'hui.',
      actions: [
        HeaderButton(label: 'Caisse', icon: Icons.point_of_sale_rounded, onPressed: () => context.go('/admin/cash')),
        HeaderButton(label: 'Rapports', icon: Icons.insights_rounded, primary: true, onPressed: () => context.go('/admin/stats')),
      ],
      child: AsyncView<(Map<String, dynamic>, List<Map<String, dynamic>>)>(
        load: () async => (await Api.dashboard(), await Api.overdueInstallments()),
        builder: (context, data, _) {
          final s = data.$1;
          final overdue = data.$2;
          num n(String k) => (s[k] as num?) ?? 0;
          final tasks = [
            (Icons.person_add_alt_1_rounded, AppColors.primary, 'Adhésions à valider', n('members_pending'), '/admin/members'),
            (Icons.assignment_rounded, AppColors.warning, 'Demandes de crédit', n('loans_pending'), '/admin/loans'),
            (Icons.account_balance_rounded, AppColors.info, 'Crédits à décaisser', n('loans_approved'), '/admin/loans'),
            (Icons.warning_amber_rounded, AppColors.danger, 'Crédits en retard', n('overdue_count'), '/admin/loans'),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResponsiveGrid(
                minWidth: 240,
                children: [
                  KpiCard(
                    label: 'Épargne collectée',
                    value: money(n('savings_usd'), 'USD'),
                    sub: money(n('savings_cdf'), 'CDF'),
                    icon: Icons.account_balance_wallet_rounded,
                  ),
                  KpiCard(
                    label: 'Encours de crédit',
                    value: money(n('outstanding_usd'), 'USD'),
                    sub: '${n('loans_active')} crédits · ${money(n('outstanding_cdf'), 'CDF')}',
                    icon: Icons.trending_up_rounded,
                    color: AppColors.info,
                    onTap: () => context.go('/admin/loans'),
                  ),
                  KpiCard(
                    label: 'Impayés',
                    value: money(n('overdue_usd'), 'USD'),
                    sub: money(n('overdue_cdf'), 'CDF'),
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.danger,
                  ),
                  KpiCard(
                    label: 'Membres actifs',
                    value: '${n('members_active')}',
                    sub: '${n('members_pending')} en attente',
                    icon: Icons.people_rounded,
                    color: AppColors.success,
                    onTap: () => context.go('/admin/members'),
                  ),
                ],
              ),
              const SectionTitle('À traiter'),
              ResponsiveGrid(
                minWidth: 240,
                children: [
                  for (final (icon, color, label, count, path) in tasks)
                    AppCard(
                      onTap: () => context.go(path),
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          IconTile(icon, color: color, size: 42),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          count > 0
                              ? CountPill(count.toInt(), color: color)
                              : const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
                        ],
                      ),
                    ),
                ],
              ),
              const SectionTitle('Activité des 6 derniers mois (USD)'),
              AppCard(
                padding: const EdgeInsets.fromLTRB(12, 22, 22, 14),
                child: SizedBox(height: 280, child: MonthlyBars(months: List<Map<String, dynamic>>.from(s['monthly'] ?? []))),
              ),
              SectionTitle('Échéances en retard', trailing: CountPill(overdue.length, subtle: true)),
              if (overdue.isEmpty)
                const AppCard(
                  child: EmptyState(
                    icon: Icons.celebration_rounded,
                    title: 'Aucun retard',
                    message: 'Tous les remboursements sont à jour.',
                  ),
                )
              else
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, o) in overdue.take(12).indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                          onTap: () => context.go('/admin/loans/${o['loan']['id']}'),
                          leading: Avatar(name: o['loan']['member']?['full_name'] ?? '?', size: 38),
                          title: Text(
                            o['loan']['member']?['full_name'] ?? '—',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${o['loan']['loan_number']} · échéance n°${o['number']} · ${dateShort(DateTime.parse(o['due_date']))}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          trailing: Text(
                            money((o['amount_due'] as num) - (o['amount_paid'] as num), o['loan']['currency']),
                            style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Grille responsive : autant de colonnes que la largeur le permet.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minWidth = 260});
  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = (c.maxWidth / minWidth).floor().clamp(1, children.length);
        final w = (c.maxWidth - (cols - 1) * 14) / cols;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [for (final ch in children) SizedBox(width: w, child: ch)],
        );
      },
    );
  }
}

class MonthlyBars extends StatelessWidget {
  const MonthlyBars({super.key, required this.months});
  final List<Map<String, dynamic>> months;

  static const monthNames = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'];

  @override
  Widget build(BuildContext context) {
    double v(Map m, String k) => ((m[k] as num?) ?? 0).toDouble();
    final series = [
      ('deposits_usd', 'Dépôts', AppColors.primary),
      ('disbursed_usd', 'Décaissements', AppColors.accent),
      ('repayments_usd', 'Remboursements', AppColors.navy),
    ];
    return Column(
      children: [
        Expanded(
          child: BarChart(
            BarChartData(
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppColors.navy,
                  getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                    '${series[ri].$2}\n${money(rod.toY, 'USD')}',
                    const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) => value == meta.max && value != 0
                        ? const SizedBox.shrink()
                        : Text(
                            value >= 1000 ? '${(value / 1000).toStringAsFixed(0)}k' : value.toStringAsFixed(0),
                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= months.length) return const SizedBox.shrink();
                      final m = int.parse((months[i]['month'] as String).split('-')[1]);
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(monthNames[m - 1], style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (final (i, m) in months.indexed)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      for (final s in series)
                        BarChartRodData(
                          toY: v(m, s.$1),
                          color: s.$3,
                          width: 11,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Legend(items: [for (final s in series) (s.$2, s.$3)]),
      ],
    );
  }
}

class Legend extends StatelessWidget {
  const Legend({super.key, required this.items});
  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 18,
    runSpacing: 6,
    children: [
      for (final (label, color) in items)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.body, fontWeight: FontWeight.w500),
            ),
          ],
        ),
    ],
  );
}
