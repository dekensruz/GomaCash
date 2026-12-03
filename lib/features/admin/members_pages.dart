import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../core/export/exporter.dart';
import '../../core/format.dart';
import '../../core/modals.dart';
import '../../core/notifications.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';
import '../client/loans_pages.dart' show LoanCard;
import '../client/savings_page.dart' show exportStatement, showTxnDetails;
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

  Future<void> _export() async {
    await runAction(context, () async {
      final list = await Api.members(status: _status, search: _search);
      await Exporter.csv(
        'membres_${Exporter.stamp()}',
        ['N° membre', 'Nom', 'Téléphone', 'E-mail', 'Adresse', 'Profession', 'Rôle', 'Statut', 'Inscrit le'],
        [
          for (final m in list)
            [
              m.memberNumber,
              m.fullName,
              m.phone,
              m.email,
              m.address,
              m.occupation,
              roleLabels[m.role],
              memberStatusLabels[m.status],
              dateShort(m.createdAt),
            ],
        ],
      );
    }, success: 'Liste exportée');
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return AdminPage(
      scroll: false,
      subtitle: 'Validez les adhésions, gérez les comptes et les opérations au guichet.',
      actions: [
        HeaderButton(label: 'Exporter', icon: LucideIcons.download, onPressed: _export),
        HeaderButton(
          label: 'Inscrire un membre',
          icon: LucideIcons.userPlus,
          primary: true,
          onPressed: () => context.go('/admin/members/new'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: wide ? 340 : double.infinity,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Rechercher un nom, un téléphone, un n°…',
                    prefixIcon: Icon(LucideIcons.search),
                    isDense: true,
                  ),
                  onSubmitted: (v) => setState(() {
                    _search = v;
                    _key++;
                  }),
                ),
              ),
              ListenableBuilder(
                listenable: NotificationCenter.instance,
                builder: (context, _) => PillTabs<String?>(
                  selected: _status,
                  onChanged: (v) => setState(() {
                    _status = v;
                    _key++;
                  }),
                  items: [
                    (null, 'Tous', 0),
                    ('pending', 'En attente', NotificationCenter.instance.count('pending_members')),
                    ('active', 'Actifs', 0),
                    ('suspended', 'Suspendus', 0),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: AsyncView<List<Profile>>(
              key: ValueKey(_key),
              load: () => Api.members(status: _status, search: _search),
              builder: (context, members, reload) => members.isEmpty
                  ? const EmptyState(icon: LucideIcons.users, title: 'Aucun membre trouvé')
                  : AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          if (wide) const _HeaderRow(cells: [('Membre', 3), ('Téléphone', 2), ('Inscrit le', 2), ('Statut', 2)]),
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: reload,
                              child: ListView.separated(
                                itemCount: members.length,
                                separatorBuilder: (_, _) => const Divider(),
                                itemBuilder: (context, i) => _MemberRow(m: members[i], wide: wide),
                              ),
                            ),
                          ),
                        ],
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

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.cells});
  final List<(String, int)> cells;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (final (label, flex) in cells)
            Expanded(
              flex: flex,
              child: Text(
                label.toUpperCase(),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.6),
              ),
            ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.m, required this.wide});
  final Profile m;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final status = m.isStaff
        ? StatusChip(roleLabels[m.role]!, color: AppColors.info)
        : StatusChip(memberStatusLabels[m.status]!, color: StatusChip.generic(m.status));
    final ident = Row(
      children: [
        Avatar(name: m.displayName, url: m.avatarUrl, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.displayName,
                style: const TextStyle(fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                wide ? m.memberNumber : '${m.memberNumber} · ${m.phone ?? ''}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
    return InkWell(
      onTap: () => context.go('/admin/members/${m.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: wide
            ? Row(
                children: [
                  Expanded(flex: 3, child: ident),
                  Expanded(
                    flex: 2,
                    child: Text(m.phone ?? '—', style: const TextStyle(color: AppColors.body)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(dateShort(m.createdAt), style: const TextStyle(color: AppColors.body)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Align(alignment: Alignment.centerLeft, child: status),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: ident),
                  status,
                ],
              ),
      ),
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
      actions: [HeaderButton(label: 'Membres', icon: LucideIcons.arrowLeft, onPressed: () => context.go('/admin/members'))],
      child: AsyncView<_MemberData>(
        load: _load,
        builder: (context, d, _) {
          final m = d.profile;
          final me = AppSession.instance.profile!;
          final wide = MediaQuery.sizeOf(context).width >= 1100;
          final header = AppCard(
            child: Wrap(
              spacing: 20,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Avatar(name: m.displayName, url: m.avatarUrl, size: 68),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(m.displayName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                    const SizedBox(height: 2),
                    Text('${m.memberNumber} · ${roleLabels[m.role]}', style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 8),
                    StatusChip(memberStatusLabels[m.status]!, color: StatusChip.generic(m.status)),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (m.status != 'active')
                      HeaderButton(
                        label: 'Valider l\'adhésion',
                        icon: LucideIcons.badgeCheck,
                        primary: true,
                        onPressed: () => runAction(
                          context,
                          () => Api.setMemberStatus(m.id, 'active'),
                          success: 'Membre activé — comptes ouverts et membre notifié',
                        ),
                      ),
                    if (m.status == 'active' && m.id != me.id)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42), foregroundColor: AppColors.danger),
                        onPressed: () async {
                          if (await confirm(
                                context,
                                'Suspendre ce membre ?',
                                'Il ne pourra plus effectuer d\'opérations.',
                                danger: true,
                                ok: 'Suspendre',
                              ) &&
                              context.mounted) {
                            await runAction(context, () => Api.setMemberStatus(m.id, 'suspended'), success: 'Membre suspendu');
                          }
                        },
                        icon: const Icon(LucideIcons.ban, size: 18),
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
                        child: IgnorePointer(
                          child: HeaderButton(label: 'Rôle', icon: LucideIcons.userCog, onPressed: () {}),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );

          final accounts = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Comptes d\'épargne'),
              if (d.accounts.isEmpty)
                const AppCard(
                  child: Text(
                    'Les comptes seront ouverts à la validation de l\'adhésion.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else
                for (final a in d.accounts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconTile(LucideIcons.wallet, color: a.currency == 'USD' ? AppColors.primary : AppColors.success),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Épargne ${a.currency}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(a.accountNumber, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                                  ],
                                ),
                              ),
                              Text(
                                money(a.balance, a.currency),
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              HeaderButton(
                                label: 'Dépôt',
                                icon: LucideIcons.arrowDownLeft,
                                primary: true,
                                onPressed: m.isActive ? () => _movement(context, a, deposit: true) : null,
                              ),
                              HeaderButton(
                                label: 'Retrait',
                                icon: LucideIcons.arrowUpRight,
                                onPressed: m.isActive ? () => _movement(context, a, deposit: false) : null,
                              ),
                              HeaderButton(
                                label: 'Relevé',
                                icon: LucideIcons.download,
                                onPressed: () => exportStatement(context, a, memberName: m.displayName),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );

          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Informations'),
              AppCard(
                child: Column(
                  children: [
                    InfoRow('Téléphone', m.phone ?? '—'),
                    InfoRow('E-mail', m.email ?? '—'),
                    InfoRow('Adresse', m.address ?? '—'),
                    InfoRow('Profession', m.occupation ?? '—'),
                    InfoRow('Pièce d\'identité', m.idNumber ?? '—'),
                    InfoRow('Inscrit le', dateShort(m.createdAt)),
                  ],
                ),
              ),
            ],
          );

          final activity = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Crédits'),
              if (d.loans.isEmpty)
                const AppCard(
                  child: Text('Aucun crédit.', style: TextStyle(color: AppColors.muted)),
                )
              else
                for (final l in d.loans)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LoanCard(loan: l, onTap: () => context.go('/admin/loans/${l.id}')),
                  ),
              const SectionTitle('Dernières opérations'),
              if (d.txns.isEmpty)
                const AppCard(
                  child: Text('Aucune opération.', style: TextStyle(color: AppColors.muted)),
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
                          title: t.description ?? txTypeLabels[t.type]!,
                          subtitle: '${t.reference} · ${dateTime(t.createdAt)}',
                          amount: t.amount,
                          currency: t.currency,
                          credit: t.isCredit,
                          onTap: () => showTxnDetails(context, t),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Column(children: [accounts, info])),
                    const SizedBox(width: 24),
                    Expanded(child: activity),
                  ],
                )
              else ...[
                accounts,
                info,
                activity,
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _movement(BuildContext context, SavingsAccount a, {required bool deposit}) async {
    final r = await askAmount(
      context,
      title: deposit ? 'Dépôt en espèces' : 'Retrait en espèces',
      currency: a.currency,
      subtitle: 'Compte ${a.accountNumber} · solde ${money(a.balance, a.currency)}',
      max: deposit ? null : a.balance,
      withNote: true,
    );
    if (r == null || !context.mounted) return;
    await runAction(
      context,
      () => deposit ? Api.staffDeposit(a.id, r.amount, r.note) : Api.staffWithdraw(a.id, r.amount, r.note),
      success: deposit ? 'Dépôt enregistré — membre notifié' : 'Retrait enregistré — membre notifié',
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
      subtitle: 'Pour les membres sans smartphone. Un mot de passe temporaire est généré.',
      actions: [HeaderButton(label: 'Membres', icon: LucideIcons.arrowLeft, onPressed: () => context.go('/admin/members'))],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Form(
          key: _form,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nom complet *'),
                  validator: requiredField,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Téléphone WhatsApp *'),
                  validator: requiredField,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail (facultatif)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  decoration: const InputDecoration(labelText: 'Adresse'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _occupation,
                        decoration: const InputDecoration(labelText: 'Profession'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _idNumber,
                        decoration: const InputDecoration(labelText: 'N° pièce d\'identité'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _activate,
                  onChanged: (v) => setState(() => _activate = v),
                  title: const Text('Valider l\'adhésion immédiatement', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Ouvre les comptes CDF et USD et envoie le message de bienvenue'),
                ),
                const SizedBox(height: 16),
                BusyButton(
                  label: 'Inscrire le membre',
                  icon: LucideIcons.userPlus,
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
                      await showAppModal(
                        context,
                        title: 'Membre inscrit',
                        subtitle: 'Communiquez ces identifiants au membre. Il pourra changer son mot de passe depuis son profil.',
                        icon: LucideIcons.circleCheck,
                        iconColor: AppColors.success,
                        builder: (c) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
                              child: SelectableText(
                                'Identifiant : ${r['email']}\n'
                                '${r['temporary_password'] != null ? 'Mot de passe temporaire : ${r['temporary_password']}' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.w600, height: 1.6),
                              ),
                            ),
                            const SizedBox(height: 20),
                            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Voir la fiche du membre')),
                          ],
                        ),
                      );
                      if (context.mounted) context.go('/admin/members/${r['id']}');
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
