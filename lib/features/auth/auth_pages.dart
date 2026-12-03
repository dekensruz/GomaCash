import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/modals.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';

/// Logo Goma Cash. Sur fond sombre ([light]), il est posé sur une pastille blanche
/// pour rester lisible.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44, this.light = false});
  final double size;
  final bool light;

  static const asset = 'assets/branding/logo.png';

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(asset, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
    if (!light) return image;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Image.asset(asset, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
    );
  }
}

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.light = false, this.size = 36});
  final bool light;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandMark(size: size, light: light),
      const SizedBox(width: 10),
      Text(
        'Goma Cash',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: size * 0.52,
          letterSpacing: -0.6,
          color: light ? Colors.white : AppColors.text,
        ),
      ),
    ],
  );
}

/// Mise en page d'authentification : formulaire seul sur mobile,
/// panneau de marque + formulaire sur grand écran.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.title, required this.subtitle, required this.children, this.showBack = false});
  final String title, subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final form = SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            children: [
              if (showBack)
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.border),
                    ),
                    onPressed: () => context.canPop() ? context.pop() : context.go('/login'),
                    icon: const Icon(LucideIcons.arrowLeft, color: AppColors.text),
                  ),
                )
              else if (!wide)
                const Align(alignment: Alignment.centerLeft, child: BrandLogo()),
              const SizedBox(height: 36),
              Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30)),
              const SizedBox(height: 8),
              Text(subtitle, style: const TextStyle(color: AppColors.body, fontSize: 15.5, height: 1.45)),
              const SizedBox(height: 32),
              ...children,
            ],
          ),
        ),
      ),
    );

    if (!wide) return Scaffold(backgroundColor: AppColors.surface, body: form);
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Row(
        children: [
          Expanded(child: _BrandPanel()),
          Expanded(child: form),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.heroGradient),
      child: Stack(
        children: [
          Positioned(right: -120, top: -80, child: _glow(360, AppColors.primary)),
          Positioned(left: -80, bottom: -120, child: _glow(320, AppColors.accent)),
          Padding(
            padding: const EdgeInsets.all(48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandLogo(light: true),
                const Spacer(),
                const Text(
                  'La microfinance,\nsimple et transparente.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: -1.4,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Épargne, crédits, remboursements Mobile Money et suivi en temps réel — au même endroit.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 17, height: 1.5),
                ),
                const SizedBox(height: 36),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final l in ['mpesa', 'airtel', 'orange', 'visa', 'mastercard'])
                      Container(
                        width: 64,
                        height: 42,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                        child: Image.asset('assets/logos/$l.png', fit: BoxFit.contain),
                      ),
                  ],
                ),
                const Spacer(),
                Text('© ${DateTime.now().year} Goma Cash', style: TextStyle(color: Colors.white.withValues(alpha: 0.5))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glow(double size, Color c) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [c.withValues(alpha: 0.45), c.withValues(alpha: 0)]),
    ),
  );
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BrandMark(size: 96)
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scaleXY(begin: 0.94, end: 1.04, duration: 900.ms, curve: Curves.easeInOut),
          const SizedBox(height: 18),
          const Text(
            'Goma Cash',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: AppColors.text),
          ).animate().fadeIn(duration: 400.ms),
        ],
      ),
    ),
  );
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
      title: 'Connexion',
      subtitle: 'Heureux de vous revoir. Accédez à votre épargne et à vos crédits.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(LucideIcons.atSign)),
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
                    prefixIcon: const Icon(LucideIcons.lock),
                    suffixIcon: IconButton(
                      icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                  validator: requiredField,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => context.push('/forgot'), child: const Text('Mot de passe oublié ?')),
        ),
        const SizedBox(height: 12),
        BusyButton(label: 'Se connecter', onPressed: _submit),
        const SizedBox(height: 28),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Nouveau chez Goma Cash ?',
                style: TextStyle(color: AppColors.muted.withValues(alpha: 0.9), fontSize: 13),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: () => context.push('/register'), child: const Text('Devenir membre')),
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
        await showAppModal(
          context,
          title: 'Vérifiez vos e-mails',
          subtitle: 'Un lien de confirmation a été envoyé à ${_email.text}. Confirmez votre adresse puis connectez-vous.',
          icon: LucideIcons.mailCheck,
          builder: (c) => FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Compris')),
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
      subtitle: 'Créez votre compte en une minute. Un agent validera ensuite votre adhésion.',
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(LucideIcons.user)),
                validator: requiredField,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone WhatsApp',
                  prefixIcon: Icon(LucideIcons.smartphone),
                  helperText: 'Pour vos notifications WhatsApp et le Mobile Money',
                ),
                validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Numéro invalide' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(LucideIcons.atSign)),
                validator: (v) => (v ?? '').contains('@') ? null : 'E-mail invalide',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  prefixIcon: const Icon(LucideIcons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) => (v ?? '').length < 6 ? '6 caractères minimum' : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        BusyButton(label: 'Créer mon compte', onPressed: _submit),
        const SizedBox(height: 14),
        const Text(
          'En créant un compte, vous acceptez de recevoir les notifications liées à vos opérations.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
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
      subtitle: 'Saisissez votre e-mail : nous vous enverrons un lien de réinitialisation.',
      children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(LucideIcons.atSign)),
        ),
        const SizedBox(height: 22),
        BusyButton(
          label: 'Envoyer le lien',
          onPressed: () async {
            final ok = await runAction(
              context,
              () => Api.resetPassword(_email.text),
              success: 'Lien envoyé. Consultez votre boîte de réception.',
            );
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
    return ListenableBuilder(
      listenable: AppSession.instance,
      builder: (context, _) {
        final p = AppSession.instance.profile;
        final suspended = p?.status == 'suspended';
        final steps = [('Compte créé', true), ('Vérification par un agent', false), ('Ouverture des comptes CDF et USD', false)];
        return Scaffold(
          backgroundColor: AppColors.surface,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(28),
                  children: [
                    Center(
                      child: IconTile(
                        suspended ? LucideIcons.ban : LucideIcons.hourglass,
                        color: suspended ? AppColors.danger : AppColors.primary,
                        size: 72,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      suspended ? 'Compte suspendu' : 'Adhésion en cours de validation',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      suspended
                          ? 'Votre compte est suspendu. Veuillez contacter votre agence Goma Cash.'
                          : 'Merci ${p?.firstName ?? ''} ! Présentez-vous en agence avec une pièce d\'identité. '
                                'Vous serez notifié par WhatsApp, e-mail et dans l\'app dès l\'activation.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.body, height: 1.5),
                    ),
                    if (!suspended) ...[
                      const SizedBox(height: 28),
                      AppCard(
                        child: Column(
                          children: [
                            for (final (i, (label, done)) in steps.indexed)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor: done ? AppColors.success : AppColors.bg,
                                      child: done
                                          ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
                                          : Text(
                                              '${i + 1}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: done ? AppColors.text : AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (p != null) ...[
                      const SizedBox(height: 18),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            'N° membre  ${p.memberNumber}',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    OutlinedButton.icon(
                      onPressed: () => AppSession.instance.reload(),
                      icon: const Icon(LucideIcons.refreshCw),
                      label: const Text('Actualiser'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => AppSession.instance.signOut(), child: const Text('Se déconnecter')),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class NotConfiguredPage extends StatelessWidget {
  const NotConfiguredPage({super.key});
  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(
      body: EmptyState(
        icon: LucideIcons.settings,
        title: 'Configuration manquante',
        message: 'Lancez l\'application avec :\nflutter run --dart-define-from-file=env.json',
      ),
    ),
  );
}
