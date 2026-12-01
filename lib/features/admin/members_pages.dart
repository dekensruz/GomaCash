import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import '../client/loans_pages.dart' show LoanCard;
import 'admin_shell.dart';

// ================================================================ Liste
class MembersPage extends StatefulWidget {
  const MembersPage({super.key});
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  String? _status;
  String _search = '';
  int _key = 0;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Membres',
      scroll: false,
      actions: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => context.go('/admin/members/new'),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
          label: const Text('Inscrire'),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          decoration: const InputDecoration(
            hintText: 'Rechercher (nom, téléphone, n° membre)',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onSubmitted: (v) => setState(() {
            _search = v;
            _key++;
          }),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final (v, l) in [(null, 'Tous'), ('pending', 'En attente'), ('active', 'Actifs'), ('suspended', 'Suspendus')])
            ChoiceChip(
              label: Text(l),
              selected: _status == v,
              onSelected: (_) => setState(() {
                _status = v;
                _key++;
              }),
            ),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: AsyncView<List<Profile>>(
            key: ValueKey(_key),
            load: () => Api.members(status: _status, search: _search),
            builder: (context, members, reload) => members.isEmpty
                ? const EmptyState(icon: Icons.people_outline_rounded, title: 'Aucun membre trouvé')
                : RefreshIndicator(
                    onRefresh: reload,
                    child: Card(
                      child: ListView.separated(
                        itemCount: members.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, i) {
                          final m = members[i];
                          return ListTile(
                            onTap: () => context.go('/admin/members/${m.id}'),
                            leading: Avatar(name: m.displayName, url: m.avatarUrl, size: 40),
                            title: Text(m.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('${m.memberNumber} · ${m.phone ?? m.email ?? ''}'),
                            trailing: m.isStaff
                                ? StatusChip(roleLabels[m.role]!, color: AppColors.info)
                                : StatusChip(memberStatusLabels[m.status]!, color: StatusChip.generic(m.status)),
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
      ]),
    );
  }
}

// ================================================================ Détail
class _MemberData {
  final Profile profile;
  final List<SavingsAccount> accounts;
  final List<Loan> loans;
  final List<Txn> txns;
  _MemberData(this.profile, this.accounts, this.loans, this.txns);
}

class MemberDetailPage extends StatelessWidget {
  const MemberDetailPage({super.key, required this.id});
  final String id;

  Future<_MemberData> _load() async {
    final r = await Future.wait([
      Api.profile(id),
      Api.accounts(id),
      Api.loans(memberId: id),
      Api.transactions(memberId: id, limit: 30),
    ]);
    return _MemberData(r[0] as Profile, r[1] as List<SavingsAccount>, r[2] as List<Loan>, r[3] as List<Txn>);
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Fiche membre',
      actions: [TextButton.icon(onPressed: () => context.go('/admin/members'), icon: const Icon(Icons.arrow_back), label: const Text('Membres'))],
      child: AsyncView<_MemberData>(
        load: _load,
        builder: (context, d, _) {
          final m = d.profile;
          final me = AppSession.instance.profile!;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PaddedCard(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                spacing: 20,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Avatar(name: m.displayName, url: m.avatarUrl, size: 64),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(m.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                    Text('${m.memberNumber} · ${roleLabels[m.role]}', style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 6),
                    StatusChip(memberStatusLabels[m.status]!, color: StatusChip.generic(m.status)),
                  ]),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (m.status != 'active')
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                        onPressed: () => runAction(context, () => Api.setMemberStatus(m.id, 'active'),
                            success: 'Membre activé — comptes ouverts'),
                        icon: const Icon(Icons.verified_rounded, size: 20),
                        label: const Text('Valider l\'adhésion'),
                      ),
                    if (m.status == 'active' && m.id != me.id)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: AppColors.danger),
                        onPressed: () async {
                          if (await confirm(context, 'Suspendre ce membre ?', 'Il ne pourra plus effectuer d\'opérations.',
                                  danger: true) &&
                              context.mounted) {
                            await runAction(context, () => Api.setMemberStatus(m.id, 'suspended'), success: 'Membre suspendu');
                          }
                        },
                        icon: const Icon(Icons.block_rounded, size: 20),
                        label: const Text('Suspendre'),
                      ),
                    if (me.isAdmin && m.id != me.id)
                      PopupMenuButton<String>(
                        tooltip: 'Changer le rôle',
                        onSelected: (r) => runAction(context, () => Api.setMemberRole(m.id, r), success: 'Rôle modifié'),
                        itemBuilder: (_) => [
                          for (final r in roleLabels.entries)
                            PopupMenuItem(value: r.key, enabled: r.key != m.role, child: Text(r.value)),
                        ],
                        child: const Chip(avatar: Icon(Icons.badge_outlined, size: 18), label: Text('Rôle')),
                      ),
                  ]),
                ],
              ),
            ),
            const SectionTitle('Informations'),
            PaddedCard(
              child: Column(children: [
                InfoRow('Téléphone', m.phone ?? '—'),
                InfoRow('E-mail', m.email ?? '—'),
                InfoRow('Adresse', m.address ?? '—'),
                InfoRow('Profession', m.occupation ?? '—'),
                InfoRow('Pièce d\'identité', m.idNumber ?? '—'),
                InfoRow('Inscrit le', dateShort(m.createdAt)),
              ]),
            ),
            const SectionTitle('Comptes d\'épargne'),
            if (d.accounts.isEmpty)
              const PaddedCard(
                  child: Text('Les comptes seront créés à la validation de l\'adhésion.', style: TextStyle(color: AppColors.muted)))
            else
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final a in d.accounts)
                  SizedBox(
                    width: 320,
                    child: PaddedCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.accountNumber, style: const TextStyle(color: AppColors.muted)),
                        const SizedBox(height: 4),
                        Text(money(a.balance, a.currency), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
                              onPressed: m.isActive ? () => _movement(context, a, deposit: true) : null,
                              child: const Text('Dépôt'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                              onPressed: m.isActive ? () => _movement(context, a, deposit: false) : null,
                              child: const Text('Retrait'),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
              ]),
            const SectionTitle('Crédits'),
            if (d.loans.isEmpty)
              const PaddedCard(child: Text('Aucun crédit.', style: TextStyle(color: AppColors.muted)))
            else
              for (final l in d.loans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: LoanCard(loan: l, onTap: () => context.go('/admin/loans/${l.id}')),
                ),
            const SectionTitle('Dernières opérations'),
            if (d.txns.isEmpty)
              const PaddedCard(child: Text('Aucune opération.', style: TextStyle(color: AppColors.muted)))
            else
              PaddedCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(children: [
                  for (final t in d.txns)
                    TxnTile(
                      title: t.description ?? txTypeLabels[t.type]!,
                      subtitle: '${t.reference} · ${dateTime(t.createdAt)}',
                      amount: t.amount,
                      currency: t.currency,
                      credit: t.isCredit,
                    ),
                ]),
              ),
          ]);
        },
      ),
    );
  }

  Future<void> _movement(BuildContext context, SavingsAccount a, {required bool deposit}) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(deposit ? 'Dépôt en espèces' : 'Retrait en espèces'),
        content: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Compte ${a.accountNumber} · solde ${money(a.balance, a.currency)}',
                style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            TextFormField(
              controller: amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Montant (${a.currency})'),
              validator: amountField,
            ),
            const SizedBox(height: 12),
            TextFormField(controller: note, decoration: const InputDecoration(labelText: 'Libellé (facultatif)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final value = parseAmount(amount.text);
    final label = note.text.trim().isEmpty ? null : note.text.trim();
    await runAction(
      context,
      () => deposit ? Api.staffDeposit(a.id, value, label) : Api.staffWithdraw(a.id, value, label),
      success: deposit ? 'Dépôt enregistré' : 'Retrait enregistré',
    );
  }
}

