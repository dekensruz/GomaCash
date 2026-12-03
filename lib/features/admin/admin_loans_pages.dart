import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/modals.dart';
import '../../core/notifications.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import '../client/loans_pages.dart';
import 'admin_shell.dart';

const _tabs = [
  ('Demandes', ['pending', 'under_review'], 'pending_loans'),
  ('À décaisser', ['approved'], 'approved_loans'),
  ('En cours', ['active'], null),
  ('En souffrance', ['defaulted'], null),
  ('Clôturés', ['completed', 'rejected', 'cancelled'], null),
];

class AdminLoansPage extends StatefulWidget {
  const AdminLoansPage({super.key});
  @override
  State<AdminLoansPage> createState() => _AdminLoansPageState();
}

class _AdminLoansPageState extends State<AdminLoansPage> {
  int _tab = 0;

  Future<void> _export(String format) async {
    await runAction(context, () async {
      final loans = await Api.loans(statuses: ['active', 'defaulted']);
      final file = 'portefeuille_credits_${Exporter.stamp()}';
      if (format == 'csv') {
        await Exporter.csv(
          file,
          [
            'N° crédit',
            'Membre',
            'N° membre',
            'Produit',
            'Devise',
            'Montant',
            'Durée (mois)',
            'Taux mensuel %',
            'Total dû',
            'Payé',
            'Reste',
            'Statut',
            'Décaissé le',
          ],
          [
            for (final l in loans)
              [
                l.loanNumber,
                l.memberName,
                l.member?['member_number'],
                l.productName,
                l.currency,
                l.amount,
                l.durationMonths,
                l.monthlyRate,
                l.totalDue,
                l.amountPaid,
                l.remaining,
                loanStatusLabels[l.status],
                dateShort(l.disbursedAt),
              ],
          ],
        );
      } else {
        double sum(String cur, double Function(Loan) f) => loans.where((l) => l.currency == cur).fold(0, (s, l) => s + f(l));
        await Exporter.pdf(
          filename: file,
          title: 'Portefeuille de crédits',
          subtitle: 'Crédits en cours et en souffrance au ${dateShort(DateTime.now())}',
          kpis: [
            PdfKpi('Crédits en cours', '${loans.length}', '${loans.where((l) => l.status == 'defaulted').length} en souffrance'),
            PdfKpi('Encours USD', Exporter.m(sum('USD', (l) => l.remaining), 'USD')),
            PdfKpi('Encours CDF', Exporter.m(sum('CDF', (l) => l.remaining), 'CDF')),
          ],
          sections: [
            PdfSection(
              'Détail',
              ['Crédit', 'Membre', 'Produit', 'Montant', 'Payé', 'Reste', 'Statut'],
              [
                for (final l in loans)
                  [
                    l.loanNumber,
                    l.memberName,
                    l.productName,
                    Exporter.m(l.amount, l.currency),
                    Exporter.m(l.amountPaid, l.currency),
                    Exporter.m(l.remaining, l.currency),
                    loanStatusLabels[l.status],
                  ],
              ],
              rightAligned: {3, 4, 5},
            ),
          ],
        );
      }
    }, success: 'Portefeuille exporté');
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      scroll: false,
      subtitle: 'Analysez les demandes, décaissez et suivez les remboursements.',
      actions: [
        HeaderButton(label: 'Excel', icon: LucideIcons.sheet, onPressed: () => _export('csv')),
        HeaderButton(label: 'PDF', icon: LucideIcons.fileText, onPressed: () => _export('pdf')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListenableBuilder(
            listenable: NotificationCenter.instance,
            builder: (context, _) => PillTabs<int>(
              selected: _tab,
              onChanged: (i) => setState(() => _tab = i),
              items: [for (final (i, t) in _tabs.indexed) (i, t.$1, t.$3 == null ? 0 : NotificationCenter.instance.count(t.$3!))],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncView<List<Loan>>(
              key: ValueKey(_tab),
              load: () => Api.loans(statuses: _tabs[_tab].$2),
              builder: (context, loans, reload) => loans.isEmpty
                  ? const EmptyState(
                      icon: LucideIcons.inbox,
                      title: 'Rien à afficher',
                      message: 'Aucun crédit dans cette catégorie.',
                    )
                  : RefreshIndicator(
                      onRefresh: reload,
                      child: LayoutBuilder(
                        builder: (context, c) {
                          final cols = c.maxWidth > 1150 ? 3 : (c.maxWidth > 720 ? 2 : 1);
                          return GridView.builder(
                            padding: const EdgeInsets.only(bottom: 24),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 14,
                              mainAxisExtent: 168,
                            ),
                            itemCount: loans.length,
                            itemBuilder: (context, i) => LoanCard(
                              loan: loans[i],
                              showMember: true,
                              onTap: () => context.go('/admin/loans/${loans[i].id}'),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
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
      actions: [HeaderButton(label: 'Crédits', icon: LucideIcons.arrowLeft, onPressed: () => context.go('/admin/loans'))],
      child: AsyncView<(Loan, List<Installment>, List<LoanDocument>, List<SavingsAccount>, List<Loan>)>(
        load: () async {
          final loan = await Api.loan(id);
          final r = await Future.wait([
            Api.installments(id),
            Api.loanDocuments(id),
            Api.accounts(loan.memberId),
            Api.loans(memberId: loan.memberId),
          ]);
          return (loan, r[0] as List<Installment>, r[1] as List<LoanDocument>, r[2] as List<SavingsAccount>, r[3] as List<Loan>);
        },
        builder: (context, d, _) {
          final (loan, installments, documents, accounts, history) = d;
          final wide = MediaQuery.sizeOf(context).width >= 1100;
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Decision(loan: loan, installments: installments),
              const SizedBox(height: 16),
              LoanSummaryCard(loan: loan),
              DocumentsSection(loan: loan, documents: documents),
            ],
          );
          final ratio = (loan.monthlyIncome ?? 0) > 0 && loan.installment != null
              ? loan.installment! / loan.monthlyIncome! * 100
              : null;
          final right = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle('Emprunteur', top: wide ? 0 : 28),
              AppCard(
                onTap: () => context.go('/admin/members/${loan.memberId}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(name: loan.memberName, url: loan.member?['avatar_url'], size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(loan.memberName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              Text(
                                '${loan.member?['member_number']} · ${loan.member?['phone'] ?? ''}',
                                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        const Icon(LucideIcons.chevronRight, color: AppColors.muted),
                      ],
                    ),
                    const Divider(height: 28),
                    for (final a in accounts) InfoRow('Épargne ${a.currency}', money(a.balance, a.currency)),
                    if (loan.monthlyIncome != null) InfoRow('Revenu déclaré', money(loan.monthlyIncome, loan.currency)),
                    if (ratio != null)
                      InfoRow(
                        'Mensualité / revenu',
                        '${ratio.toStringAsFixed(0)} %',
                        bold: true,
                        valueColor: ratio > 40 ? AppColors.danger : (ratio > 30 ? AppColors.warning : AppColors.success),
                      ),
                    InfoRow('Crédits soldés', '${history.where((h) => h.id != loan.id && h.status == 'completed').length}'),
                    InfoRow(
                      'Incidents',
                      '${history.where((h) => h.status == 'defaulted').length}',
                      valueColor: history.any((h) => h.status == 'defaulted') ? AppColors.danger : null,
                    ),
                  ],
                ),
              ),
              if (installments.isNotEmpty) ...[
                const SectionTitle('Échéancier'),
                InstallmentsTable(installments: installments, currency: loan.currency),
              ],
            ],
          );
          return wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: left),
                    const SizedBox(width: 24),
                    Expanded(flex: 4, child: right),
                  ],
                )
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
    final ok = await showAppModal<bool>(
      context,
      title: title,
      subtitle: required ? 'Le motif est envoyé au membre par push, WhatsApp et e-mail.' : 'Le membre est notifié immédiatement.',
      icon: required ? LucideIcons.circleX : LucideIcons.circleCheck,
      iconColor: required ? AppColors.danger : AppColors.success,
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: ctrl,
            maxLines: 3,
            autofocus: required,
            decoration: InputDecoration(
              labelText: required ? 'Motif du refus' : 'Note pour le membre (facultative)',
              alignLabelWithHint: true,
            ),
          ),
          ModalActions(
            confirmLabel: required ? 'Refuser la demande' : 'Approuver',
            danger: required,
            onConfirm: () => Navigator.pop(c, true),
          ),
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
    String? hint;

    if (l.isOpenRequest) {
      hint = 'Le membre est notifié par push, WhatsApp et e-mail à chaque décision.';
      if (l.status == 'pending') {
        buttons.add(
          HeaderButton(
            label: 'Mettre en analyse',
            icon: LucideIcons.fileSearch,
            onPressed: () => runAction(
              context,
              () => Api.reviewLoan(l.id, 'under_review', null),
              success: 'Dossier en analyse — membre notifié',
            ),
          ),
        );
      }
      buttons.add(
        HeaderButton(
          label: 'Approuver',
          icon: LucideIcons.check,
          primary: true,
          onPressed: () async {
            final note = await _askNote(context, 'Approuver ${l.loanNumber}');
            if (note != null && context.mounted) {
              await runAction(
                context,
                () => Api.reviewLoan(l.id, 'approved', note.isEmpty ? null : note),
                success: 'Crédit approuvé — membre notifié',
              );
            }
          },
        ),
      );
      buttons.add(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42), foregroundColor: AppColors.danger),
          onPressed: () async {
            final note = await _askNote(context, 'Refuser la demande', required: true);
            if (note != null && context.mounted) {
              await runAction(context, () => Api.reviewLoan(l.id, 'rejected', note), success: 'Demande refusée — membre notifié');
            }
          },
          icon: const Icon(LucideIcons.x, size: 18),
          label: const Text('Refuser'),
        ),
      );
    }

    if (l.status == 'approved') {
      hint = 'Le montant sera versé sur l\'épargne ${l.currency} du membre et l\'échéancier sera généré.';
      buttons.add(
        HeaderButton(
          label: 'Décaisser ${money(l.amount, l.currency)}',
          icon: LucideIcons.landmark,
          primary: true,
          onPressed: () async {
            final date = await showDatePicker(
              context: context,
              helpText: 'Date de la 1re échéance',
              initialDate: DateTime.now().add(const Duration(days: 30)),
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 120)),
            );
            if (date == null || !context.mounted) return;
            if (await confirm(
                  context,
                  'Décaisser ${money(l.amount, l.currency)} ?',
                  'Première échéance le ${dateShort(date)}. Cette opération est définitive.',
                  ok: 'Décaisser',
                ) &&
                context.mounted) {
              await runAction(context, () => Api.disburseLoan(l.id, date), success: 'Crédit décaissé — membre notifié');
            }
          },
        ),
      );
    }

    if (l.isRepaying) {
      final next = installments.where((i) => i.status != 'paid').firstOrNull;
      hint = 'Encaissement en espèces : votre caisse doit être ouverte.';
      buttons.add(
        HeaderButton(
          label: 'Encaisser',
          icon: LucideIcons.banknote,
          primary: true,
          onPressed: () async {
            final r = await askAmount(
              context,
              title: 'Encaisser un remboursement',
              currency: l.currency,
              initial: next?.remaining,
              max: l.remaining,
              subtitle: 'Espèces reçues au guichet · reste ${money(l.remaining, l.currency)}',
              confirmLabel: 'Encaisser',
            );
            if (r != null && context.mounted) {
              await runAction(
                context,
                () => Api.staffRepay(l.id, r.amount),
                success: 'Remboursement enregistré — membre notifié',
              );
            }
          },
        ),
      );
      buttons.add(
        HeaderButton(
          label: 'Prélever sur l\'épargne',
          icon: LucideIcons.wallet,
          onPressed: () async {
            final r = await askAmount(
              context,
              title: 'Prélever sur l\'épargne',
              currency: l.currency,
              initial: next?.remaining,
              max: l.remaining,
              confirmLabel: 'Prélever',
            );
            if (r != null && context.mounted) {
              await runAction(
                context,
                () => Api.repayFromSavings(l.id, r.amount),
                success: 'Prélèvement effectué — membre notifié',
              );
            }
          },
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();
    return AppCard(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Actions', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: buttons),
        ],
      ),
    );
  }
}
