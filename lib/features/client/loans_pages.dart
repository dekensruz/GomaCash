import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'pay_sheet.dart';

// ================================================================ Liste
class LoansPage extends StatelessWidget {
  const LoansPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crédits'),
        titleSpacing: 20,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () => context.push('/app/loans/new'),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Demander'),
            ),
          ),
        ],
      ),
      body: AsyncView<List<Loan>>(
        load: Api.myLoans,
        builder: (context, loans, reload) => loans.isEmpty
            ? EmptyState(
                icon: Icons.request_quote_outlined,
                title: 'Aucun crédit',
                message: 'Financez votre activité avec un crédit adapté. Simulez vos mensualités avant de demander.',
                action: FilledButton(onPressed: () => context.push('/app/loans/new'), child: const Text('Faire une demande')),
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: Constrained(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: loans.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => LoanCard(loan: loans[i], onTap: () => context.push('/app/loans/${loans[i].id}')),
                  ),
                ),
              ),
      ),
    );
  }
}

class LoanCard extends StatelessWidget {
  const LoanCard({super.key, required this.loan, this.onTap, this.showMember = false});
  final Loan loan;
  final VoidCallback? onTap;
  final bool showMember;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showMember)
                Avatar(name: loan.memberName, url: loan.member?['avatar_url'], size: 40)
              else
                IconTile(Icons.request_quote_rounded, color: StatusChip.loanColor(loan.status)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showMember ? loan.memberName : (loan.productName ?? 'Crédit'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${loan.loanNumber} · ${showMember ? loan.productName : dateShort(loan.createdAt)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              StatusChip.loan(loan.status, loanStatusLabels[loan.status]!),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _kv('Montant', money(loan.amount, loan.currency))),
              Expanded(child: _kv('Durée', '${loan.durationMonths} mois')),
              Expanded(
                child: loan.isRepaying
                    ? _kv('Reste', money(loan.remaining, loan.currency))
                    : _kv('Mensualité', money(loan.installment, loan.currency)),
              ),
            ],
          ),
          if (loan.isRepaying) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(value: loan.progress, minHeight: 7),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      const SizedBox(height: 3),
      Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
    ],
  );
}

// ======================================================= Demande + simulateur
class LoanRequestPage extends StatefulWidget {
  const LoanRequestPage({super.key});
  @override
  State<LoanRequestPage> createState() => _LoanRequestPageState();
}

class _LoanRequestPageState extends State<LoanRequestPage> {
  final _form = GlobalKey<FormState>();
  LoanProduct? _product;
  double _amount = 0;
  int _months = 6;
  final _purpose = TextEditingController();
  final _income = TextEditingController();
  final _gName = TextEditingController();
  final _gPhone = TextEditingController();
  final List<({String name, Uint8List bytes})> _files = [];

  void _selectProduct(LoanProduct p) {
    setState(() {
      _product = p;
      _amount = ((p.minAmount + p.maxAmount) / 2).roundToDouble().clamp(p.minAmount, p.maxAmount);
      _months = ((p.minMonths + p.maxMonths) / 2).round();
    });
  }

