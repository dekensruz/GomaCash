import 'package:flutter/material.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'admin_shell.dart';

double _n(dynamic v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse(v.toString()) ?? 0);

class CashPage extends StatelessWidget {
  const CashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      subtitle: 'Ouvrez votre caisse avant les opérations en espèces, puis clôturez-la en fin de journée.',
      child: AsyncView<(Map<String, dynamic>?, List<Map<String, dynamic>>)>(
        load: () async => (await Api.cashSummary(), await Api.cashSessions()),
        builder: (context, d, _) {
          final (summary, sessions) = d;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (summary == null) const _OpenCash() else _OpenSession(summary: summary),
              SectionTitle(
                'Historique des caisses',
                trailing: CountPill(sessions.length, subtle: true, color: AppColors.primary),
              ),
              if (sessions.isEmpty)
                const AppCard(
                  child: EmptyState(icon: Icons.history_rounded, title: 'Aucune session de caisse'),
                )
              else
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, s) in sessions.indexed) ...[if (i > 0) const Divider(), _SessionRow(s: s)],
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

class _OpenCash extends StatefulWidget {
  const _OpenCash();
  @override
  State<_OpenCash> createState() => _OpenCashState();
}

class _OpenCashState extends State<_OpenCash> {
  final _cdf = TextEditingController(text: '0');
  final _usd = TextEditingController(text: '0');
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(Icons.lock_rounded, color: AppColors.muted, size: 48),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Votre caisse est fermée', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      SizedBox(height: 2),
                      Text('Comptez le fonds de caisse puis ouvrez-la pour encaisser.', style: TextStyle(color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    controller: _usd,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Fonds initial USD', suffixText: '\$'),
                    validator: optionalAmountField,
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    controller: _cdf,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Fonds initial CDF', suffixText: 'FC'),
                    validator: optionalAmountField,
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: BusyButton(
                    label: 'Ouvrir la caisse',
                    icon: Icons.lock_open_rounded,
                    onPressed: () async {
                      if (!_form.currentState!.validate()) return;
                      await runAction(
                        context,
                        () => Api.openCash(parseAmount(_cdf.text), parseAmount(_usd.text)),
                        success: 'Caisse ouverte',
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OpenSession extends StatelessWidget {
  const _OpenSession({required this.summary});
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final s = Map<String, dynamic>.from(summary['session']);
    final t = Map<String, dynamic>.from(summary['totals']);
    final opened = DateTime.parse(s['opened_at']);
    final me = AppSession.instance.profile!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const StatusChip('Caisse ouverte', color: Color(0xFF6EE7B7)),
                  Text('depuis ${dateTime(opened)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.7))),
                ],
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth > 700 ? 2 : 1;
                  final w = (c.maxWidth - (cols - 1) * 16) / cols;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final cur in ['USD', 'CDF'])
                        SizedBox(
                          width: w,
                          child: _CurrencyBlock(
                            currency: cur,
                            opening: _n(s['opening_${cur.toLowerCase()}']),
                            totals: Map<String, dynamic>.from(t[cur] ?? {}),
                            expected: _n(summary['expected_${cur.toLowerCase()}']),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.navy,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => _close(context),
                    icon: const Icon(Icons.lock_rounded, size: 18),
                    label: const Text('Clôturer la caisse'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => exportCashSheet(context, summary),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('Fiche de caisse'),
                  ),
                ],
              ),
            ],
          ),
        ),
        SectionTitle(
          'Opérations en espèces de la session',
          trailing: CountPill(
            _n(t['USD']?['count']).toInt() + _n(t['CDF']?['count']).toInt(),
            subtle: true,
            color: AppColors.primary,
          ),
        ),
        AsyncView<List<Txn>>(
          load: () => Api.cashTransactions(me.id, opened, null),
          builder: (context, txns, _) => txns.isEmpty
              ? const AppCard(
                  child: EmptyState(
                    icon: Icons.point_of_sale_rounded,
                    title: 'Aucune opération',
                    message: 'Les dépôts, retraits et remboursements en espèces apparaîtront ici.',
                  ),
                )
              : AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    children: [
                      for (final (i, x) in txns.indexed) ...[
                        if (i > 0) const Divider(indent: 56),
                        TxnTile(
                          type: x.type,
                          title: '${x.member?['full_name'] ?? ''} — ${txTypeLabels[x.type]}',
                          subtitle: '${x.reference} · ${dateTime(x.createdAt)}',
                          amount: x.amount,
                          currency: x.currency,
                          credit: x.type != 'withdrawal',
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _close(BuildContext context) async {
    final expectedUsd = _n(summary['expected_usd']);
    final expectedCdf = _n(summary['expected_cdf']);
    final usd = TextEditingController(text: expectedUsd.toStringAsFixed(2));
    final cdf = TextEditingController(text: expectedCdf.toStringAsFixed(0));
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) {
          final dUsd = parseAmount(usd.text) - expectedUsd;
          final dCdf = parseAmount(cdf.text) - expectedCdf;
          Widget diff(double d, String cur) => Text(
            d == 0 ? 'Aucun écart' : 'Écart : ${d > 0 ? '+' : ''}${money(d, cur)}',
            style: TextStyle(color: d == 0 ? AppColors.success : AppColors.danger, fontWeight: FontWeight.w700, fontSize: 12.5),
          );
          return AlertDialog(
            title: const Text('Clôturer la caisse'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Saisissez les montants réellement comptés.', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: usd,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'USD compté', helperText: 'Attendu : ${money(expectedUsd, 'USD')}'),
                  ),
                  const SizedBox(height: 4),
                  diff(dUsd, 'USD'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cdf,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'CDF compté', helperText: 'Attendu : ${money(expectedCdf, 'CDF')}'),
                  ),
                  const SizedBox(height: 4),
                  diff(dCdf, 'CDF'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    decoration: const InputDecoration(labelText: 'Observation (facultatif)'),
                  ),
                  if (dUsd != 0 || dCdf != 0) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Les administrateurs seront alertés de l\'écart.',
                      style: TextStyle(color: AppColors.warning, fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Clôturer'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !context.mounted) return;
    await runAction(
      context,
      () => Api.closeCash(parseAmount(cdf.text), parseAmount(usd.text), note.text.trim().isEmpty ? null : note.text.trim()),
      success: 'Caisse clôturée',
    );
  }
}

class _CurrencyBlock extends StatelessWidget {
  const _CurrencyBlock({required this.currency, required this.opening, required this.totals, required this.expected});
  final String currency;
  final double opening, expected;
  final Map<String, dynamic> totals;

  @override
  Widget build(BuildContext context) {
    Widget row(String k, String v, {Color? c}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13)),
          ),
          Text(
            v,
            style: TextStyle(color: c ?? Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Solde théorique $currency',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            money(expected, currency),
            style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -1),
          ),
          const SizedBox(height: 10),
          row('Fonds initial', money(opening, currency)),
          row('Dépôts', '+${money(_n(totals['deposits']), currency)}', c: const Color(0xFF6EE7B7)),
          row('Remboursements', '+${money(_n(totals['repayments']), currency)}', c: const Color(0xFF6EE7B7)),
          row('Retraits', '−${money(_n(totals['cash_out']), currency)}', c: const Color(0xFFFFB4C0)),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.s});
  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final closed = s['closed_at'] != null;
    final dUsd = closed ? _n(s['counted_usd']) - _n(s['expected_usd']) : 0.0;
    final dCdf = closed ? _n(s['counted_cdf']) - _n(s['expected_cdf']) : 0.0;
    final gap = dUsd != 0 || dCdf != 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      leading: IconTile(
        closed ? Icons.lock_rounded : Icons.lock_open_rounded,
        color: !closed ? AppColors.success : (gap ? AppColors.danger : AppColors.muted),
      ),
      title: Text(s['agent']?['full_name'] ?? '—', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        '${dateTime(DateTime.parse(s['opened_at']))}${closed ? ' → ${dateTime(DateTime.parse(s['closed_at']))}' : ' · en cours'}',
        style: const TextStyle(fontSize: 12.5),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (closed)
            gap
                ? StatusChip('Écart ${dUsd != 0 ? money(dUsd, 'USD') : money(dCdf, 'CDF')}', color: AppColors.danger)
                : const StatusChip('Équilibrée', color: AppColors.success),
          IconButton(
            tooltip: 'Fiche PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined, color: AppColors.muted),
            onPressed: () => runAction(context, () async {
              final summary = await Api.cashSummary(s['id']);
              if (summary != null && context.mounted) await exportCashSheet(context, summary);
            }),
          ),
        ],
      ),
    );
  }
}

/// Fiche de caisse PDF (session ouverte ou clôturée).
Future<void> exportCashSheet(BuildContext context, Map<String, dynamic> summary) async {
  await runAction(context, () async {
    final s = Map<String, dynamic>.from(summary['session']);
    final t = Map<String, dynamic>.from(summary['totals']);
    final opened = DateTime.parse(s['opened_at']);
    final closed = s['closed_at'] == null ? null : DateTime.parse(s['closed_at']);
    final txns = await Api.cashTransactions(s['agent_id'], opened, closed);
    List<Object?> line(String label, String key) => [
      label,
      Exporter.m(_n(t['USD']?[key]), 'USD'),
      Exporter.m(_n(t['CDF']?[key]), 'CDF'),
    ];
    await Exporter.pdf(
      filename: 'fiche_caisse_${Exporter.stamp()}',
      title: 'Fiche de caisse',
      subtitle:
          '${summary['agent_name']} · ouverte le ${dateTime(opened)}${closed != null ? ' · clôturée le ${dateTime(closed)}' : ' · en cours'}',
      kpis: [
        PdfKpi('Solde théorique USD', Exporter.m(_n(summary['expected_usd']), 'USD')),
        PdfKpi('Solde théorique CDF', Exporter.m(_n(summary['expected_cdf']), 'CDF')),
        if (closed != null) ...[
          PdfKpi(
            'Compté USD',
            Exporter.m(_n(s['counted_usd']), 'USD'),
            'Écart ${Exporter.m(_n(s['counted_usd']) - _n(s['expected_usd']), 'USD')}',
          ),
          PdfKpi(
            'Compté CDF',
            Exporter.m(_n(s['counted_cdf']), 'CDF'),
            'Écart ${Exporter.m(_n(s['counted_cdf']) - _n(s['expected_cdf']), 'CDF')}',
          ),
        ],
      ],
      sections: [
        PdfSection(
          'Récapitulatif',
          ['', 'USD', 'CDF'],
          [
            ['Fonds initial', Exporter.m(_n(s['opening_usd']), 'USD'), Exporter.m(_n(s['opening_cdf']), 'CDF')],
            line('Dépôts', 'deposits'),
            line('Remboursements', 'repayments'),
            line('Total entrées', 'cash_in'),
            line('Retraits (sorties)', 'cash_out'),
            ['Solde théorique', Exporter.m(_n(summary['expected_usd']), 'USD'), Exporter.m(_n(summary['expected_cdf']), 'CDF')],
          ],
          rightAligned: {1, 2},
        ),
        PdfSection(
          'Opérations',
          ['Heure', 'Référence', 'Membre', 'Opération', 'Montant'],
          [
            for (final x in txns.reversed)
              [
                dateTime(x.createdAt),
                x.reference,
                x.member?['full_name'] ?? '',
                txTypeLabels[x.type],
                '${x.type == 'withdrawal' ? '-' : '+'}${Exporter.m(x.amount, x.currency)}',
              ],
          ],
          rightAligned: {4},
        ),
        if ((s['note'] ?? '').toString().isNotEmpty)
          PdfSection(
            'Observation',
            [''],
            [
              [s['note']],
            ],
          ),
      ],
    );
  }, success: 'Fiche de caisse exportée');
}
