import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/modals.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'pay_sheet.dart';

class SavingsPage extends StatefulWidget {
  const SavingsPage({super.key});
  @override
  State<SavingsPage> createState() => _SavingsPageState();
}

class _SavingsPageState extends State<SavingsPage> {
  String? _selected;
  final _pages = PageController(viewportFraction: 0.92);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Épargne'), titleSpacing: 20),
      body: AsyncView<List<SavingsAccount>>(
        load: Api.accounts,
        builder: (context, accounts, reload) {
          if (accounts.isEmpty) {
            return const EmptyState(
              icon: LucideIcons.wallet,
              title: 'Aucun compte',
              message: 'Vos comptes seront ouverts après validation.',
            );
          }
          final acc = accounts.firstWhere((a) => a.id == _selected, orElse: () => accounts.first);
          return RefreshIndicator(
            onRefresh: reload,
            child: AsyncView<List<Txn>>(
              key: ValueKey(acc.id),
              load: () => Api.transactions(accountId: acc.id, limit: 100),
              builder: (context, txns, _) => Constrained(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  children: [
                    SizedBox(
                      height: 200,
                      child: PageView(
                        controller: _pages,
                        padEnds: false,
                        onPageChanged: (i) => setState(() => _selected = accounts[i].id),
                        children: [
                          for (final a in accounts)
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: AccountCard(account: a),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => showPaySheet(context, account: acc),
                            icon: const Icon(LucideIcons.plus),
                            label: const Text('Déposer'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => exportStatement(context, acc),
                            icon: const Icon(LucideIcons.download, size: 20),
                            label: const Text('Relevé'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(12)),
                      child: const Row(
                        children: [
                          Icon(LucideIcons.store, size: 18, color: AppColors.info),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Les retraits se font au guichet de votre agence.',
                              style: TextStyle(color: AppColors.info, fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SectionTitle('Historique'),
                    if (txns.isEmpty)
                      const AppCard(
                        child: EmptyState(icon: LucideIcons.receiptText, title: 'Aucune opération'),
                      )
                    else
                      ..._grouped(context, txns),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _grouped(BuildContext context, List<Txn> txns) {
    final groups = <String, List<Txn>>{};
    for (final t in txns) {
      groups.putIfAbsent(dateShort(t.createdAt), () => []).add(t);
    }
    return [
      for (final e in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Text(
            e.key.toUpperCase(),
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.8),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final (i, t) in e.value.indexed) ...[
                if (i > 0) const Divider(indent: 56),
                TxnTile(
                  type: t.type,
                  title: t.description ?? txTypeLabels[t.type]!,
                  subtitle: '${TimeOfDayFormat.hm(t.createdAt)} · ${methodLabels[t.method]}',
                  amount: t.amount,
                  currency: t.currency,
                  credit: t.isCredit,
                  onTap: () => showTxnDetails(context, t),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }
}

class TimeOfDayFormat {
  static String hm(DateTime d) {
    final l = d.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }
}

/// Carte d'épargne façon carte bancaire.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account});
  final SavingsAccount account;

  @override
  Widget build(BuildContext context) {
    final usd = account.currency == 'USD';
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: usd
            ? AppColors.heroGradient
            : const LinearGradient(
                colors: [Color(0xFF0C4A6E), Color(0xFF0EA5E9)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        boxShadow: [
          BoxShadow(
            color: (usd ? AppColors.navy : const Color(0xFF0C4A6E)).withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Épargne ${account.currency}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Icon(LucideIcons.nfc, color: Colors.white.withValues(alpha: 0.7)),
            ],
          ),
          const Spacer(),
          Text(
            money(account.balance, account.currency),
            style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.2),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                account.accountNumber,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), letterSpacing: 1.6, fontSize: 13),
              ),
              const Spacer(),
              Text(
                AppSession.instance.profile?.displayName.toUpperCase() ?? '',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11.5, letterSpacing: 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void showTxnDetails(BuildContext context, Txn t) {
  showAppSheet(
    context,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: IconTile(txIcon(t.type), color: txColor(t.type), size: 60)),
          const SizedBox(height: 16),
          Text(
            '${t.isCredit ? '+' : '−'}${money(t.amount, t.currency)}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
              color: t.isCredit ? AppColors.success : AppColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Center(child: StatusChip(txTypeLabels[t.type]!, color: txColor(t.type))),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                InfoRow('Référence', t.reference),
                InfoRow('Date', dateTime(t.createdAt)),
                InfoRow('Moyen', methodLabels[t.method]!),
                if (t.description != null) InfoRow('Libellé', t.description!),
                if (t.balanceAfter != null) InfoRow('Solde après', money(t.balanceAfter, t.currency), bold: true),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Relevé de compte (PDF ou Excel) sur une période choisie.
Future<void> exportStatement(BuildContext context, SavingsAccount acc, {String? memberName}) async {
  final now = DateTime.now();
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2024),
    lastDate: now,
    initialDateRange: DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
    helpText: 'Période du relevé',
  );
  if (range == null || !context.mounted) return;
  final format = await chooseExportFormat(context, subtitle: 'Du ${dateShort(range.start)} au ${dateShort(range.end)}');
  if (format == null || !context.mounted) return;

  await runAction(context, () async {
    final txns = (await Api.transactionsBetween(range.start, range.end, accountId: acc.id)).reversed.toList();
    final name = memberName ?? AppSession.instance.profile?.displayName ?? '';
    final file = 'releve_${acc.accountNumber}_${Exporter.stamp()}';
    final credit = txns.where((t) => t.isCredit).fold<double>(0, (s, t) => s + t.amount);
    final debit = txns.where((t) => !t.isCredit).fold<double>(0, (s, t) => s + t.amount);
    if (format == 'csv') {
      await Exporter.csv(
        file,
        ['Date', 'Référence', 'Opération', 'Libellé', 'Moyen', 'Débit', 'Crédit', 'Solde'],
        [
          for (final t in txns)
            [
              dateTime(t.createdAt),
              t.reference,
              txTypeLabels[t.type],
              t.description ?? '',
              methodLabels[t.method],
              t.isCredit ? null : t.amount,
              t.isCredit ? t.amount : null,
              t.balanceAfter,
            ],
        ],
      );
    } else {
      await Exporter.pdf(
        filename: file,
        title: 'Relevé de compte ${acc.currency}',
        subtitle: '$name · ${acc.accountNumber} · du ${dateShort(range.start)} au ${dateShort(range.end)}',
        kpis: [
          PdfKpi('Solde actuel', Exporter.m(acc.balance, acc.currency)),
          PdfKpi('Total crédits', Exporter.m(credit, acc.currency)),
          PdfKpi('Total débits', Exporter.m(debit, acc.currency)),
        ],
        sections: [
          PdfSection(
            'Opérations',
            ['Date', 'Référence', 'Opération', 'Débit', 'Crédit', 'Solde'],
            [
              for (final t in txns)
                [
                  dateTime(t.createdAt),
                  t.reference,
                  t.description ?? txTypeLabels[t.type],
                  t.isCredit ? '' : Exporter.m(t.amount, t.currency),
                  t.isCredit ? Exporter.m(t.amount, t.currency) : '',
                  t.balanceAfter == null ? '' : Exporter.m(t.balanceAfter, t.currency),
                ],
            ],
            rightAligned: {3, 4, 5},
          ),
        ],
      );
    }
  }, success: 'Relevé exporté');
}

/// Choix du format d'export (PDF / Excel).
Future<String?> chooseExportFormat(BuildContext context, {String? subtitle}) {
  return showAppModal<String>(
    context,
    title: 'Exporter',
    subtitle: subtitle,
    icon: LucideIcons.download,
    builder: (c) => Column(
      children: [
        ModalOption(
          icon: LucideIcons.fileText,
          color: AppColors.danger,
          title: 'PDF',
          subtitle: 'Prêt à imprimer ou à partager',
          onTap: () => Navigator.pop(c, 'pdf'),
        ),
        ModalOption(
          icon: LucideIcons.sheet,
          color: AppColors.success,
          title: 'Excel (CSV)',
          subtitle: 'Pour vos calculs et tableaux',
          onTap: () => Navigator.pop(c, 'csv'),
        ),
      ],
    ),
  );
}
