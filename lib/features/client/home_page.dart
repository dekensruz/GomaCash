import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'pay_sheet.dart';

class _HomeData {
  final List<SavingsAccount> accounts;
  final List<Loan> loans;
  final List<Txn> txns;
  final Installment? nextDue;
  _HomeData(this.accounts, this.loans, this.txns, this.nextDue);

  Loan? get activeLoan => loans.where((l) => l.isRepaying).firstOrNull;
  Loan? get openRequest => loans.where((l) => l.isOpenRequest || l.status == 'approved').firstOrNull;
}

Future<_HomeData> _load() async {
  final r = await Future.wait([Api.accounts(), Api.myLoans(), Api.transactions(memberId: currentUserId, limit: 6)]);
  final loans = r[1] as List<Loan>;
  Installment? next;
  final active = loans.where((l) => l.isRepaying).firstOrNull;
  if (active != null) {
    next = (await Api.installments(active.id)).where((i) => i.status != 'paid').firstOrNull;
  }
  return _HomeData(r[0] as List<SavingsAccount>, loans, r[2] as List<Txn>, next);
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile!;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(children: [
          Avatar(name: p.displayName, url: p.avatarUrl, size: 38),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Bonjour,', style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w500)),
            Text(p.firstName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ]),
        ]),
        actions: const [NotificationBell(), SizedBox(width: 8)],
      ),
      body: AsyncView<_HomeData>(
        load: _load,
        builder: (context, d, reload) => RefreshIndicator(
          onRefresh: reload,
          child: Constrained(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                _BalanceCard(accounts: d.accounts),
                const SizedBox(height: 16),
                _QuickActions(accounts: d.accounts, activeLoan: d.activeLoan, nextDue: d.nextDue),
                if (d.activeLoan != null) ...[
                  const SectionTitle('Mon crédit en cours'),
                  _ActiveLoanCard(loan: d.activeLoan!, next: d.nextDue),
                ] else if (d.openRequest != null) ...[
                  const SectionTitle('Ma demande de crédit'),
                  PaddedCard(
                    onTap: () => context.push('/app/loans/${d.openRequest!.id}'),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.openRequest!.productName ?? 'Crédit', style: const TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          Text(money(d.openRequest!.amount, d.openRequest!.currency),
                              style: const TextStyle(color: AppColors.muted)),
                        ]),
                      ),
                      StatusChip.loan(d.openRequest!.status, loanStatusLabels[d.openRequest!.status]!),
                    ]),
                  ),
                ],
                SectionTitle('Dernières opérations',
                    trailing: TextButton(onPressed: () => context.go('/app/savings'), child: const Text('Tout voir'))),
                if (d.txns.isEmpty)
                  const PaddedCard(child: Text('Aucune opération pour le moment.', style: TextStyle(color: AppColors.muted)))
                else
                  PaddedCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(children: [
                      for (final t in d.txns)
                        TxnTile(
                          title: txTypeLabels[t.type] ?? t.type,
                          subtitle: '${methodLabels[t.method]} · ${relative(t.createdAt)}',
                          amount: t.amount,
                          currency: t.currency,
                          credit: t.isCredit,
                        ),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BalanceCard extends StatefulWidget {
  const _BalanceCard({required this.accounts});
  final List<SavingsAccount> accounts;

  @override
  State<_BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<_BalanceCard> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final usd = widget.accounts.where((a) => a.currency == 'USD').firstOrNull;
    final cdf = widget.accounts.where((a) => a.currency == 'CDF').firstOrNull;
    String show(SavingsAccount? a, String cur) => _hidden ? '••••••' : money(a?.balance ?? 0, cur);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('Épargne disponible', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w500)),
            const Spacer(),
            InkWell(
              onTap: () => setState(() => _hidden = !_hidden),
              child: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.white70, size: 20),
            ),
          ]),
          const SizedBox(height: 10),
          Text(show(usd, 'USD'),
              style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
          const SizedBox(height: 4),
          Text(show(cdf, 'CDF'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          Text(AppSession.instance.profile!.memberNumber,
              style: const TextStyle(color: Colors.white60, fontSize: 12, letterSpacing: 1)),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.accounts, this.activeLoan, this.nextDue});
  final List<SavingsAccount> accounts;
  final Loan? activeLoan;
  final Installment? nextDue;

  Future<void> _deposit(BuildContext context) async {
    if (accounts.isEmpty) return;
    final acc = accounts.length == 1 ? accounts.first : await pickAccount(context, accounts);
    if (acc != null && context.mounted) await showPaySheet(context, account: acc);
  }

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: PaddedCard(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ),
        );

    return Row(children: [
      action(Icons.add_rounded, 'Déposer', () => _deposit(context)),
      const SizedBox(width: 10),
      if (activeLoan != null)
        action(Icons.payments_outlined, 'Rembourser',
            () => showPaySheet(context, loan: activeLoan, suggested: nextDue?.remaining))
      else
        action(Icons.request_quote_outlined, 'Emprunter', () => context.push('/app/loans/new')),
      const SizedBox(width: 10),
      action(Icons.calculate_outlined, 'Simuler', () => context.push('/app/loans/new')),
    ]);
  }
}

Future<SavingsAccount?> pickAccount(BuildContext context, List<SavingsAccount> accounts) {
  return showModalBottomSheet<SavingsAccount>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Choisir le compte', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        ),
        for (final a in accounts)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              child: Text(a.currency == 'USD' ? '\$' : 'FC',
                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
            ),
            title: Text('Épargne ${a.currency}'),
            subtitle: Text(a.accountNumber),
            trailing: Text(money(a.balance, a.currency), style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () => Navigator.pop(c, a),
          ),
        const SizedBox(height: 12),
      ]),
    ),
  );
}

class _ActiveLoanCard extends StatelessWidget {
  const _ActiveLoanCard({required this.loan, this.next});
  final Loan loan;
  final Installment? next;

  @override
  Widget build(BuildContext context) {
    final overdue = next?.status == 'overdue';
    return PaddedCard(
      onTap: () => context.push('/app/loans/${loan.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(loan.productName ?? 'Crédit', style: const TextStyle(fontWeight: FontWeight.w600))),
            StatusChip.loan(loan.status, loanStatusLabels[loan.status]!),
          ]),
          const SizedBox(height: 14),
          Text('Reste à payer', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          Text(money(loan.remaining, loan.currency), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: loan.progress,
              minHeight: 8,
              backgroundColor: AppColors.border,
            ),
          ),
          const SizedBox(height: 6),
          Text('${(loan.progress * 100).round()} % remboursé',
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          if (next != null) ...[
            const Divider(height: 28),
            Row(children: [
              Icon(overdue ? Icons.warning_amber_rounded : Icons.event_outlined,
                  size: 20, color: overdue ? AppColors.danger : AppColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  overdue ? 'Échéance en retard depuis le ${dateShort(next!.dueDate)}' : 'Prochaine échéance le ${dateShort(next!.dueDate)}',
                  style: TextStyle(color: overdue ? AppColors.danger : AppColors.text, fontSize: 13),
                ),
              ),
              Text(money(next!.remaining, loan.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ],
        ],
      ),
    );
  }
}

/// Cloche avec compteur de notifications non lues (temps réel).
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AppNotification>>(
      stream: Api.notificationsStream(),
      builder: (context, snap) {
        final unread = (snap.data ?? []).where((n) => !n.isRead).length;
        return IconButton(
          onPressed: () => context.push('/notifications'),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        );
      },
    );
  }
}
