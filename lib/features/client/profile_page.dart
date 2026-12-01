import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show UserAttributes;

import '../../core/format.dart';
import '../../core/notifications.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, this.embedded = false});

  /// Dans l'espace admin, l'en-tête est fourni par le shell.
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
          appBar: embedded ? null : AppBar(title: const Text('Profil'), titleSpacing: 20),
          body: Constrained(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, embedded ? 24 : 4, 16, 32),
              children: [
                AppCard(
                  child: Row(
                    children: [
                      Stack(
                        children: [
                          Avatar(name: p.displayName, url: p.avatarUrl, size: 68),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Material(
                              color: AppColors.primary,
                              shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => _changeAvatar(context),
                                child: const Padding(
                                  padding: EdgeInsets.all(6),
                                  child: Icon(Icons.photo_camera_rounded, size: 14, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.displayName,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                            ),
                            const SizedBox(height: 2),
                            Text(p.email ?? p.phone ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [_chip(p.memberNumber, AppColors.primary), _chip(roleLabels[p.role]!, AppColors.body)],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _group('Compte', [
                  _tile(
                    Icons.badge_rounded,
                    AppColors.primary,
                    'Mes informations',
                    'Nom, téléphone, adresse…',
                    onTap: () => context.push('/profile/edit'),
                  ),
                  _tile(Icons.calendar_month_rounded, AppColors.info, 'Membre depuis', dateShort(p.createdAt)),
                ]),
                _group('Notifications', [
                  _switch(
                    Icons.notifications_active_rounded,
                    AppColors.warning,
                    'Notifications push',
                    'Sur cet appareil',
                    p.notifyPush,
                    (v) => runAction(context, () => _pref(p, 'notify_push', v)),
                  ),
                  _switchWidget(
                    const _WhatsAppIcon(),
                    'WhatsApp',
                    p.phone ?? 'Aucun numéro',
                    p.notifyWhatsapp,
                    (v) => runAction(context, () => _pref(p, 'notify_whatsapp', v)),
                  ),
                  _switch(
                    Icons.mail_rounded,
                    AppColors.info,
                    'E-mail',
                    p.email ?? 'Aucune adresse',
                    p.notifyEmail,
                    (v) => runAction(context, () => _pref(p, 'notify_email', v)),
                  ),
                  if (kIsWeb)
                    _tile(
                      Icons.desktop_windows_rounded,
                      AppColors.primary,
                      'Notifications du navigateur',
                      NotificationCenter.webPermissionGranted ? 'Activées' : 'Cliquez pour autoriser',
                      onTap: () async {
                        final ok = await NotificationCenter.requestPermission();
                        if (context.mounted) {
                          showMessage(context, ok ? 'Notifications du navigateur activées' : 'Autorisation refusée', error: !ok);
                        }
                      },
                    ),
                ]),
                _group('Sécurité', [
                  _tile(
                    Icons.lock_reset_rounded,
                    AppColors.success,
                    'Changer le mot de passe',
                    null,
                    onTap: () => _changePassword(context),
                  ),
                  _tile(
                    Icons.logout_rounded,
                    AppColors.danger,
                    'Se déconnecter',
                    null,
                    danger: true,
                    onTap: () => AppSession.instance.signOut(),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
    child: Text(
      t,
      style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
    ),
  );

  Widget _group(String title, List<Widget> tiles) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Text(
          title.toUpperCase(),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted, letterSpacing: 0.8),
        ),
      ),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (i, t) in tiles.indexed) ...[if (i > 0) const Divider(indent: 64), t],
          ],
        ),
      ),
    ],
  );

  Widget _tile(IconData icon, Color color, String title, String? sub, {VoidCallback? onTap, bool danger = false}) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    leading: IconTile(icon, color: color, size: 36),
    title: Text(
      title,
      style: TextStyle(fontWeight: FontWeight.w600, color: danger ? AppColors.danger : AppColors.text),
    ),
    subtitle: sub == null ? null : Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
    trailing: onTap == null || danger ? null : const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    onTap: onTap,
  );

  Widget _switch(IconData icon, Color color, String title, String sub, bool value, ValueChanged<bool> onChanged) =>
      _switchWidget(IconTile(icon, color: color, size: 36), title, sub, value, onChanged);

  Widget _switchWidget(Widget leading, String title, String sub, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    secondary: leading,
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
    value: value,
    onChanged: onChanged,
  );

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
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Mot de passe'),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Enregistrer'),
          ),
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

class _WhatsAppIcon extends StatelessWidget {
  const _WhatsAppIcon();
  @override
  Widget build(BuildContext context) => const IconTile(Icons.chat_rounded, color: Color(0xFF25D366), size: 36);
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              AppCard(
                child: Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline_rounded)),
                      validator: requiredField,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Téléphone WhatsApp',
                        prefixIcon: Icon(Icons.phone_iphone_rounded),
                      ),
                      validator: requiredField,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _address,
                      decoration: const InputDecoration(
                        labelText: 'Adresse (quartier, avenue)',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _occupation,
                      decoration: const InputDecoration(
                        labelText: 'Profession / activité',
                        prefixIcon: Icon(Icons.work_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _idNumber,
                      decoration: const InputDecoration(
                        labelText: 'N° pièce d\'identité',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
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
