import 'package:flutter/material.dart';

import '../../core/format.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mon épargne'), titleSpacing: 20),
      body: AsyncView<List<SavingsAccount>>(
        load: Api.accounts,
        builder: (context, accounts, reload) {
          if (accounts.isEmpty) {
            return const EmptyState(icon: Icons.savings_outlined, title: 'Aucun compte', message: 'Vos comptes seront ouverts après validation.');
          }
          final acc = accounts.firstWhere((a) => a.id == _selected, orElse: () => accounts.first);
          return Constrained(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [for (final a in accounts) ButtonSegment(value: a.id, label: Text('Compte ${a.currency}'))],
                  selected: {acc.id},
                  onSelectionChanged: (s) => setState(() => _selected = s.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: PaddedCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(acc.accountNumber, style: const TextStyle(color: AppColors.muted, letterSpacing: 0.5)),
                    const SizedBox(height: 8),
                    Text(money(acc.balance, acc.currency),
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => showPaySheet(context, account: acc),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Déposer via Mobile Money / Carte'),
                    ),
                    const SizedBox(height: 8),
                    const Text('Les retraits se font au guichet de votre agence.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12)),
                  ]),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: SectionTitle('Historique'),
              ),
              Expanded(
                child: AsyncView<List<Txn>>(
                  key: ValueKey(acc.id),
                  load: () => Api.transactions(accountId: acc.id, limit: 100),
                  builder: (context, txns, reload) => txns.isEmpty
                      ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'Aucune opération')
                      : RefreshIndicator(
                          onRefresh: reload,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            itemCount: txns.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, i) {
                              final t = txns[i];
                              return InkWell(
                                onTap: () => _showTxn(context, t),
                                child: TxnTile(
                                  title: t.description ?? txTypeLabels[t.type]!,
                                  subtitle: '${dateTime(t.createdAt)} · ${methodLabels[t.method]}',
                                  amount: t.amount,
                                  currency: t.currency,
                                  credit: t.isCredit,
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }

  void _showTxn(BuildContext context, Txn t) {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${t.isCredit ? '+' : '−'} ${money(t.amount, t.currency)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w800, color: t.isCredit ? AppColors.success : AppColors.text)),
            const SizedBox(height: 4),
            Text(txTypeLabels[t.type]!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 20),
            InfoRow('Référence', t.reference),
            InfoRow('Date', dateTime(t.createdAt)),
            InfoRow('Moyen', methodLabels[t.method]!),
            if (t.description != null) InfoRow('Libellé', t.description!),
            if (t.balanceAfter != null) InfoRow('Solde après', money(t.balanceAfter, t.currency), bold: true),
          ]),
        ),
      ),
    );
  }
}
