import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import '../client/loans_pages.dart';
import 'admin_shell.dart';

const _tabs = [
  ('Demandes', ['pending', 'under_review']),
  ('À décaisser', ['approved']),
  ('En cours', ['active']),
  ('En souffrance', ['defaulted']),
  ('Clôturés', ['completed', 'rejected', 'cancelled']),
];

class AdminLoansPage extends StatefulWidget {
  const AdminLoansPage({super.key});
  @override
  State<AdminLoansPage> createState() => _AdminLoansPageState();
}

class _AdminLoansPageState extends State<AdminLoansPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Crédits',
      scroll: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, t) in _tabs.indexed)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(label: Text(t.$1), selected: _tab == i, onSelected: (_) => setState(() => _tab = i)),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: AsyncView<List<Loan>>(
            key: ValueKey(_tab),
            load: () => Api.loans(statuses: _tabs[_tab].$2),
            builder: (context, loans, reload) => loans.isEmpty
                ? const EmptyState(icon: Icons.inbox_outlined, title: 'Rien ici pour le moment')
                : RefreshIndicator(
                    onRefresh: reload,
                    child: LayoutBuilder(builder: (context, c) {
                      final cols = c.maxWidth > 1100 ? 3 : (c.maxWidth > 700 ? 2 : 1);
                      return GridView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          mainAxisExtent: 150,
                        ),
                        itemCount: loans.length,
                        itemBuilder: (context, i) => LoanCard(
                          loan: loans[i],
                          showMember: true,
                          onTap: () => context.go('/admin/loans/${loans[i].id}'),
                        ),
                      );
                    }),
                  ),
          ),
        ),
      ]),
    );
  }
}

// ======================================================== Dossier de crédit
class AdminLoanDetailPage extends StatelessWidget {
  const AdminLoanDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Dossier de crédit',
      actions: [TextButton.icon(onPressed: () => context.go('/admin/loans'), icon: const Icon(Icons.arrow_back), label: const Text('Crédits'))],
      child: AsyncView(
        load: () async {
          final loan = await Api.loan(id);
          final r = await Future.wait([
            Api.installments(id),
            Api.loanDocuments(id),
            Api.accounts(loan.memberId),
            Api.loans(memberId: loan.memberId),
          ]);
          return (
            loan,
            r[0] as List<Installment>,
            r[1] as List<LoanDocument>,
            r[2] as List<SavingsAccount>,
            r[3] as List<Loan>,
          );
        },
        builder: (context, d, _) {
          final (loan, installments, documents, accounts, history) = d;
          final wide = MediaQuery.sizeOf(context).width >= 1100;
          final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Decision(loan: loan, installments: installments),
            const SizedBox(height: 16),
            LoanSummaryCard(loan: loan),
            DocumentsSection(loan: loan, documents: documents),
          ]);
          final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionTitle('Emprunteur'),
            PaddedCard(
              onTap: () => context.go('/admin/members/${loan.memberId}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(name: loan.memberName, url: loan.member?['avatar_url'], size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(loan.memberName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${loan.member?['member_number']} · ${loan.member?['phone'] ?? ''}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ]),
                const Divider(height: 24),
                for (final a in accounts) InfoRow('Épargne ${a.currency}', money(a.balance, a.currency)),
                if (loan.monthlyIncome != null) InfoRow('Revenu déclaré', money(loan.monthlyIncome, loan.currency)),
                if (loan.monthlyIncome != null && loan.installment != null)
                  InfoRow('Mensualité / revenu', '${(loan.installment! / loan.monthlyIncome! * 100).toStringAsFixed(0)} %',
                      bold: true),
                InfoRow('Crédits antérieurs',
                    '${history.where((h) => h.id != loan.id && h.status == 'completed').length} soldé(s)'),
                InfoRow('Incidents',
                    '${history.where((h) => h.status == 'defaulted').length} en souffrance'),
              ]),
            ),
            if (installments.isNotEmpty) ...[
              const SectionTitle('Échéancier'),
              InstallmentsTable(installments: installments, currency: loan.currency),
            ],
          ]);
          return wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 5, child: left),
                  const SizedBox(width: 24),
                  Expanded(flex: 4, child: right),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, right]);
        },
      ),
    );
  }
}

class _Decision extends StatelessWidget {
  const _Decision({required this.loan, required this.installments});
  final Loan loan;
  final List<Installment> installments;

