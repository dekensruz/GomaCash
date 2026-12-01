import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show UserAttributes;

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, this.embedded = false});

  /// Dans l'espace admin, l'AppBar est fournie par le shell.
  final bool embedded;

  Future<void> _changeAvatar(BuildContext context) async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 80);
    if (img == null || !context.mounted) return;
    final bytes = await img.readAsBytes();
    final ext = img.name.split('.').last.toLowerCase().replaceAll('jpg', 'jpeg');
    if (!context.mounted) return;
    await runAction(context, () async {
      await Api.uploadAvatar(bytes, ext);
      await AppSession.instance.reload();
    }, success: 'Photo mise à jour');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSession.instance,
      builder: (context, _) {
        final p = AppSession.instance.profile;
        if (p == null) return const SizedBox.shrink();
        return Scaffold(
          appBar: embedded ? null : AppBar(title: const Text('Mon profil'), titleSpacing: 20),
          body: Constrained(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Center(
                  child: Stack(children: [
                    Avatar(name: p.displayName, url: p.avatarUrl, size: 88),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: InkWell(
                        onTap: () => _changeAvatar(context),
                        child: const CircleAvatar(
                          radius: 16,
                          backgroundColor: AppColors.primary,
                          child: Icon(Icons.camera_alt_rounded, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Text(p.displayName,
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                Text('${p.memberNumber} · ${roleLabels[p.role]}',
                    textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
                const SectionTitle('Informations'),
                PaddedCard(
                  child: Column(children: [
                    InfoRow('Téléphone', p.phone ?? '—'),
                    InfoRow('E-mail', p.email ?? '—'),
                    InfoRow('Adresse', p.address ?? '—'),
                    InfoRow('Profession', p.occupation ?? '—'),
                    InfoRow('Membre depuis', dateShort(p.createdAt)),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/profile/edit'),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Modifier mes informations'),
                    ),
                  ]),
                ),
                const SectionTitle('Notifications'),
                Card(
                  child: Column(children: [
                    SwitchListTile(
                      title: const Text('Notifications push'),
                      secondary: const Icon(Icons.notifications_active_outlined),
                      value: p.notifyPush,
                      onChanged: (v) => runAction(context, () => _pref(p, 'notify_push', v)),
                    ),
                    SwitchListTile(
                      title: const Text('WhatsApp'),
                      secondary: const Icon(Icons.chat_outlined),
                      value: p.notifyWhatsapp,
                      onChanged: (v) => runAction(context, () => _pref(p, 'notify_whatsapp', v)),
                    ),
                    SwitchListTile(
                      title: const Text('E-mail'),
                      secondary: const Icon(Icons.mail_outline_rounded),
                      value: p.notifyEmail,
                      onChanged: (v) => runAction(context, () => _pref(p, 'notify_email', v)),
                    ),
                  ]),
                ),
                const SectionTitle('Sécurité'),
                Card(
                  child: Column(children: [
                    ListTile(
                      leading: const Icon(Icons.lock_reset_rounded),
                      title: const Text('Changer le mot de passe'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _changePassword(context),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
                      title: const Text('Se déconnecter', style: TextStyle(color: AppColors.danger)),
                      onTap: () => AppSession.instance.signOut(),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pref(Profile p, String key, bool v) async {
    await Api.updateProfile(p.id, {key: v});
    await AppSession.instance.reload();
  }

  Future<void> _changePassword(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nouveau mot de passe'),
        content: TextField(controller: ctrl, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (ctrl.text.length < 6) return showMessage(context, '6 caractères minimum', error: true);
    await runAction(context, () async {
      await sb.auth.updateUser(UserAttributes(password: ctrl.text));
    }, success: 'Mot de passe modifié');
  }
}

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});
  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final Profile p = AppSession.instance.profile!;
  late final _name = TextEditingController(text: p.fullName);
  late final _phone = TextEditingController(text: p.phone);
  late final _address = TextEditingController(text: p.address);
  late final _occupation = TextEditingController(text: p.occupation);
  late final _idNumber = TextEditingController(text: p.idNumber);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mes informations')),
      body: Constrained(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet'), validator: requiredField),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Téléphone (WhatsApp)'),
                validator: requiredField,
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _address, decoration: const InputDecoration(labelText: 'Adresse (quartier, avenue)')),
              const SizedBox(height: 12),
              TextFormField(controller: _occupation, decoration: const InputDecoration(labelText: 'Profession / activité')),
              const SizedBox(height: 12),
              TextFormField(controller: _idNumber, decoration: const InputDecoration(labelText: 'N° pièce d\'identité')),
              const SizedBox(height: 24),
              BusyButton(
                label: 'Enregistrer',
                onPressed: () async {
                  if (!_form.currentState!.validate()) return;
                  final ok = await runAction(context, () async {
                    await Api.updateProfile(p.id, {
                      'full_name': _name.text.trim(),
                      'phone': _phone.text.trim(),
                      'address': _address.text.trim(),
                      'occupation': _occupation.text.trim(),
                      'id_number': _idNumber.text.trim(),
                    });
                    await AppSession.instance.reload();
                  }, success: 'Informations enregistrées');
                  if (ok && context.mounted) context.pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
