import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart' hide ShimmerEffect;
import 'package:skeletonizer/skeletonizer.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import 'format.dart';
import 'modals.dart';
import 'theme.dart';

// =====================================================================
// Chargement de données
// =====================================================================

/// Charge des données et se recharge quand `dataVersion` change
/// (écriture locale ou événement temps réel).
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder, this.loading});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Widget? loading;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    dataVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return widget.loading ?? const LoadingView();
    if (_error != null && _data == null) {
      return EmptyState(
        icon: LucideIcons.wifiOff,
        title: 'Impossible de charger',
        message: friendlyError(_error!),
        action: OutlinedButton(
          onPressed: () {
            setState(() => _loading = true);
            _reload();
          },
          child: const Text('Réessayer'),
        ),
      );
    }
    return widget
        .builder(context, _data as T, _reload)
        .animate()
        .fadeIn(duration: 280.ms, curve: Curves.easeOut)
        .moveY(begin: 10, end: 0, duration: 320.ms, curve: Curves.easeOutCubic);
  }
}

/// Chargement « squelette » animé (au lieu d'un simple indicateur circulaire).
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row() => const Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Bone.square(size: 42, borderRadius: BorderRadius.all(Radius.circular(12))),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Bone.text(words: 3), SizedBox(height: 6), Bone.text(words: 2, fontSize: 12)],
            ),
          ),
          Bone.text(words: 1),
        ],
      ),
    );
    return Skeletonizer(
      effect: const ShimmerEffect(baseColor: Color(0xFFE8EEF7), highlightColor: Color(0xFFF6F9FE)),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                const Bone(height: 150, width: double.infinity, borderRadius: BorderRadius.all(Radius.circular(24))),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
                  child: Column(children: [row(), row(), row(), row()]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// Surfaces
// =====================================================================

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        boxShadow: cardShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Contenu centré et limité en largeur.
class Constrained extends StatelessWidget {
  const Constrained({super.key, required this.child, this.maxWidth = 640});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [AppColors.primarySoft, Color(0xFFF2F7FF)]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(icon, color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: 18),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                style: const TextStyle(color: AppColors.muted, height: 1.45),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.top = 28});
  final String title;
  final Widget? trailing;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: AppColors.text),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

// =====================================================================
// Badges, pastilles, statuts
// =====================================================================

/// Pastille de compteur (rouge par défaut).
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, required this.child, this.color = AppColors.danger});
  final int count;
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Badge(isLabelVisible: count > 0, backgroundColor: color, label: Text(count > 99 ? '99+' : '$count'), child: child);
}

/// Compteur en ligne (menus, onglets).
class CountPill extends StatelessWidget {
  const CountPill(this.count, {super.key, this.color = AppColors.danger, this.subtle = false});
  final int count;
  final Color color;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: subtle ? color.withValues(alpha: 0.12) : color, borderRadius: BorderRadius.circular(999)),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: TextStyle(color: subtle ? color : Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, required this.color});
  final String label;
  final Color color;

  factory StatusChip.loan(String status, String label) => StatusChip(label, color: loanColor(status));

  static Color loanColor(String s) => switch (s) {
    'pending' || 'under_review' => AppColors.warning,
    'approved' => AppColors.info,
    'active' => AppColors.primary,
    'completed' => AppColors.success,
    'rejected' || 'defaulted' => AppColors.danger,
    _ => AppColors.muted,
  };

  static Color generic(String s) => switch (s) {
    'success' || 'paid' || 'active' => AppColors.success,
    'failed' || 'overdue' || 'suspended' || 'cancelled' || 'expired' => AppColors.danger,
    'pending' || 'processing' || 'partial' => AppColors.warning,
    _ => AppColors.muted,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.url, this.size = 44});
  final String name;
  final String? url;
  final double size;

  static const _palette = [
    AppColors.primary,
    Color(0xFF0E9F6E),
    Color(0xFFE5484D),
    Color(0xFF0570DE),
    Color(0xFFC4620A),
    Color(0xFF8E4EC6),
  ];

  @override
  Widget build(BuildContext context) {
    final c = _palette[name.hashCode.abs() % _palette.length];
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: c.withValues(alpha: 0.14),
      foregroundImage: url != null && url!.isNotEmpty ? NetworkImage(url!) : null,
      child: Text(
        initials(name),
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: size * 0.36),
      ),
    );
  }
}

/// Icône dans une tuile arrondie colorée.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = AppColors.primary, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(size * 0.3)),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// Logo d'opérateur / de carte (assets/logos).
class ProviderLogo extends StatelessWidget {
  const ProviderLogo(this.code, {super.key, this.size = 44});
  final String code;
  final double size;

  static String? asset(String code) => switch (code.toUpperCase()) {
    'MPESA' => 'assets/logos/mpesa.png',
    'AIRTEL' => 'assets/logos/airtel.png',
    'ORANGE' => 'assets/logos/orange.png',
    'VISA' => 'assets/logos/visa.png',
    'MASTERCARD' => 'assets/logos/mastercard.png',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final a = asset(code);
    return Container(
      width: size * 1.45,
      height: size,
      padding: EdgeInsets.symmetric(horizontal: size * 0.12, vertical: size * 0.1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: AppColors.border),
      ),
      child: a == null ? Icon(LucideIcons.wallet, size: size * 0.5, color: AppColors.muted) : Image.asset(a, fit: BoxFit.contain),
    );
  }
}

// =====================================================================
// Lignes
// =====================================================================

