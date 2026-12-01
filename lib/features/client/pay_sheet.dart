import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

const _mobileOperators = [
  ('MPESA', 'M-Pesa', 'Vodacom'),
  ('AIRTEL', 'Airtel Money', 'Airtel'),
  ('ORANGE', 'Orange Money', 'Orange'),
];

const _cards = [('VISA', 'Visa', 'Carte bancaire'), ('MASTERCARD', 'Mastercard', 'Carte bancaire')];

/// Feuille de paiement MaishaPay : dépôt ([account]) ou remboursement ([loan]).
Future<void> showPaySheet(BuildContext context, {SavingsAccount? account, Loan? loan, double? suggested}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PaySheet(account: account, loan: loan, suggested: suggested),
  );
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({this.account, this.loan, this.suggested});
  final SavingsAccount? account;
  final Loan? loan;
  final double? suggested;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

enum _Step { form, waiting, done }

class _PaySheetState extends State<_PaySheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.suggested?.toStringAsFixed((widget.account?.currency ?? widget.loan?.currency) == 'CDF' ? 0 : 2) ?? '',
  );
  final _phone = TextEditingController(text: AppSession.instance.profile?.phone ?? '+243');
  String _channel = 'MOBILEMONEY';
  String _provider = 'MPESA';
  _Step _step = _Step.form;
  Payment? _payment;
  String? _error;
  Timer? _timer;
  int _polls = 0;

  String get _currency => widget.account?.currency ?? widget.loan!.currency;
  bool get _isDeposit => widget.account != null;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _pay() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _error = null);
    try {
      final p = await Api.initPayment(
        purpose: _isDeposit ? 'deposit' : 'loan_repayment',
        accountId: widget.account?.id,
        loanId: widget.loan?.id,
        amount: parseAmount(_amount.text),
        channel: _channel,
        provider: _provider,
        phone: _phone.text,
      );
      setState(() {
        _payment = p;
        _step = _Step.waiting;
      });
      if (_channel == 'CARD' && p.paymentPage != null) {
        await launchUrl(Uri.parse(p.paymentPage!), mode: LaunchMode.externalApplication);
      }
      _timer?.cancel();
      _polls = 0;
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  void _backToForm() {
    _timer?.cancel();
    setState(() {
      _step = _Step.form;
      _payment = null;
      _polls = 0;
      _error = null;
    });
  }

  Future<void> _check() async {
    if (_payment == null) return;
    _polls++;
    try {
      final p = await Api.checkPayment(_payment!.id);
      if (!mounted) return;
      setState(() => _payment = p);
      if (p.isFinal) {
        _timer?.cancel();
        setState(() => _step = _Step.done);
      }
    } catch (_) {}
    if (_polls > 150) _timer?.cancel(); // ~10 min, ensuite le serveur expire le paiement
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: switch (_step) {
          _Step.form => _buildForm(),
          _Step.waiting => _buildWaiting(),
          _Step.done => _buildDone(),
        },
      ),
    );
  }

  Widget _buildForm() {
    final options = _channel == 'CARD' ? _cards : _mobileOperators;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isDeposit ? 'Déposer de l\'argent' : 'Rembourser mon crédit',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              _isDeposit
                  ? 'Vers l\'épargne $_currency · ${widget.account!.accountNumber}'
                  : '${widget.loan!.loanNumber} · reste ${money(widget.loan!.remaining, _currency)}',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            // Montant façon terminal de paiement
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  const Text(
                    'Montant',
                    style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  TextFormField(
                    controller: _amount,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1, color: AppColors.text),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      hintText: '0',
                      suffixText: _currency == 'USD' ? '\$' : 'FC',
                      suffixStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.muted),
                    ),
                    validator: (v) {
                      final err = amountField(v);
                      if (err != null) return err;
                      if (!_isDeposit && parseAmount(v!) > widget.loan!.remaining + 0.009) return 'Supérieur au reste à payer';
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            if (_currency == 'USD') ...[
              _MethodSwitch(
                value: _channel,
                onChanged: (c) => setState(() {
                  _channel = c;
                  _provider = c == 'CARD' ? 'VISA' : 'MPESA';
                }),
              ),
              const SizedBox(height: 14),
            ],
            const Text('Payer avec', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            for (final (code, name, sub) in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProviderTile(
                  code: code,
                  name: name,
                  subtitle: sub,
                  selected: _provider == code,
                  onTap: () => setState(() => _provider = code),
                ),
              ),
            if (_channel == 'MOBILEMONEY') ...[
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Numéro Mobile Money', prefixIcon: Icon(Icons.phone_iphone_rounded)),
                validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Numéro invalide' : null,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_channel == 'MOBILEMONEY') ...[
              const SizedBox(height: 12),
              const _Hint(
                icon: Icons.account_balance_wallet_outlined,
                text:
                    "Vérifiez que votre solde couvre le montant et les frais de l'opérateur : "
                    "sans solde suffisant, aucune demande de confirmation n'est envoyée sur votre téléphone.",
              ),
            ],
            const SizedBox(height: 20),
            BusyButton(label: 'Continuer', icon: Icons.lock_rounded, onPressed: _pay),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.verified_user_rounded, size: 14, color: AppColors.muted),
                SizedBox(width: 6),
                Text('Paiement sécurisé par MaishaPay', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaiting() {
    final card = _channel == 'CARD';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              const SizedBox(width: 92, height: 92, child: CircularProgressIndicator(strokeWidth: 3)),
              ProviderLogo(_provider, size: 64),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            card ? 'Finalisez le paiement par carte' : 'Confirmez sur votre téléphone',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            card
                ? 'Une page de paiement sécurisée s\'est ouverte. Revenez ici une fois le paiement terminé.'
                : 'Une demande de ${money(_payment!.amount, _currency)} a été envoyée au ${_phone.text}. Saisissez votre code PIN pour valider.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.body, height: 1.45),
          ),
          const SizedBox(height: 10),
          Text('Réf. ${_payment!.reference}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 24),
          if (card && _payment!.paymentPage != null) ...[
            OutlinedButton(
              onPressed: () => launchUrl(Uri.parse(_payment!.paymentPage!), mode: LaunchMode.externalApplication),
              child: const Text('Rouvrir la page de paiement'),
            ),
            const SizedBox(height: 8),
          ],
          if (!card && _polls >= 6) ...[_NoPromptHelp(provider: _provider, onRetry: _backToForm), const SizedBox(height: 16)],
          BusyButton(label: 'J\'ai validé, vérifier', outlined: true, onPressed: _check),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer (le paiement continue)')),
        ],
      ),
    );
  }

  Widget _buildDone() {
    final ok = _payment!.status == 'success';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 400),
            curve: Curves.elasticOut,
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: ok ? AppColors.success : AppColors.danger, shape: BoxShape.circle),
              child: Icon(ok ? Icons.check_rounded : Icons.close_rounded, color: Colors.white, size: 46),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            ok ? 'Paiement réussi' : 'Paiement ${paymentStatusLabels[_payment!.status]?.toLowerCase()}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          if (ok)
            Text(
              money(_payment!.amount, _currency),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1),
            ),
          const SizedBox(height: 6),
          if (ok)
            Text(
              _isDeposit ? 'crédités sur votre épargne.' : 'imputés sur votre crédit.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.body),
            )
          else ...[
            if (_payment!.failureReason != null) ...[
              const SizedBox(height: 6),
              _Hint(icon: Icons.info_outline_rounded, text: _payment!.failureReason!, danger: true),
            ],
            const SizedBox(height: 10),
            const Text(
              "Aucun montant n'a été prélevé.",
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.body),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _backToForm,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Terminé'),
          ),
        ],
      ),
    );
  }
}

