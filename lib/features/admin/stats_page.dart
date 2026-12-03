import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'admin_shell.dart';
import 'dashboard_page.dart' show Legend, ResponsiveGrid;

double _n(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0);

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  int _period = 30;
  DateTimeRange? _custom;
  String _currency = 'USD';

  DateTimeRange get _range {
    if (_period == 0 && _custom != null) return _custom!;
    final to = DateTime.now();
    final from = _period == 365 ? DateTime(to.year - 1, to.month, to.day + 1) : to.subtract(Duration(days: _period - 1));
    return DateTimeRange(start: DateTime(from.year, from.month, from.day), end: DateTime(to.year, to.month, to.day));
  }

  String get _label => 'du ${dateShort(_range.start)} au ${dateShort(_range.end)}';

  Future<void> _pickCustom() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: _range,
      helpText: 'Période du rapport',
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _period = 0;
      });
    }
  }

  Future<void> _exportPdf(Map<String, dynamic> s) async {
    await runAction(context, () async {
      final t = Map<String, dynamic>.from(s['totals'] ?? {});
      final pf = Map<String, dynamic>.from(s['portfolio'] ?? {});
      final c = Map<String, dynamic>.from(s['counts'] ?? {});
      List<Object?> row(String label, String key) => [
        label,
        Exporter.m(_n(t['USD']?[key]), 'USD'),
        Exporter.m(_n(t['CDF']?[key]), 'CDF'),
      ];
      final products = List<Map<String, dynamic>>.from(s['by_product'] ?? []);
      final statuses = Map<String, dynamic>.from(s['by_status'] ?? {});
      await Exporter.pdf(
        filename: 'rapport_${Exporter.stamp()}',
        title: 'Rapport d\'activité',
        subtitle: 'Période $_label',
        kpis: [
          PdfKpi('Nouveaux membres', '${c['new_members']}', '${c['members_total']} membres actifs'),
          PdfKpi('Demandes de crédit', '${c['loan_requests']}', '${c['approved']} approuvées · ${c['rejected']} refusées'),
          PdfKpi('Crédits décaissés', '${c['disbursed']}', '${c['completed']} soldés'),
          PdfKpi(
            'Taux de remboursement',
            s['repayment_rate'] == null ? '-' : '${s['repayment_rate']} %',
            'échéances de la période',
          ),
          PdfKpi('Encours USD', Exporter.m(_n(pf['USD']?['outstanding']), 'USD'), 'PAR30 ${_par(pf['USD'])}'),
          PdfKpi('Encours CDF', Exporter.m(_n(pf['CDF']?['outstanding']), 'CDF'), 'PAR30 ${_par(pf['CDF'])}'),
        ],
        sections: [
          PdfSection(
            'Flux de la période',
            ['', 'USD', 'CDF'],
            [
              row('Dépôts', 'deposits'),
              row('Retraits', 'withdrawals'),
              row('Décaissements', 'disbursed'),
              row('Remboursements', 'repaid'),
              row('Frais de dossier', 'fees'),
              row('Via Mobile Money / carte', 'mobile_money'),
              row('En espèces', 'cash'),
            ],
            rightAligned: {1, 2},
          ),
          PdfSection(
            'Portefeuille',
            ['', 'USD', 'CDF'],
            [
              ['Épargne totale', Exporter.m(_n(pf['USD']?['savings']), 'USD'), Exporter.m(_n(pf['CDF']?['savings']), 'CDF')],
              [
                'Encours de crédit',
                Exporter.m(_n(pf['USD']?['outstanding']), 'USD'),
                Exporter.m(_n(pf['CDF']?['outstanding']), 'CDF'),
              ],
              ['Échéances en retard', Exporter.m(_n(pf['USD']?['overdue']), 'USD'), Exporter.m(_n(pf['CDF']?['overdue']), 'CDF')],
              [
                'Portefeuille à risque > 30 j',
                Exporter.m(_n(pf['USD']?['par30']), 'USD'),
                Exporter.m(_n(pf['CDF']?['par30']), 'CDF'),
              ],
            ],
            rightAligned: {1, 2},
          ),
          PdfSection(
            'Crédits par statut',
            ['Statut', 'Nombre'],
            [
              for (final e in statuses.entries) [loanStatusLabels[e.key] ?? e.key, e.value],
            ],
            rightAligned: {1},
          ),
          PdfSection(
            'Décaissements par produit',
            ['Produit', 'Nombre', 'Montant'],
            [
              for (final p in products) [p['name'], p['count'], Exporter.m(_n(p['amount']), p['currency'])],
            ],
            rightAligned: {1, 2},
          ),
        ],
      );
    }, success: 'Rapport PDF exporté');
  }

  String _par(dynamic pf) {
    final out = _n(pf?['outstanding']);
    return out == 0 ? '0 %' : '${(_n(pf?['par30']) / out * 100).toStringAsFixed(1)} %';
  }

  Future<void> _exportJournal() async {
    await runAction(context, () async {
      final txns = await Api.transactionsBetween(_range.start, _range.end);
      await Exporter.csv(
        'journal_${Exporter.stamp()}',
        ['Date', 'Référence', 'Membre', 'N° membre', 'Opération', 'Moyen', 'Devise', 'Montant', 'Solde après', 'Libellé'],
        [
          for (final t in txns)
            [
              dateTime(t.createdAt),
              t.reference,
              t.member?['full_name'],
              t.member?['member_number'],
              txTypeLabels[t.type],
              methodLabels[t.method],
              t.currency,
              t.amount,
              t.balanceAfter,
              t.description,
            ],
        ],
      );
    }, success: 'Journal exporté');
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    return AdminPage(
      subtitle: 'Indicateurs de performance et rapports exportables ($_label).',
      child: AsyncView<Map<String, dynamic>>(
        key: ValueKey('${range.start}-${range.end}'),
        load: () => Api.statsReport(range.start, range.end),
        builder: (context, s, _) {
          final t = Map<String, dynamic>.from(s['totals']?[_currency] ?? {});
          final pf = Map<String, dynamic>.from(s['portfolio']?[_currency] ?? {});
          final c = Map<String, dynamic>.from(s['counts'] ?? {});
          final rate = s['repayment_rate'];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  PillTabs<int>(
                    selected: _period,
                    onChanged: (v) => v == 0 ? _pickCustom() : setState(() => _period = v),
                    items: const [
                      (7, '7 jours', 0),
                      (30, '30 jours', 0),
                      (90, '3 mois', 0),
                      (365, '12 mois', 0),
                      (0, 'Personnalisé', 0),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(minimumSize: const Size(0, 42)),
                        segments: const [
                          ButtonSegment(value: 'USD', label: Text('USD')),
                          ButtonSegment(value: 'CDF', label: Text('CDF')),
                        ],
                        selected: {_currency},
                        onSelectionChanged: (v) => setState(() => _currency = v.first),
                      ),
                      HeaderButton(label: 'Journal Excel', icon: LucideIcons.sheet, onPressed: _exportJournal),
                      HeaderButton(
                        label: 'Rapport PDF',
                        icon: LucideIcons.fileText,
                        primary: true,
                        onPressed: () => _exportPdf(s),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ResponsiveGrid(
                minWidth: 230,
                children: [
                  KpiCard(
                    label: 'Dépôts',
                    value: money(_n(t['deposits']), _currency),
                    icon: LucideIcons.arrowDownLeft,
                    color: AppColors.success,
                    sub: 'dont ${money(_n(t['mobile_money']), _currency)} en ligne',
                  ),
                  KpiCard(
                    label: 'Retraits',
                    value: money(_n(t['withdrawals']), _currency),
                    icon: LucideIcons.arrowUpRight,
                    color: AppColors.warning,
                  ),
                  KpiCard(
                    label: 'Décaissements',
                    value: money(_n(t['disbursed']), _currency),
                    icon: LucideIcons.landmark,
                    sub: '${c['disbursed']} crédit(s)',
                  ),
                  KpiCard(
                    label: 'Remboursements',
                    value: money(_n(t['repaid']), _currency),
                    icon: LucideIcons.circleCheckBig,
                    color: AppColors.info,
                    sub: 'Frais perçus : ${money(_n(t['fees']), _currency)}',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ResponsiveGrid(
                minWidth: 230,
                children: [
                  KpiCard(
                    label: 'Taux de remboursement',
                    value: rate == null ? '—' : '$rate %',
                    icon: LucideIcons.gauge,
                    color: rate == null
                        ? AppColors.muted
                        : (_n(rate) >= 95 ? AppColors.success : (_n(rate) >= 80 ? AppColors.warning : AppColors.danger)),
                    sub: 'échéances dues sur la période',
                  ),
                  KpiCard(
                    label: 'Portefeuille à risque (PAR30)',
                    value: _par(pf),
                    icon: LucideIcons.shieldAlert,
                    color: AppColors.danger,
                    sub: '${money(_n(pf['par30']), _currency)} sur ${money(_n(pf['outstanding']), _currency)}',
                  ),
                  KpiCard(
                    label: 'Nouveaux membres',
                    value: '${c['new_members']}',
                    icon: LucideIcons.userPlus,
                    sub: '${c['members_total']} membres actifs',
                  ),
                  KpiCard(
                    label: 'Demandes de crédit',
                    value: '${c['loan_requests']}',
                    icon: LucideIcons.clipboardList,
                    color: AppColors.warning,
                    sub: '${c['approved']} approuvées · ${c['rejected']} refusées',
                  ),
                ],
              ),
              const SectionTitle('Évolution des flux'),
              AppCard(
                padding: const EdgeInsets.fromLTRB(12, 22, 22, 14),
                child: SizedBox(
                  height: 300,
                  child: _FlowChart(
                    series: List<Map<String, dynamic>>.from(s['series'] ?? []),
                    currency: _currency,
                    unit: s['unit'] ?? 'day',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, cst) {
                  final wide = cst.maxWidth > 900;
                  final pie = _StatusPie(byStatus: Map<String, dynamic>.from(s['by_status'] ?? {}));
                  final products = _ProductsTable(products: List<Map<String, dynamic>>.from(s['by_product'] ?? []));
                  return wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: pie),
                            const SizedBox(width: 14),
                            Expanded(child: products),
                          ],
                        )
                      : Column(children: [pie, const SizedBox(height: 14), products]);
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FlowChart extends StatelessWidget {
  const _FlowChart({required this.series, required this.currency, required this.unit});
  final List<Map<String, dynamic>> series;
  final String currency, unit;

  @override
  Widget build(BuildContext context) {
    final cur = currency.toLowerCase();
    final lines = [
      ('deposits_$cur', 'Dépôts', AppColors.success),
      ('repaid_$cur', 'Remboursements', AppColors.primary),
      ('disbursed_$cur', 'Décaissements', AppColors.accent),
      ('withdrawals_$cur', 'Retraits', AppColors.warning),
    ];
    if (series.isEmpty) return const EmptyState(icon: LucideIcons.chartSpline, title: 'Aucune donnée');
    final fmt = DateFormat(unit == 'month' ? 'MMM yy' : 'd MMM', 'fr');
    final step = (series.length / 6).ceil().clamp(1, 1000);
    return Column(
      children: [
        Expanded(
          child: LineChart(
            LineChartData(
              minY: 0,
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1, dashArray: [4, 4]),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppColors.navy,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${lines[s.barIndex].$2} : ${money(s.y, currency)}',
                        TextStyle(color: lines[s.barIndex].$3, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                  ],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 48,
                    getTitlesWidget: (v, m) => v == m.max && v != 0
                        ? const SizedBox.shrink()
                        : Text(
                            v >= 1000000
                                ? '${(v / 1000000).toStringAsFixed(1)}M'
                                : (v >= 1000 ? '${(v / 1000).toStringAsFixed(0)}k' : v.toStringAsFixed(0)),
                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: step.toDouble(),
                    getTitlesWidget: (v, m) {
                      final i = v.toInt();
                      if (i < 0 || i >= series.length || i % step != 0) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          fmt.format(DateTime.parse(series[i]['period'])),
                          style: const TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [
                for (final (key, _, color) in lines)
                  LineChartBarData(
                    spots: [for (final (i, p) in series.indexed) FlSpot(i.toDouble(), _n(p[key]))],
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: color,
                    barWidth: 2.6,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Legend(items: [for (final l in lines) (l.$2, l.$3)]),
      ],
    );
  }
}

class _StatusPie extends StatelessWidget {
  const _StatusPie({required this.byStatus});
  final Map<String, dynamic> byStatus;

  @override
  Widget build(BuildContext context) {
    final entries = byStatus.entries.where((e) => _n(e.value) > 0).toList();
    final total = entries.fold<double>(0, (s, e) => s + _n(e.value));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Crédits par statut', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            const EmptyState(icon: LucideIcons.chartPie, title: 'Aucun crédit')
          else
            Row(
              children: [
                SizedBox(
                  width: 160,
                  height: 160,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 50,
                          sections: [
                            for (final e in entries)
                              PieChartSectionData(
                                value: _n(e.value),
                                color: StatusChip.loanColor(e.key),
                                radius: 26,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(total.toStringAsFixed(0), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          const Text('crédits', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    children: [
                      for (final e in entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: StatusChip.loanColor(e.key),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(loanStatusLabels[e.key] ?? e.key, style: const TextStyle(color: AppColors.body)),
                              ),
                              Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ProductsTable extends StatelessWidget {
  const _ProductsTable({required this.products});
  final List<Map<String, dynamic>> products;

  @override
  Widget build(BuildContext context) {
    final max = products.fold<double>(0, (m, p) => _n(p['count']) > m ? _n(p['count']) : m);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Décaissements par produit', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 12),
          if (products.isEmpty)
            const Text('Aucun produit', style: TextStyle(color: AppColors.muted))
          else
            for (final p in products)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(p['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        Text(
                          '${p['count']} · ${money(_n(p['amount']), p['currency'])}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: LinearProgressIndicator(value: max == 0 ? 0 : _n(p['count']) / max, minHeight: 6),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
