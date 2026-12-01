import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'notifications_page.dart';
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
  final r = await Future.wait([Api.accounts(), Api.myLoans(), Api.transactions(memberId: currentUserId, limit: 8)]);
  final loans = r[1] as List<Loan>;
  Installment? next;
  final active = loans.where((l) => l.isRepaying).firstOrNull;
  if (active != null) {
    next = (await Api.installments(active.id)).where((i) => i.status != 'paid').firstOrNull;
  }
  return _HomeData(r[0] as List<SavingsAccount>, loans, r[2] as List<Txn>, next);
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _currency = 'USD';
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: AsyncView<_HomeData>(
          load: _load,
          builder: (context, d, reload) {
            final acc = d.accounts.where((a) => a.currency == _currency).firstOrNull ?? d.accounts.firstOrNull;
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _Hero(
                    profile: p,
                    accounts: d.accounts,
                    selected: acc,
                    hidden: _hidden,
                    onToggleHidden: () => setState(() => _hidden = !_hidden),
                    onCurrency: (c) => setState(() => _currency = c),
                    activeLoan: d.activeLoan,
                    nextDue: d.nextDue,
                  ),
                  Constrained(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (d.activeLoan != null) ...[
                            const SectionTitle('Mon crédit'),
                            _ActiveLoanCard(loan: d.activeLoan!, next: d.nextDue),
                          ] else if (d.openRequest != null) ...[
                            const SectionTitle('Ma demande de crédit'),
                            _RequestCard(loan: d.openRequest!),
                          ] else ...[
                            const SizedBox(height: 20),
                            _PromoCard(),
                          ],
                          SectionTitle(
                            'Activité récente',
                            trailing: TextButton(onPressed: () => context.go('/app/savings'), child: const Text('Tout voir')),
                          ),
                          if (d.txns.isEmpty)
                            const AppCard(
                              child: EmptyState(
                                icon: Icons.receipt_long_rounded,
                                title: 'Aucune opération',
                                message: 'Vos dépôts, retraits et remboursements apparaîtront ici.',
                              ),
                            )
                          else
                            AppCard(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              child: Column(
                                children: [
                                  for (final (i, t) in d.txns.indexed) ...[
                                    if (i > 0) const Divider(indent: 56),
                                    TxnTile(
                                      type: t.type,
                                      title: txTypeLabels[t.type] ?? t.type,
                                      subtitle: '${methodLabels[t.method]} · ${relative(t.createdAt)}',
                                      amount: t.amount,
                                      currency: t.currency,
                                      credit: t.isCredit,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.profile,
    required this.accounts,
    required this.selected,
    required this.hidden,
    required this.onToggleHidden,
    required this.onCurrency,
    this.activeLoan,
    this.nextDue,
  });
  final Profile profile;
  final List<SavingsAccount> accounts;
  final SavingsAccount? selected;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final ValueChanged<String> onCurrency;
  final Loan? activeLoan;
  final Installment? nextDue;

  Future<void> _deposit(BuildContext context) async {
    if (selected != null) await showPaySheet(context, account: selected);
  }

  @override
  Widget build(BuildContext context) {
    final acc = selected;
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -90,
            top: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [AppColors.primary.withValues(alpha: 0.55), AppColors.primary.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Constrained(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(name: profile.displayName, url: profile.avatarUrl, size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Bonjour 👋', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
                              Text(
                                profile.firstName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const NotificationBell(light: true),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Text(
                          'Solde disponible',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onToggleHidden,
                          child: Icon(
                            hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                            color: Colors.white.withValues(alpha: 0.72),
                            size: 18,
                          ),
                        ),
                        const Spacer(),
                        _CurrencySwitch(value: acc?.currency ?? 'USD', onChanged: onCurrency),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        hidden ? '••••••' : money(acc?.balance ?? 0, acc?.currency ?? 'USD'),
                        key: ValueKey('${acc?.currency}$hidden'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 38,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      acc?.accountNumber ?? '',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.5), letterSpacing: 1.2, fontSize: 12.5),
                    ),
                    const SizedBox(height: 26),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _RoundAction(icon: Icons.add_rounded, label: 'Déposer', primary: true, onTap: () => _deposit(context)),
                        if (activeLoan != null)
                          _RoundAction(
                            icon: Icons.task_alt_rounded,
                            label: 'Rembourser',
                            onTap: () => showPaySheet(context, loan: activeLoan, suggested: nextDue?.remaining),
                          )
                        else
                          _RoundAction(
                            icon: Icons.request_quote_rounded,
                            label: 'Emprunter',
                            onTap: () => context.push('/app/loans/new'),
                          ),
                        _RoundAction(
                          icon: Icons.calculate_rounded,
                          label: 'Simuler',
                          onTap: () => context.push('/app/loans/new'),
                        ),
                        _RoundAction(icon: Icons.receipt_long_rounded, label: 'Relevés', onTap: () => context.go('/app/savings')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencySwitch extends StatelessWidget {
  const _CurrencySwitch({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in ['USD', 'CDF'])
            GestureDetector(
              onTap: () => onChanged(c),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: value == c ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  c,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: value == c ? AppColors.navy : Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.onTap, this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: primary ? Colors.white : Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: primary ? null : Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Icon(icon, color: primary ? AppColors.primary : Colors.white, size: 26),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveLoanCard extends StatelessWidget {
  const _ActiveLoanCard({required this.loan, this.next});
  final Loan loan;
  final Installment? next;

  @override
  Widget build(BuildContext context) {
    final overdue = next?.status == 'overdue';
    return AppCard(
      onTap: () => context.push('/app/loans/${loan.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: loan.progress,
                        strokeWidth: 6,
                        strokeCap: StrokeCap.round,
                        backgroundColor: AppColors.primarySoft,
                      ),
                    ),
                    Text('${(loan.progress * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loan.productName ?? 'Crédit',
                      style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      money(loan.remaining, loan.currency),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                    ),
                    const Text('reste à payer', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              StatusChip.loan(loan.status, loanStatusLabels[loan.status]!),
            ],
          ),
          if (next != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: overdue ? AppColors.dangerSoft : AppColors.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    overdue ? Icons.warning_amber_rounded : Icons.event_rounded,
                    size: 20,
                    color: overdue ? AppColors.danger : AppColors.body,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      overdue
                          ? 'En retard depuis le ${dateShort(next!.dueDate)}'
                          : 'Prochaine échéance · ${dateShort(next!.dueDate)}',
                      style: TextStyle(
                        color: overdue ? AppColors.danger : AppColors.body,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(money(next!.remaining, loan.currency), style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => showPaySheet(context, loan: loan, suggested: next!.remaining),
                child: const Text('Payer l\'échéance'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final steps = ['Envoyée', 'En analyse', 'Approuvée', 'Décaissée'];
    final idx = switch (loan.status) {
      'pending' => 0,
      'under_review' => 1,
      'approved' => 2,
      _ => 3,
    };
    return AppCard(
      onTap: () => context.push('/app/loans/${loan.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.hourglass_top_rounded, color: AppColors.warning),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.productName ?? 'Crédit', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      '${money(loan.amount, loan.currency)} · ${loan.durationMonths} mois',
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              StatusChip.loan(loan.status, loanStatusLabels[loan.status]!),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i <= idx ? AppColors.primary : AppColors.border,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        steps[i],
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: i <= idx ? AppColors.text : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < steps.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.primarySoft,
      onTap: () => context.push('/app/loans/new'),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Financez votre activité',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.text),
                ),
                SizedBox(height: 4),
                Text(
                  'Simulez vos mensualités et faites votre demande en 2 minutes.',
                  style: TextStyle(color: AppColors.body, fontSize: 13.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

Future<SavingsAccount?> pickAccount(BuildContext context, List<SavingsAccount> accounts) {
  return showModalBottomSheet<SavingsAccount>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Choisir le compte', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            for (final a in accounts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.pop(c, a),
                  child: Row(
                    children: [
                      IconTile(
                        Icons.account_balance_wallet_rounded,
                        color: a.currency == 'USD' ? AppColors.primary : AppColors.success,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Épargne ${a.currency}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Text(money(a.balance, a.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
