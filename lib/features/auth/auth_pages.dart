import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(Icons.savings_rounded, color: Colors.white, size: size * 0.52),
    );
  }
}

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.title, required this.subtitle, required this.children, this.showBack = false});
  final String title, subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: showBack ? AppBar() : null,
      body: SafeArea(
        child: Constrained(
          maxWidth: 440,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            children: [
              if (!showBack) ...[
                const Align(alignment: Alignment.centerLeft, child: BrandMark()),
                const SizedBox(height: 28),
              ],
              Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
              const SizedBox(height: 28),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: BrandMark(size: 72)));
}

// ------------------------------------------------------------------ Login
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await runAction(context, () => Api.signIn(_email.text, _password.text));
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Bon retour 👋',
      subtitle: 'Connectez-vous pour gérer votre épargne et vos crédits.',
      children: [
        Form(
          key: _form,
          child: Column(children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(Icons.mail_outline_rounded)),
              validator: requiredField,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _hide,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: requiredField,
            ),
          ]),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Mot de passe oublié ?')),
        ),
        const SizedBox(height: 8),
        BusyButton(label: 'Se connecter', onPressed: _submit),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('Pas encore membre ?', style: TextStyle(color: AppColors.muted)),
          TextButton(onPressed: () => context.push('/register'), child: const Text('Adhérer')),
        ]),
      ],
    );
  }
}

// --------------------------------------------------------------- Register
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController(text: '+243');
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await runAction(context, () async {
      final r = await Api.signUp(
        email: _email.text,
        password: _password.text,
        fullName: _name.text.trim(),
        phone: _phone.text.replaceAll(' ', ''),
      );
      if (r.session == null && mounted) {
        await showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Vérifiez vos e-mails'),
            content: Text('Un lien de confirmation a été envoyé à ${_email.text}. Confirmez votre adresse puis connectez-vous.'),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        );
        if (mounted) context.go('/login');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      showBack: true,
      title: 'Devenir membre',
      subtitle: 'Créez votre compte. Un agent validera votre adhésion.',
      children: [
        Form(
          key: _form,
          child: Column(children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline_rounded)),
              validator: requiredField,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Téléphone (WhatsApp)',
                prefixIcon: Icon(Icons.phone_outlined),
                helperText: 'Utilisé pour les notifications WhatsApp et le Mobile Money',
              ),
              validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Numéro invalide' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(Icons.mail_outline_rounded)),
              validator: (v) => (v ?? '').contains('@') ? null : 'E-mail invalide',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: _hide,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) => (v ?? '').length < 6 ? '6 caractères minimum' : null,
            ),
          ]),
        ),
        const SizedBox(height: 24),
        BusyButton(label: "Créer mon compte", onPressed: _submit),
      ],
    );
  }
}

// ----------------------------------------------------------------- Forgot
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _email = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      showBack: true,
      title: 'Mot de passe oublié',
      subtitle: 'Recevez un lien de réinitialisation par e-mail.',
      children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(Icons.mail_outline_rounded)),
        ),
        const SizedBox(height: 20),
        BusyButton(
          label: 'Envoyer le lien',
          onPressed: () async {
            final ok = await runAction(context, () => Api.resetPassword(_email.text),
                success: 'Lien envoyé. Consultez votre boîte de réception.');
            if (ok && context.mounted) context.pop();
          },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Pending
class PendingPage extends StatelessWidget {
  const PendingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = AppSession.instance.profile;
    final suspended = p?.status == 'suspended';
    return Scaffold(
      body: SafeArea(
        child: Constrained(
          maxWidth: 440,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                EmptyState(
                  icon: suspended ? Icons.block_rounded : Icons.hourglass_top_rounded,
                  title: suspended ? 'Compte suspendu' : 'Adhésion en cours de validation',
                  message: suspended
                      ? 'Votre compte est suspendu. Veuillez contacter votre agence Goma Cash.'
                      : 'Merci ${p?.firstName ?? ''} ! Présentez-vous à une agence avec une pièce d\'identité, '
                          'ou patientez : vous serez notifié dès que votre compte sera activé.',
                ),
                if (p != null)
                  Text('N° membre : ${p.memberNumber}',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
                const SizedBox(height: 32),
                OutlinedButton.icon(
                  onPressed: () => AppSession.instance.reload(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Actualiser'),
                ),
                const SizedBox(height: 12),
                TextButton(onPressed: () => AppSession.instance.signOut(), child: const Text('Se déconnecter')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NotConfiguredPage extends StatelessWidget {
  const NotConfiguredPage({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
        home: Scaffold(
          body: EmptyState(
            icon: Icons.settings_outlined,
            title: 'Configuration manquante',
            message: 'Lancez l\'application avec :\nflutter run --dart-define-from-file=env.json',
          ),
        ),
      );
}
