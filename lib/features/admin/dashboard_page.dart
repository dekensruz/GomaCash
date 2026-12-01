import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import 'admin_shell.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Tableau de bord',
      child: AsyncView<(Map<String, dynamic>, List<Map<String, dynamic>>)>(
        load: () async => (await Api.dashboard(), await Api.overdueInstallments()),
        builder: (context, data, _) {
          final s = data.$1;
          final overdue = data.$2;
          num n(String k) => (s[k] as num?) ?? 0;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 1000 ? 4 : (c.maxWidth > 560 ? 2 : 1);
              final w = (c.maxWidth - (cols - 1) * 12) / cols;
              final cards = [
                _Stat('Membres actifs', '${n('members_active')}', Icons.people_outline_rounded,
                    sub: '${n('members_pending')} en attente de validation',
                    onTap: () => context.go('/admin/members')),
                _Stat('Épargne collectée', money(n('savings_usd'), 'USD'), Icons.savings_outlined,
                    sub: money(n('savings_cdf'), 'CDF')),
                _Stat('Encours de crédit', money(n('outstanding_usd'), 'USD'), Icons.account_balance_wallet_outlined,
                    sub: '${n('loans_active')} crédits · ${money(n('outstanding_cdf'), 'CDF')}',
                    onTap: () => context.go('/admin/loans')),
                _Stat('Impayés', money(n('overdue_usd'), 'USD'), Icons.warning_amber_rounded,
                    sub: '${n('overdue_count')} crédits en retard · ${money(n('overdue_cdf'), 'CDF')}',
                    color: AppColors.danger),
              ];
              return Wrap(spacing: 12, runSpacing: 12, children: [for (final c in cards) SizedBox(width: w, child: c)]);
            }),
            const SizedBox(height: 12),
            if (n('loans_pending') > 0 || n('loans_approved') > 0 || n('members_pending') > 0)
              PaddedCard(
                child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Icon(Icons.task_alt_rounded, color: AppColors.warning),
                  const Text('À traiter :', style: TextStyle(fontWeight: FontWeight.w700)),
                  if (n('loans_pending') > 0)
                    ActionChip(
                        label: Text('${n('loans_pending')} demande(s) de crédit'), onPressed: () => context.go('/admin/loans')),
                  if (n('loans_approved') > 0)
                    ActionChip(
                        label: Text('${n('loans_approved')} crédit(s) à décaisser'), onPressed: () => context.go('/admin/loans')),
                  if (n('members_pending') > 0)
                    ActionChip(
                        label: Text('${n('members_pending')} adhésion(s)'), onPressed: () => context.go('/admin/members')),
                ]),
              ),
            const SectionTitle('Activité des 6 derniers mois (USD)'),
            PaddedCard(
              padding: const EdgeInsets.fromLTRB(12, 20, 20, 12),
              child: SizedBox(height: 260, child: _MonthlyChart(months: List<Map<String, dynamic>>.from(s['monthly'] ?? []))),
            ),
            const SectionTitle('Échéances en retard'),
            if (overdue.isEmpty)
              const PaddedCard(child: Text('Aucun retard 🎉', style: TextStyle(color: AppColors.muted)))
            else
              Card(
                child: Column(children: [
                  for (final o in overdue.take(15))
                    ListTile(
                      onTap: () => context.go('/admin/loans/${o['loan']['id']}'),
                      title: Text(o['loan']['member']?['full_name'] ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          '${o['loan']['loan_number']} · échéance n°${o['number']} du ${dateShort(DateTime.parse(o['due_date']))}'),
                      trailing: Text(
                        money((o['amount_due'] as num) - (o['amount_paid'] as num), o['loan']['currency']),
                        style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                      ),
                    ),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon, {this.sub, this.color = AppColors.primary, this.onTap});
  final String label, value;
  final String? sub;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PaddedCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w500))),
          Icon(icon, color: color, size: 20),
        ]),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        ),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(sub!, style: const TextStyle(color: AppColors.muted, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ]),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.months});
  final List<Map<String, dynamic>> months;

  static const _months = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'];

  @override
  Widget build(BuildContext context) {
    double v(Map m, String k) => ((m[k] as num?) ?? 0).toDouble();
    final series = [
      ('deposits_usd', 'Dépôts', AppColors.primary),
      ('disbursed_usd', 'Décaissements', AppColors.accent),
      ('repayments_usd', 'Remboursements', AppColors.info),
    ];
    return Column(children: [
      Expanded(
        child: BarChart(BarChartData(
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (value, meta) => Text(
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
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_months[m - 1], style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (final (i, m) in months.indexed)
              BarChartGroupData(x: i, barsSpace: 3, barRods: [
                for (final s in series)
                  BarChartRodData(
                    toY: v(m, s.$1),
                    color: s.$3,
                    width: 10,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
              ]),
          ],
        )),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 16, children: [
        for (final s in series)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: s.$3, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 6),
            Text(s.$2, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
      ]),
    ]);
  }
}