// ======================================================= Inscription au guichet
class NewMemberPage extends StatefulWidget {
  const NewMemberPage({super.key});
  @override
  State<NewMemberPage> createState() => _NewMemberPageState();
}

class _NewMemberPageState extends State<NewMemberPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController(text: '+243');
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _occupation = TextEditingController();
  final _idNumber = TextEditingController();
  bool _activate = true;

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      title: 'Inscrire un membre',
      child: Constrained(
        maxWidth: 560,
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text(
              'Pour les membres sans smartphone. Un compte est créé avec un mot de passe temporaire '
              'que le membre pourra changer.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet *'), validator: requiredField),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Téléphone (WhatsApp) *'),
              validator: requiredField,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-mail (facultatif)'),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Adresse')),
            const SizedBox(height: 12),
            TextFormField(controller: _occupation, decoration: const InputDecoration(labelText: 'Profession / activité')),
            const SizedBox(height: 12),
            TextFormField(controller: _idNumber, decoration: const InputDecoration(labelText: 'N° pièce d\'identité')),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _activate,
              onChanged: (v) => setState(() => _activate = v),
              title: const Text('Valider l\'adhésion immédiatement'),
              subtitle: const Text('Ouvre les comptes CDF et USD'),
            ),
            const SizedBox(height: 16),
            BusyButton(
              label: 'Inscrire le membre',
              onPressed: () async {
                if (!_form.currentState!.validate()) return;
                await runAction(context, () async {
                  final r = await Api.createMember({
                    'full_name': _name.text.trim(),
                    'phone': _phone.text.trim(),
                    'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
                    'address': _address.text.trim(),
                    'occupation': _occupation.text.trim(),
                    'id_number': _idNumber.text.trim(),
                    'activate': _activate,
                  });
                  if (!context.mounted) return;
                  await showDialog(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Membre inscrit'),
                      content: SelectableText(
                        'Identifiant : ${r['email']}\n'
                        '${r['temporary_password'] != null ? 'Mot de passe temporaire : ${r['temporary_password']}' : ''}',
                      ),
                      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
                    ),
                  );
                  if (context.mounted) context.go('/admin/members/${r['id']}');
                });
              },
            ),
          ]),
        ),
      ),
    );
  }
}