  Future<String?> _askNote(BuildContext context, String title, {bool required = false}) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(labelText: required ? 'Motif (communiqué au membre)' : 'Note (facultative)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirmer')),
        ],
      ),
    );
    if (ok != true) return null;
    if (required && ctrl.text.trim().isEmpty) return null;
    return ctrl.text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final l = loan;
    final buttons = <Widget>[];

    if (l.isOpenRequest) {
      if (l.status == 'pending') {
        buttons.add(OutlinedButton(
          onPressed: () => runAction(context, () => Api.reviewLoan(l.id, 'under_review', null), success: 'Dossier mis en analyse'),
          child: const Text('Mettre en analyse'),
        ));
      }
      buttons.add(FilledButton.icon(
        onPressed: () async {
          final note = await _askNote(context, 'Approuver le crédit ${l.loanNumber}');
          if (note != null && context.mounted) {
            await runAction(context, () => Api.reviewLoan(l.id, 'approved', note.isEmpty ? null : note), success: 'Crédit approuvé');
          }
        },
        icon: const Icon(Icons.check_rounded),
        label: const Text('Approuver'),
      ));
      buttons.add(OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
        onPressed: () async {
          final note = await _askNote(context, 'Refuser la demande', required: true);
          if (note != null && context.mounted) {
            await runAction(context, () => Api.reviewLoan(l.id, 'rejected', note), success: 'Demande refusée');
          }
        },
        icon: const Icon(Icons.close_rounded),
        label: const Text('Refuser'),
      ));
    }

    if (l.status == 'approved') {
      buttons.add(FilledButton.icon(
        onPressed: () async {
          final date = await showDatePicker(
            context: context,
            helpText: 'Date de la 1re échéance',
            initialDate: DateTime.now().add(const Duration(days: 30)),
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 120)),
          );
          if (date == null || !context.mounted) return;
          if (await confirm(context, 'Décaisser ${money(l.amount, l.currency)} ?',
                  'Le montant sera versé sur le compte d\'épargne ${l.currency} du membre et l\'échéancier sera généré.') &&
              context.mounted) {
            await runAction(context, () => Api.disburseLoan(l.id, date), success: 'Crédit décaissé');
          }
        },
        icon: const Icon(Icons.account_balance_wallet_outlined),
        label: const Text('Décaisser'),
      ));
    }

    if (l.isRepaying) {
      final next = installments.where((i) => i.status != 'paid').firstOrNull;
      buttons.add(FilledButton.icon(
        onPressed: () async {
          final ctrl = TextEditingController(text: next?.remaining.toStringAsFixed(l.currency == 'CDF' ? 0 : 2));
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Encaisser un remboursement'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Reste à payer : ${money(l.remaining, l.currency)}', style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Montant reçu en espèces (${l.currency})'),
                ),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Encaisser')),
              ],
            ),
          );
          if (ok != true || !context.mounted) return;
          if (amountField(ctrl.text) != null) return showMessage(context, 'Montant invalide', error: true);
          await runAction(context, () => Api.staffRepay(l.id, parseAmount(ctrl.text)), success: 'Remboursement enregistré');
        },
        icon: const Icon(Icons.payments_outlined),
        label: const Text('Encaisser'),
      ));
      buttons.add(OutlinedButton.icon(
        onPressed: () async {
          final ctrl = TextEditingController(text: next?.remaining.toStringAsFixed(l.currency == 'CDF' ? 0 : 2));
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Prélever sur l\'épargne'),
              content: TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Montant (${l.currency})'),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Prélever')),
              ],
            ),
          );
          if (ok != true || !context.mounted) return;
          if (amountField(ctrl.text) != null) return showMessage(context, 'Montant invalide', error: true);
          await runAction(context, () => Api.repayFromSavings(l.id, parseAmount(ctrl.text)), success: 'Prélèvement effectué');
        },
        icon: const Icon(Icons.savings_outlined),
        label: const Text('Prélever sur l\'épargne'),
      ));
    }

    if (buttons.isEmpty) return const SizedBox.shrink();
    return PaddedCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Actions', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final b in buttons)
              Theme(
                data: Theme.of(context).copyWith(
                  filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 44))),
                  outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44))),
                ),
                child: b,
              ),
          ],
        ),
      ]),
    );
  }
}
