import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'admin_shell.dart';

// =========================================================== Produits
class ProductsPage extends StatelessWidget {
  const ProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Produits de crédit',
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => _edit(context, null),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Nouveau produit'),
        ),
      ],
      child: AsyncView<List<LoanProduct>>(
        load: () => Api.products(onlyActive: false),
        builder: (context, products, _) => products.isEmpty
            ? const EmptyState(icon: Icons.inventory_2_outlined, title: 'Aucun produit')
            : Wrap(spacing: 12, runSpacing: 12, children: [
                for (final p in products)
                  SizedBox(
                    width: 340,
                    child: PaddedCard(
                      onTap: () => _edit(context, p),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                          StatusChip(p.isActive ? 'Actif' : 'Inactif',
                              color: p.isActive ? AppColors.success : AppColors.muted),
                        ]),
                        if (p.description != null) ...[
                          const SizedBox(height: 4),
                          Text(p.description!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                        ],
                        const Divider(height: 24),
                        InfoRow('Taux mensuel', '${p.monthlyRate} %'),
                        InfoRow('Montant', '${money(p.minAmount, p.currency)} – ${money(p.maxAmount, p.currency)}'),
                        InfoRow('Durée', '${p.minMonths} – ${p.maxMonths} mois'),
                        InfoRow('Frais de dossier', '${p.feePercent} %'),
                        InfoRow('Épargne requise', '${p.minSavingsPercent} %'),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }

  Future<void> _edit(BuildContext context, LoanProduct? p) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(text: p?.name);
    final desc = TextEditingController(text: p?.description);
    final rate = TextEditingController(text: p?.monthlyRate.toString() ?? '2.5');
    final minA = TextEditingController(text: p?.minAmount.toStringAsFixed(0) ?? '50');
    final maxA = TextEditingController(text: p?.maxAmount.toStringAsFixed(0) ?? '1000');
    final minM = TextEditingController(text: '${p?.minMonths ?? 1}');
    final maxM = TextEditingController(text: '${p?.maxMonths ?? 12}');
    final fee = TextEditingController(text: '${p?.feePercent ?? 1}');
    final sav = TextEditingController(text: '${p?.minSavingsPercent ?? 0}');
    var currency = p?.currency ?? 'USD';
    var active = p?.isActive ?? true;

    String? num(String? v) => double.tryParse((v ?? '').replaceAll(',', '.')) == null ? 'Nombre invalide' : null;
    double d(TextEditingController c) => double.parse(c.text.replaceAll(',', '.'));

    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: Text(p == null ? 'Nouveau produit' : 'Modifier le produit'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nom'), validator: requiredField),
                  const SizedBox(height: 10),
                  TextFormField(controller: desc, decoration: const InputDecoration(labelText: 'Description'), maxLines: 2),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'CDF', label: Text('CDF'))],
                    selected: {currency},
                    onSelectionChanged: (s) => setState(() => currency = s.first),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: rate, decoration: const InputDecoration(labelText: 'Taux mensuel (%)'), validator: num),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextFormField(controller: minA, decoration: const InputDecoration(labelText: 'Montant min'), validator: num)),
                    const SizedBox(width: 10),
                    Expanded(child: TextFormField(controller: maxA, decoration: const InputDecoration(labelText: 'Montant max'), validator: num)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextFormField(controller: minM, decoration: const InputDecoration(labelText: 'Durée min (mois)'), validator: num)),
                    const SizedBox(width: 10),
                    Expanded(child: TextFormField(controller: maxM, decoration: const InputDecoration(labelText: 'Durée max (mois)'), validator: num)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextFormField(controller: fee, decoration: const InputDecoration(labelText: 'Frais dossier (%)'), validator: num)),
                    const SizedBox(width: 10),
                    Expanded(child: TextFormField(controller: sav, decoration: const InputDecoration(labelText: 'Épargne requise (%)'), validator: num)),
                  ]),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Produit actif'),
                    value: active,
                    onChanged: (v) => setState(() => active = v),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            TextButton(
              onPressed: () async {
                if (!form.currentState!.validate()) return;
                final ok = await runAction(c, () => Api.saveProduct(p?.id, {
                      'name': name.text.trim(),
                      'description': desc.text.trim().isEmpty ? null : desc.text.trim(),
                      'currency': currency,
                      'monthly_rate': d(rate),
                      'min_amount': d(minA),
                      'max_amount': d(maxA),
                      'min_months': d(minM).round(),
                      'max_months': d(maxM).round(),
                      'fee_percent': d(fee),
                      'min_savings_percent': d(sav),
                      'is_active': active,
                    }));
                if (ok && c.mounted) Navigator.pop(c, true);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && context.mounted) showMessage(context, 'Produit enregistré');
  }
}