class _MethodSwitch extends StatelessWidget {
  const _MethodSwitch({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String v, String label, IconData icon) => Expanded(
      child: GestureDetector(
        onTap: () => onChanged(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: value == v ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: value == v ? cardShadow : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: value == v ? AppColors.primary : AppColors.muted),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(fontWeight: FontWeight.w700, color: value == v ? AppColors.text : AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(13)),
      child: Row(
        children: [
          seg('MOBILEMONEY', 'Mobile Money', Icons.phone_iphone_rounded),
          seg('CARD', 'Carte', Icons.credit_card_rounded),
        ],
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.code,
    required this.name,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String code, name, subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? AppColors.primarySoft.withValues(alpha: 0.5) : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ProviderLogo(code, size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? AppColors.primary : Colors.transparent,
                  border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: 2),
                ),
                child: selected ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text, this.danger = false});
  final IconData icon;
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = danger ? AppColors.danger : AppColors.info;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger ? AppColors.dangerSoft : AppColors.infoSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aide affichée quand aucune demande USSD n'apparaît. Cas typique : solde insuffisant,
/// l'opérateur rejette alors la transaction sans rien envoyer au téléphone.
class _NoPromptHelp extends StatelessWidget {
  const _NoPromptHelp({required this.provider, required this.onRetry});
  final String provider;
  final VoidCallback onRetry;

  static const _ussd = {'ORANGE': '*144#', 'MPESA': '*1222#', 'AIRTEL': '*501#'};

  @override
  Widget build(BuildContext context) {
    final code = _ussd[provider];
    Widget line(String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '•  ',
            style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w800),
          ),
          Expanded(
            child: Text(t, style: const TextStyle(color: AppColors.body, fontSize: 13, height: 1.35)),
          ),
        ],
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Aucune demande sur votre téléphone ?',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.warning),
          ),
          line("Solde insuffisant (montant + frais) : l'opérateur n'envoie alors aucune demande."),
          line('Numéro incorrect, téléphone éteint ou sans réseau.'),
          line('Une autre demande USSD est déjà ouverte sur le téléphone.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (code != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: code)),
                  icon: const Icon(Icons.dialpad_rounded, size: 18),
                  label: Text('Voir mon solde ($code)'),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: onRetry,
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('Modifier / réessayer'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