IconData txIcon(String type) => switch (type) {
  'deposit' => LucideIcons.arrowDownLeft,
  'withdrawal' => LucideIcons.arrowUpRight,
  'loan_disbursement' => LucideIcons.landmark,
  'loan_repayment' => LucideIcons.circleCheckBig,
  'fee' => LucideIcons.receipt,
  _ => LucideIcons.arrowLeftRight,
};

Color txColor(String type) => switch (type) {
  'deposit' => AppColors.success,
  'loan_disbursement' => AppColors.primary,
  'loan_repayment' => AppColors.info,
  'withdrawal' => AppColors.warning,
  _ => AppColors.muted,
};

/// Ligne d'opération façon relevé bancaire.
class TxnTile extends StatelessWidget {
  const TxnTile({
    super.key,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.currency,
    required this.credit,
    this.onTap,
    this.provider,
  });
  final String type, title, subtitle, currency;
  final double amount;
  final bool credit;
  final VoidCallback? onTap;
  final String? provider;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (provider != null && ProviderLogo.asset(provider!) != null)
              ProviderLogo(provider!, size: 42)
            else
              IconTile(txIcon(type), color: txColor(type), size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.text, fontSize: 14.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${credit ? '+' : '−'}${money(amount, currency)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: credit ? AppColors.success : AppColors.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.bold = false, this.valueColor});
  final String label, value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: valueColor ?? AppColors.text,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte d'indicateur (KPI) façon tableau de bord Stripe.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.icon,
    this.color = AppColors.primary,
    this.onTap,
  });
  final String label, value;
  final String? sub;
  final IconData? icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[IconTile(icon!, color: color, size: 32), const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: AppColors.body, fontWeight: FontWeight.w600, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
          ),
          const SizedBox(height: 4),
          // Ligne toujours présente : cartes de même hauteur dans une rangée
          Text(
            sub ?? ' ',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Onglets en pilule avec compteurs.
class PillTabs<T> extends StatelessWidget {
  const PillTabs({super.key, required this.items, required this.selected, required this.onChanged});
  final List<(T, String, int)> items;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (v, label, count) in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: v == selected ? AppColors.primary : AppColors.surface,
                shape: StadiumBorder(side: BorderSide(color: v == selected ? AppColors.primary : AppColors.border)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(v),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: v == selected ? Colors.white : AppColors.body,
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(width: 6),
                          CountPill(count, color: v == selected ? Colors.white : AppColors.danger, subtle: v == selected),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================================
// Actions et formulaires
// =====================================================================

void showMessage(BuildContext context, String message, {bool error = false}) =>
    showToast(message, error: error, context: context);

Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (context.mounted && success != null) showMessage(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showMessage(context, friendlyError(e), error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String ok = 'Confirmer', bool danger = false}) async {
  final r = await showAppModal<bool>(
    context,
    title: title,
    subtitle: message,
    icon: danger ? LucideIcons.triangleAlert : LucideIcons.circleHelp,
    iconColor: danger ? AppColors.danger : AppColors.primary,
    builder: (c) => ModalActions(confirmLabel: ok, danger: danger, onConfirm: () => Navigator.pop(c, true)),
  );
  return r ?? false;
}

class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.color,
    this.compact = false,
  });
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;
  final Color? color;
  final bool compact;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _tap() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed == null || _busy ? null : _tap;
    final size = widget.compact ? const Size(0, 42) : const Size(64, 50);
    final child = _busy
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: widget.outlined ? AppColors.primary : Colors.white),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 19), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
            ],
          );
    return widget.outlined
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(minimumSize: size),
            child: child,
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(minimumSize: size, backgroundColor: widget.color),
            child: child,
          );
  }
}

String? requiredField(String? v) => (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

String? amountField(String? v) {
  final n = double.tryParse((v ?? '').replaceAll(' ', '').replaceAll(',', '.'));
  if (n == null || n <= 0) return 'Montant invalide';
  return null;
}

String? optionalAmountField(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  final n = double.tryParse(v.replaceAll(' ', '').replaceAll(',', '.'));
  if (n == null || n < 0) return 'Montant invalide';
  return null;
}

double parseAmount(String v) => double.tryParse(v.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

/// Saisie d'un montant (dépôt, retrait, remboursement…) dans une modale moderne.
Future<({double amount, String? note})?> askAmount(
  BuildContext context, {
  required String title,
  required String currency,
  String? subtitle,
  double? initial,
  double? max,
  bool withNote = false,
  String confirmLabel = 'Valider',
  IconData icon = LucideIcons.banknote,
}) async {
  final amount = TextEditingController(text: initial == null ? '' : initial.toStringAsFixed(currency == 'CDF' ? 0 : 2));
  final note = TextEditingController();
  final form = GlobalKey<FormState>();
  final ok = await showAppModal<bool>(
    context,
    title: title,
    subtitle: subtitle,
    icon: icon,
    builder: (c) => Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18)),
            child: TextFormField(
              controller: amount,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: '0',
                suffixText: currency == 'USD' ? '\$' : 'FC',
                suffixStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.muted),
              ),
              validator: (v) {
                final e = amountField(v);
                if (e != null) return e;
                if (max != null && parseAmount(v!) > max + 0.009) return 'Maximum : ${money(max, currency)}';
                return null;
              },
            ),
          ),
          if (withNote) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: note,
              decoration: const InputDecoration(labelText: 'Libellé (facultatif)', prefixIcon: Icon(LucideIcons.penLine)),
            ),
          ],
          ModalActions(
            confirmLabel: confirmLabel,
            onConfirm: () {
              if (form.currentState!.validate()) Navigator.pop(c, true);
            },
          ),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  return (amount: parseAmount(amount.text), note: note.text.trim().isEmpty ? null : note.text.trim());
}
