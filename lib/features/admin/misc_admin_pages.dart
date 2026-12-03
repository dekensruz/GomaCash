import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/modals.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import 'admin_shell.dart';
import 'dashboard_page.dart' show ResponsiveGrid;

// =========================================================== Produits
class ProductsPage extends StatelessWidget {
  const ProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      subtitle: 'Définissez les conditions des crédits proposés aux membres.',
      actions: [
        HeaderButton(label: 'Nouveau produit', icon: LucideIcons.plus, primary: true, onPressed: () => _edit(context, null)),
      ],
      child: AsyncView<List<LoanProduct>>(
        load: () => Api.products(onlyActive: false),
        builder: (context, products, _) => products.isEmpty
            ? const EmptyState(icon: LucideIcons.package, title: 'Aucun produit')
            : ResponsiveGrid(
                minWidth: 320,
                children: [
                  for (final p in products)
                    AppCard(
                      onTap: () => _edit(context, p),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconTile(LucideIcons.package, color: p.isActive ? AppColors.primary : AppColors.muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              ),
                              StatusChip(
                                p.isActive ? 'Actif' : 'Inactif',
                                color: p.isActive ? AppColors.success : AppColors.muted,
                              ),
                            ],
                          ),
                          if (p.description != null) ...[
                            const SizedBox(height: 8),
                            Text(p.description!, style: const TextStyle(color: AppColors.body, fontSize: 13)),
                          ],
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                _stat('${p.monthlyRate} %', 'par mois'),
                                _stat('${p.minMonths}–${p.maxMonths}', 'mois'),
                                _stat('${p.feePercent} %', 'frais'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          InfoRow('Montant', '${money(p.minAmount, p.currency)} – ${money(p.maxAmount, p.currency)}'),
                          InfoRow('Épargne requise', '${p.minSavingsPercent} %'),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _stat(String v, String l) => Expanded(
    child: Column(
      children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ],
    ),
  );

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

    String? numv(String? v) => double.tryParse((v ?? '').replaceAll(',', '.')) == null ? 'Nombre invalide' : null;
    double d(TextEditingController c) => double.parse(c.text.replaceAll(',', '.'));
    Widget pair(TextEditingController a, String la, TextEditingController b, String lb) => Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: a,
            decoration: InputDecoration(labelText: la),
            validator: numv,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: b,
            decoration: InputDecoration(labelText: lb),
            validator: numv,
          ),
        ),
      ],
    );

    final saved = await showAppModal<bool>(
      context,
      title: p == null ? 'Nouveau produit' : 'Modifier le produit',
      subtitle: 'Conditions proposées aux membres lors des demandes de crédit.',
      icon: LucideIcons.package,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nom'),
                validator: requiredField,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: desc,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'USD', label: Text('USD')),
                  ButtonSegment(value: 'CDF', label: Text('CDF')),
                ],
                selected: {currency},
                onSelectionChanged: (s) => setState(() => currency = s.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: rate,
                decoration: const InputDecoration(labelText: 'Taux mensuel (%)'),
                validator: numv,
              ),
              const SizedBox(height: 10),
              pair(minA, 'Montant min', maxA, 'Montant max'),
              const SizedBox(height: 10),
              pair(minM, 'Durée min (mois)', maxM, 'Durée max (mois)'),
              const SizedBox(height: 10),
              pair(fee, 'Frais de dossier (%)', sav, 'Épargne requise (%)'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Produit actif', style: TextStyle(fontWeight: FontWeight.w600)),
                value: active,
                onChanged: (v) => setState(() => active = v),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          if (!form.currentState!.validate()) return;
                          final ok = await runAction(
                            c,
                            () => Api.saveProduct(p?.id, {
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
                            }),
                          );
                          if (ok && c.mounted) Navigator.pop(c, true);
                        },
                        child: const Text('Enregistrer'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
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

  Future<void> _export() async {
    await runAction(context, () async {
      if (_payments) {
        final list = await Api.payments(limit: 2000);
        await Exporter.csv(
          'paiements_maishapay_${Exporter.stamp()}',
          ['Date', 'Référence', 'Opérateur', 'Canal', 'Objet', 'Téléphone', 'Devise', 'Montant', 'Statut'],
          [
            for (final p in list)
              [
                dateTime(p.createdAt),
                p.reference,
                p.provider,
                p.channel,
                p.purpose == 'deposit' ? 'Dépôt' : 'Remboursement',
                p.phone,
                p.currency,
                p.amount,
                paymentStatusLabels[p.status],
              ],
          ],
        );
      } else {
        final txns = await Api.allTransactions(type: _type, limit: 5000);
        await Exporter.csv(
          'operations_${Exporter.stamp()}',
          ['Date', 'Référence', 'Membre', 'Opération', 'Moyen', 'Devise', 'Montant', 'Solde après', 'Libellé'],
          [
            for (final t in txns)
              [
                dateTime(t.createdAt),
                t.reference,
                t.member?['full_name'],
                txTypeLabels[t.type],
                methodLabels[t.method],
                t.currency,
                t.amount,
                t.balanceAfter,
                t.description,
              ],
          ],
        );
      }
    }, success: 'Export terminé');
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      scroll: false,
      subtitle: 'Journal de toutes les opérations et des paiements MaishaPay.',
      actions: [HeaderButton(label: 'Exporter Excel', icon: LucideIcons.download, onPressed: _export)],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              PillTabs<bool>(
                selected: _payments,
                onChanged: (v) => setState(() => _payments = v),
                items: const [(false, 'Journal', 0), (true, 'Paiements MaishaPay', 0)],
              ),
              if (!_payments)
                PillTabs<String?>(
                  selected: _type,
                  onChanged: (v) => setState(() => _type = v),
                  items: [(null, 'Tout', 0), for (final e in txTypeLabels.entries) (e.key, e.value, 0)],
                ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _payments
                ? AsyncView<List<Payment>>(
                    load: () => Api.payments(limit: 200),
                    builder: (context, items, _) => items.isEmpty
                        ? const EmptyState(icon: LucideIcons.smartphone, title: 'Aucun paiement')
                        : AppCard(
                            padding: EdgeInsets.zero,
                            child: ListView.separated(
                              itemCount: items.length,
                              separatorBuilder: (_, _) => const Divider(),
                              itemBuilder: (context, i) {
                                final p = items[i];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                                  leading: ProviderLogo(p.provider, size: 42),
                                  title: Text(
                                    '${p.purpose == 'deposit' ? 'Dépôt' : 'Remboursement'} · ${p.provider}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: Text(
                                    '${p.reference} · ${p.phone ?? ''} · ${dateTime(p.createdAt)}',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(money(p.amount, p.currency), style: const TextStyle(fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 4),
                                      StatusChip(paymentStatusLabels[p.status]!, color: StatusChip.generic(p.status)),
                                    ],
                                  ),
                                  onTap: p.isFinal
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
                        ? const EmptyState(icon: LucideIcons.receiptText, title: 'Aucune opération')
                        : AppCard(
                            padding: EdgeInsets.zero,
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                              itemCount: txns.length,
                              separatorBuilder: (_, _) => const Divider(indent: 56),
                              itemBuilder: (context, i) {
                                final t = txns[i];
                                return TxnTile(
                                  type: t.type,
                                  title: '${t.member?['full_name'] ?? ''} — ${txTypeLabels[t.type]}',
                                  subtitle: '${t.reference} · ${methodLabels[t.method]} · ${dateTime(t.createdAt)}',
                                  amount: t.amount,
                                  currency: t.currency,
                                  credit: t.isCredit || t.type == 'loan_repayment',
                                  onTap: () => context.go('/admin/members/${t.memberId}'),
                                );
                              },
                            ),
                          ),
                  ),
          ),
          const SizedBox(height: 20),
        ],
      ),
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
      subtitle: 'Envoyez un message à tous les membres actifs, sur les canaux de votre choix.',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Form(
          key: _form,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Titre'),
                  validator: requiredField,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _body,
                  maxLines: 6,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true),
                  validator: requiredField,
                ),
                const Text('Canaux', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (k, l, i, c) in [
                      ('push', 'Push', LucideIcons.bellRing, AppColors.warning),
                      ('whatsapp', 'WhatsApp', LucideIcons.messageCircle, const Color(0xFF25D366)),
                      ('email', 'E-mail', LucideIcons.mail, AppColors.info),
                    ])
                      FilterChip(
                        avatar: Icon(i, size: 18, color: c),
                        label: Text(l),
                        selected: _channels.contains(k),
                        onSelected: (v) => setState(() => v ? _channels.add(k) : _channels.remove(k)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'L\'annonce apparaît aussi dans les notifications de l\'application.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
                const SizedBox(height: 22),
                BusyButton(
                  label: 'Envoyer l\'annonce',
                  icon: LucideIcons.send,
                  onPressed: () async {
                    if (!_form.currentState!.validate()) return;
                    if (!await confirm(context, 'Envoyer à tous les membres ?', _title.text, ok: 'Envoyer')) return;
                    if (!context.mounted) return;
                    await runAction(context, () async {
                      final n = await Api.broadcast(_title.text.trim(), _body.text.trim(), _channels.toList());
                      if (context.mounted) showMessage(context, 'Annonce envoyée à $n membre(s)');
                      _title.clear();
                      _body.clear();
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