  Future<void> _pickFiles() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
    for (final f in picked) {
      final bytes = await f.xFile.readAsBytes();
      setState(() => _files.add((name: f.name, bytes: bytes)));
    }
  }

  Future<void> _submit() async {
    if (_product == null || !_form.currentState!.validate()) return;
    await runAction(context, () async {
      final loan = await Api.requestLoan(
        productId: _product!.id,
        amount: _amount,
        months: _months,
        purpose: _purpose.text.trim(),
        monthlyIncome: double.tryParse(_income.text.replaceAll(',', '.')),
        guarantorName: _gName.text.trim().isEmpty ? null : _gName.text.trim(),
        guarantorPhone: _gPhone.text.trim().isEmpty ? null : _gPhone.text.trim(),
      );
      for (final f in _files) {
        await Api.addLoanDocument(loan.id, f.bytes, f.name);
      }
      if (mounted) context.pushReplacement('/app/loans/${loan.id}');
    }, success: 'Demande envoyée ! Vous serez notifié de la décision.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau crédit')),
      body: AsyncView<List<LoanProduct>>(
        load: Api.products,
        builder: (context, products, _) {
          if (products.isEmpty) return const EmptyState(icon: Icons.inventory_2_outlined, title: 'Aucun produit disponible');
          if (_product == null) WidgetsBinding.instance.addPostFrameCallback((_) => _selectProduct(products.first));
          final p = _product;
          return Constrained(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  const SectionTitle('1. Choisissez un produit', top: 4),
                  SizedBox(
                    height: 128,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: products.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => _ProductTile(
                        product: products[i],
                        selected: p?.id == products[i].id,
                        onTap: () => _selectProduct(products[i]),
                      ),
                    ),
                  ),
                  if (p != null) ...[
                    if (p.description != null) ...[
                      const SizedBox(height: 12),
                      Text(p.description!, style: const TextStyle(color: AppColors.body)),
                    ],
                    const SectionTitle('2. Simulez'),
                    _Simulator(
                      product: p,
                      amount: _amount,
                      months: _months,
                      onAmount: (v) => setState(() => _amount = v),
                      onMonths: (v) => setState(() => _months = v),
                    ),
                    const SectionTitle('3. Votre dossier'),
                    AppCard(
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _purpose,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Objet du crédit',
                              hintText: 'Ex : achat de stock pour ma boutique au marché Virunga',
                            ),
                            validator: requiredField,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _income,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(labelText: 'Revenu mensuel estimé (${p.currency})'),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _gName,
                            decoration: const InputDecoration(labelText: 'Nom de l\'avaliste (garant)'),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _gPhone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Téléphone de l\'avaliste'),
                          ),
                        ],
                      ),
                    ),
                    const SectionTitle('4. Pièces justificatives'),
                    for (final f in _files)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                          child: Row(
                            children: [
                              const Icon(Icons.description_rounded, color: AppColors.primary),
                              const SizedBox(width: 10),
                              Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(() => _files.remove(f)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    _DropZone(onTap: _pickFiles),
                    const SizedBox(height: 28),
                    BusyButton(label: 'Envoyer ma demande', icon: Icons.send_rounded, onPressed: _submit),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 22),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.35), width: 1.4),
        ),
        child: const Column(
          children: [
            Icon(Icons.cloud_upload_rounded, color: AppColors.primary, size: 30),
            SizedBox(height: 6),
            Text(
              'Ajouter des documents',
              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary),
            ),
            Text('Pièce d\'identité, factures… (PDF, JPG, PNG)', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product, required this.selected, required this.onTap});
  final LoanProduct product;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 180,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.heroGradient : null,
          color: selected ? null : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? Colors.transparent : AppColors.border),
          boxShadow: cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800, color: selected ? Colors.white : AppColors.text, height: 1.2),
            ),
            const Spacer(),
            Text(
              '${product.monthlyRate.toStringAsFixed(1)} % / mois',
              style: TextStyle(color: selected ? Colors.white70 : AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 2),
            Text(
              'jusqu\'à ${money(product.maxAmount, product.currency)}',
              style: TextStyle(color: selected ? Colors.white : AppColors.text, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _Simulator extends StatelessWidget {
  const _Simulator({
    required this.product,
    required this.amount,
    required this.months,
    required this.onAmount,
    required this.onMonths,
  });
  final LoanProduct product;
  final double amount;
  final int months;
  final ValueChanged<double> onAmount;
  final ValueChanged<int> onMonths;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final a = amount.clamp(p.minAmount, p.maxAmount).toDouble();
    final m = months.clamp(p.minMonths, p.maxMonths);
    final inst = installmentAmount(a, p.monthlyRate, m);
    final total = inst * m;
    final step = p.currency == 'USD' ? 10.0 : 5000.0;
    final divisions = ((p.maxAmount - p.minAmount) / step).round();

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Montant',
                      style: TextStyle(color: AppColors.body, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Text(money(a, p.currency), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  ],
                ),
                Slider(
                  value: a,
                  min: p.minAmount,
                  max: p.maxAmount,
                  divisions: divisions > 0 ? divisions : null,
                  onChanged: onAmount,
                ),
                Row(
                  children: [
                    const Text(
                      'Durée',
                      style: TextStyle(color: AppColors.body, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Text('$m mois', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  ],
                ),
                if (p.maxMonths > p.minMonths)
                  Slider(
                    value: m.toDouble(),
                    min: p.minMonths.toDouble(),
                    max: p.maxMonths.toDouble(),
                    divisions: p.maxMonths - p.minMonths,
                    onChanged: (v) => onMonths(v.round()),
                  ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(14)),
            child: Column(
              children: [
                Text('Mensualité estimée', style: TextStyle(color: Colors.white.withValues(alpha: 0.7))),
                const SizedBox(height: 4),
                Text(
                  money(inst, p.currency),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -1),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _mini('Intérêts', money(total - a, p.currency)),
                    _mini('Total', money(total, p.currency)),
                    if (p.feePercent > 0) _mini('Frais', money(a * p.feePercent / 100, p.currency)),
                  ],
                ),
              ],
            ),
          ),
          if (p.minSavingsPercent > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Épargne requise : ${money(a * p.minSavingsPercent / 100, p.currency)} (${p.minSavingsPercent} %) sur votre compte ${p.currency}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _mini(String k, String v) => Expanded(
    child: Column(
      children: [
        Text(k, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5)),
        const SizedBox(height: 2),
        Text(
          v,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    ),
  );
}

// ================================================================ Détail
class LoanDetailData {
  final Loan loan;
  final List<Installment> installments;
  final List<LoanDocument> documents;
  final List<Txn> txns;
  LoanDetailData(this.loan, this.installments, this.documents, this.txns);
}

Future<LoanDetailData> loadLoanDetail(String id) async {
  final r = await Future.wait([Api.loan(id), Api.installments(id), Api.loanDocuments(id), Api.transactions(loanId: id)]);
  return LoanDetailData(r[0] as Loan, r[1] as List<Installment>, r[2] as List<LoanDocument>, r[3] as List<Txn>);
}

class LoanDetailPage extends StatelessWidget {
  const LoanDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mon crédit')),
      body: AsyncView<LoanDetailData>(
        load: () => loadLoanDetail(id),
        builder: (context, d, reload) {
          final l = d.loan;
          final next = d.installments.where((i) => i.status != 'paid').firstOrNull;
          return RefreshIndicator(
            onRefresh: reload,
            child: Constrained(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  LoanSummaryCard(loan: l),
                  if (l.isRepaying) ...[
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () => showPaySheet(context, loan: l, suggested: next?.remaining),
                      icon: const Icon(Icons.bolt_rounded),
                      label: Text(next != null ? 'Payer ${money(next.remaining, l.currency)}' : 'Rembourser'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final r = await askAmount(
                          context,
                          title: 'Payer depuis mon épargne',
                          currency: l.currency,
                          initial: next?.remaining,
                          max: l.remaining,
                          subtitle: 'Le montant sera prélevé sur votre compte d\'épargne ${l.currency}.',
                          confirmLabel: 'Payer',
                        );
                        if (r != null && context.mounted) {
                          await runAction(context, () => Api.repayFromSavings(l.id, r.amount), success: 'Remboursement effectué');
                        }
                      },
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Payer depuis mon épargne'),
                    ),
                  ],
                  if (l.isOpenRequest) ...[
                    const SizedBox(height: 14),
                    OutlinedButton(
                      onPressed: () async {
                        if (await confirm(
                              context,
                              'Annuler la demande ?',
                              'Cette action est définitive.',
                              danger: true,
                              ok: 'Annuler la demande',
                            ) &&
                            context.mounted) {
                          await runAction(context, () => Api.cancelLoan(l.id), success: 'Demande annulée');
                        }
                      },
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                      child: const Text('Annuler la demande'),
                    ),
                  ],
                  if (l.reviewNote != null && l.reviewNote!.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: l.status == 'rejected' ? AppColors.dangerSoft : AppColors.infoSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.forum_rounded, color: l.status == 'rejected' ? AppColors.danger : AppColors.info, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('Note du comité : ${l.reviewNote}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (d.installments.isNotEmpty) ...[
                    const SectionTitle('Échéancier'),
                    InstallmentsTable(installments: d.installments, currency: l.currency),
                  ] else if (l.installment != null) ...[
                    const SectionTitle('Échéancier prévisionnel'),
                    _PlannedSchedule(loan: l),
                  ],
                  DocumentsSection(loan: l, documents: d.documents),
                  if (d.txns.isNotEmpty) ...[
                    const SectionTitle('Mouvements'),
                    AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Column(
                        children: [
                          for (final (i, t) in d.txns.indexed) ...[
                            if (i > 0) const Divider(indent: 56),
                            TxnTile(
                              type: t.type,
                              title: txTypeLabels[t.type]!,
                              subtitle: '${methodLabels[t.method]} · ${dateTime(t.createdAt)}',
                              amount: t.amount,
                              currency: t.currency,
                              credit: t.type == 'loan_disbursement',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class LoanSummaryCard extends StatelessWidget {
  const LoanSummaryCard({super.key, required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final l = loan;
    final repaying = l.isRepaying || l.status == 'completed';
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.productName ?? 'Crédit', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text(l.loanNumber, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ],
                  ),
                ),
                StatusChip.loan(l.status, loanStatusLabels[l.status]!),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  repaying ? 'Reste à payer' : 'Montant demandé',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                Text(
                  money(repaying ? l.remaining : l.amount, l.currency),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.2),
                ),
                if (repaying) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(value: l.progress, minHeight: 8),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${money(l.amountPaid, l.currency)} payés sur ${money(l.totalDue, l.currency)}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 28),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              children: [
                InfoRow('Montant emprunté', money(l.amount, l.currency)),
                InfoRow('Durée', '${l.durationMonths} mois'),
                InfoRow('Taux mensuel', '${l.monthlyRate} %'),
                InfoRow('Mensualité', money(l.installment, l.currency)),
                InfoRow('Total des intérêts', money(l.totalInterest, l.currency)),
                if (l.feeAmount > 0) InfoRow('Frais de dossier', money(l.feeAmount, l.currency)),
                InfoRow('Demandé le', dateShort(l.createdAt)),
                if (l.disbursedAt != null) InfoRow('Décaissé le', dateShort(l.disbursedAt)),
                InfoRow('Objet', l.purpose),
                if (l.guarantorName != null) InfoRow('Avaliste', '${l.guarantorName} ${l.guarantorPhone ?? ''}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InstallmentsTable extends StatelessWidget {
  const InstallmentsTable({super.key, required this.installments, required this.currency});
  final List<Installment> installments;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (final (idx, i) in installments.indexed) ...[
            if (idx > 0) const Divider(indent: 46),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: i.status == 'paid' ? AppColors.success : StatusChip.generic(i.status).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: i.status == 'paid'
                        ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                        : Text(
                            '${i.number}',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: StatusChip.generic(i.status)),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dateShort(i.dueDate), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          'Capital ${money(i.principal, currency)} · Intérêts ${money(i.interest, currency)}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(money(i.amountDue, currency), style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      StatusChip(installmentStatusLabels[i.status]!, color: StatusChip.generic(i.status)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlannedSchedule extends StatelessWidget {
  const _PlannedSchedule({required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final lines = simulateSchedule(loan.amount, loan.monthlyRate, loan.durationMonths);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    child: Text('Mois ${l.number}', style: const TextStyle(color: AppColors.muted)),
                  ),
                  Expanded(
                    child: Text(
                      'Capital ${money(l.principal, loan.currency)}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ),
                  Text(money(l.total, loan.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class DocumentsSection extends StatelessWidget {
  const DocumentsSection({super.key, required this.loan, required this.documents});
  final Loan loan;
  final List<LoanDocument> documents;

  @override
  Widget build(BuildContext context) {
    final canAdd = loan.isOpenRequest;
    if (documents.isEmpty && !canAdd) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Documents'),
        for (final doc in documents)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => runAction(context, () async {
                final url = await Api.signedUrl(doc.path);
                await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
              }),
              child: Row(
                children: [
                  const IconTile(Icons.description_rounded, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      doc.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.muted),
                ],
              ),
            ),
          ),
        if (canAdd)
          OutlinedButton.icon(
            onPressed: () async {
              final f = await FilePicker.pickFile();
              if (f == null) return;
              final bytes = await f.xFile.readAsBytes();
              if (!context.mounted) return;
              await runAction(context, () => Api.addLoanDocument(loan.id, bytes, f.name), success: 'Document ajouté');
            },
            icon: const Icon(Icons.attach_file_rounded),
            label: const Text('Ajouter un document'),
          ),
      ],
    );
  }
}