// =========================================================== Opérations
class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});
  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  bool _payments = false;
  String? _type;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Opérations',
      scroll: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Journal'), icon: Icon(Icons.receipt_long_outlined)),
            ButtonSegment(value: true, label: Text('Paiements MaishaPay'), icon: Icon(Icons.phone_android_rounded)),
          ],
          selected: {_payments},
          onSelectionChanged: (s) => setState(() => _payments = s.first),
        ),
        const SizedBox(height: 10),
        if (!_payments)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final e in [MapEntry<String?, String>(null, 'Tout'), ...txTypeLabels.entries])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(e.value), selected: _type == e.key, onSelected: (_) => setState(() => _type = e.key)),
                ),
            ]),
          ),
        const SizedBox(height: 10),
        Expanded(
          child: _payments
              ? AsyncView<List<Payment>>(
                  load: () => Api.payments(limit: 150),
                  builder: (context, items, _) => items.isEmpty
                      ? const EmptyState(icon: Icons.phone_android_rounded, title: 'Aucun paiement')
                      : Card(
                          child: ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, i) {
                              final p = items[i];
                              return ListTile(
                                title: Text('${p.provider} · ${p.purpose == 'deposit' ? 'Dépôt' : 'Remboursement'}',
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('${p.reference} · ${p.phone ?? ''} · ${dateTime(p.createdAt)}'),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(money(p.amount, p.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 4),
                                    StatusChip(paymentStatusLabels[p.status]!, color: StatusChip.generic(p.status)),
                                  ],
                                ),
                                onLongPress: p.isFinal
                                    ? null
                                    : () => runAction(context, () => Api.checkPayment(p.id), success: 'Statut vérifié'),
                              );
                            },
                          ),
                        ),
                )
              : AsyncView<List<Txn>>(
                  key: ValueKey(_type),
                  load: () => Api.allTransactions(type: _type, limit: 200),
                  builder: (context, txns, _) => txns.isEmpty
                      ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'Aucune opération')
                      : Card(
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: txns.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, i) {
                              final t = txns[i];
                              return InkWell(
                                onTap: () => context.go('/admin/members/${t.memberId}'),
                                child: TxnTile(
                                  title: '${t.member?['full_name'] ?? ''} — ${txTypeLabels[t.type]}',
                                  subtitle: '${t.reference} · ${methodLabels[t.method]} · ${dateTime(t.createdAt)}',
                                  amount: t.amount,
                                  currency: t.currency,
                                  credit: t.isCredit || t.type == 'loan_repayment',
                                ),
                              );
                            },
                          ),
                        ),
                ),
        ),
        const SizedBox(height: 16),
      ]),
    );
  }
}

// =========================================================== Annonces
class BroadcastPage extends StatefulWidget {
  const BroadcastPage({super.key});
  @override
  State<BroadcastPage> createState() => _BroadcastPageState();
}

class _BroadcastPageState extends State<BroadcastPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _channels = {'push', 'whatsapp', 'email'};

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Annonces',
      child: Constrained(
        maxWidth: 560,
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Envoyez un message à tous les membres actifs.', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 20),
            TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'Titre'), validator: requiredField),
            const SizedBox(height: 12),
            TextFormField(
              controller: _body,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true),
              validator: requiredField,
            ),
            const SizedBox(height: 4),
            const Text('Canaux', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final (k, l, i) in [
                ('push', 'Push', Icons.notifications_active_outlined),
                ('whatsapp', 'WhatsApp', Icons.chat_outlined),
                ('email', 'E-mail', Icons.mail_outline_rounded),
              ])
                FilterChip(
                  avatar: Icon(i, size: 18),
                  label: Text(l),
                  selected: _channels.contains(k),
                  onSelected: (v) => setState(() => v ? _channels.add(k) : _channels.remove(k)),
                ),
            ]),
            const SizedBox(height: 8),
            const Text('L\'annonce apparaît aussi dans les notifications de l\'application.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 24),
            BusyButton(
              label: 'Envoyer l\'annonce',
              icon: Icons.send_rounded,
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                if (!await confirm(context, 'Envoyer à tous les membres ?', _title.text)) return;
                if (!context.mounted) return;
                await runAction(context, () async {
                  final n = await Api.broadcast(_title.text.trim(), _body.text.trim(), _channels.toList());
                  if (context.mounted) showMessage(context, 'Annonce envoyée à $n membre(s)');
                  _title.clear();
                  _body.clear();
                });
              },
            ),
          ]),
        ),
      ),
    );
  }
}
