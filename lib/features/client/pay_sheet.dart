import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/api.dart';
import '../../models/models.dart';

class _Operator {
  final String code, label;
  final Color color;
  const _Operator(this.code, this.label, this.color);
}

const _mobileOperators = [
  _Operator('MPESA', 'M-Pesa', Color(0xFFE60000)),
  _Operator('AIRTEL', 'Airtel Money', Color(0xFFED1C24)),
  _Operator('ORANGE', 'Orange Money', Color(0xFFFF7900)),
  _Operator('AFRICELL', 'Afrimoney', Color(0xFF6A1B9A)),
];

const _cards = [
  _Operator('VISA', 'Visa', Color(0xFF1A1F71)),
  _Operator('MASTERCARD', 'Mastercard', Color(0xFFEB001B)),
];

/// Ouvre la feuille de paiement MaishaPay.
/// - dépôt : [account] renseigné
/// - remboursement : [loan] renseigné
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
  late final _amount = TextEditingController(text: widget.suggested?.toStringAsFixed(widget.loan?.currency == 'CDF' ? 0 : 2) ?? '');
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
      _startPolling();
    } catch (e) {
      setState(() => _error = friendlyError(e));
    }
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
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
    } catch (_) {/* nouvelle tentative au prochain tick */}
    if (_polls > 60) _timer?.cancel(); // ~5 min
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        child: switch (_step) {
          _Step.form => _buildForm(),
          _Step.waiting => _buildWaiting(),
          _Step.done => _buildDone(),
        },
      ),
    );
  }

  Widget _buildForm() {
    final operators = _channel == 'CARD' ? _cards : _mobileOperators;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isDeposit ? 'Déposer sur mon épargne' : 'Rembourser mon crédit',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              _isDeposit
                  ? 'Compte ${widget.account!.accountNumber}'
                  : 'Crédit ${widget.loan!.loanNumber} · reste ${money(widget.loan!.remaining, _currency)}',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: InputDecoration(labelText: 'Montant', suffixText: _currency == 'USD' ? 'USD' : 'FC'),
              validator: (v) {
                final err = amountField(v);
                if (err != null) return err;
                if (!_isDeposit && parseAmount(v!) > widget.loan!.remaining + 0.009) return 'Supérieur au reste à payer';
                return null;
              },
            ),
            const SizedBox(height: 18),
            if (_currency == 'USD')
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'MOBILEMONEY', label: Text('Mobile Money'), icon: Icon(Icons.phone_android_rounded)),
                  ButtonSegment(value: 'CARD', label: Text('Carte'), icon: Icon(Icons.credit_card_rounded)),
                ],
                selected: {_channel},
                onSelectionChanged: (s) => setState(() {
                  _channel = s.first;
                  _provider = _channel == 'CARD' ? 'VISA' : 'MPESA';
                }),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in operators)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: _provider == o.code,
                    avatar: CircleAvatar(backgroundColor: o.color, radius: 6),
                    onSelected: (_) => setState(() => _provider = o.code),
                  ),
              ],
            ),
            if (_channel == 'MOBILEMONEY') ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Numéro Mobile Money', prefixIcon: Icon(Icons.phone_outlined)),
                validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Numéro invalide' : null,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 20),
            BusyButton(label: 'Payer avec MaishaPay', icon: Icons.lock_rounded, onPressed: _pay),
            const SizedBox(height: 10),
            const Text('Paiement sécurisé par MaishaPay',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildWaiting() {
    final card = _channel == 'CARD';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          const SizedBox(width: 56, height: 56, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 24),
          Text(card ? 'Finalisez le paiement par carte' : 'Confirmez sur votre téléphone',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            card
                ? 'Une page de paiement sécurisée s\'est ouverte. Revenez ici une fois le paiement terminé.'
                : 'Une demande de ${money(_payment!.amount, _currency)} a été envoyée au ${_phone.text}. '
                    'Saisissez votre code PIN pour valider.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Text('Réf. ${_payment!.reference}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 24),
          if (card && _payment!.paymentPage != null)
            OutlinedButton(
              onPressed: () => launchUrl(Uri.parse(_payment!.paymentPage!), mode: LaunchMode.externalApplication),
              child: const Text('Rouvrir la page de paiement'),
            ),
          const SizedBox(height: 8),
          BusyButton(label: "J'ai validé, vérifier", outlined: true, onPressed: _check),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer (le paiement continue)')),
        ],
      ),
    );
  }

  Widget _buildDone() {
    final ok = _payment!.status == 'success';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: (ok ? AppColors.success : AppColors.danger).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(ok ? Icons.check_rounded : Icons.close_rounded,
                color: ok ? AppColors.success : AppColors.danger, size: 40),
          ),
          const SizedBox(height: 20),
          Text(ok ? 'Paiement réussi' : 'Paiement ${paymentStatusLabels[_payment!.status]?.toLowerCase()}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            ok
                ? '${money(_payment!.amount, _currency)} ${_isDeposit ? 'ont été crédités sur votre épargne' : 'ont été imputés sur votre crédit'}.'
                : 'Aucun montant n\'a été prélevé. Vous pouvez réessayer.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Terminé')),
        ],
      ),
    );
  }
}
