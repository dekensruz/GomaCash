import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:toastification/toastification.dart';

import 'theme.dart';

/// Présente [content] en feuille du bas (téléphone) ou en fenêtre animée (tablette / ordinateur).
/// [content] reçoit le contexte de la modale : `Navigator.pop(ctx, valeur)` la ferme.
Future<T?> _present<T>(BuildContext context, Widget Function(BuildContext ctx) content) {
  final compact = MediaQuery.sizeOf(context).width < 720;
  if (compact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      barrierColor: const Color(0x8C0B1736),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(child: content(ctx)),
      ),
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fermer',
    barrierColor: const Color(0x8C0B1736),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
          child: Material(
            color: AppColors.surface,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(padding: const EdgeInsets.only(top: 18), child: content(ctx)),
          ),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

/// Modale moderne avec en-tête (icône, titre, sous-titre) et bouton de fermeture.
Future<T?> showAppModal<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData? icon,
  Color iconColor = AppColors.primary,
  required WidgetBuilder builder,
}) {
  return _present<T>(
    context,
    (mctx) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null)
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: iconColor, size: 26),
                )
              else
                const SizedBox.shrink(),
              const Spacer(),
              _CloseButton(onTap: () => Navigator.of(mctx).pop()),
            ],
          ),
          SizedBox(height: icon != null ? 16 : 0),
          Text(
            title,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: AppColors.text),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle, style: const TextStyle(color: AppColors.body, height: 1.45, fontSize: 14.5)),
          ],
          const SizedBox(height: 22),
          Builder(builder: builder),
        ],
      ),
    ),
  );
}

/// Modale « brute » : le contenu gère lui-même sa mise en page (paiement, détails…).
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return _present<T>(
    context,
    (mctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _CloseButton(onTap: () => Navigator.of(mctx).pop(), padding: const EdgeInsets.only(right: 14)),
        ),
        Builder(builder: builder),
      ],
    ),
  );
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap, this.padding = EdgeInsets.zero});
  final VoidCallback onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: IconButton(
      style: IconButton.styleFrom(backgroundColor: AppColors.bg, minimumSize: const Size(38, 38)),
      icon: const Icon(LucideIcons.x, size: 18, color: AppColors.body),
      onPressed: onTap,
    ),
  );
}

/// Boutons Annuler / Valider en bas d'une modale.
class ModalActions extends StatelessWidget {
  const ModalActions({
    super.key,
    required this.confirmLabel,
    required this.onConfirm,
    this.danger = false,
    this.cancelLabel = 'Annuler',
  });
  final String confirmLabel, cancelLabel;
  final VoidCallback? onConfirm;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(cancelLabel)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: danger ? AppColors.danger : AppColors.primary),
              onPressed: onConfirm,
              child: Text(confirmLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// Liste d'options dans une modale (choix du format d'export, d'un compte…).
class ModalOption extends StatelessWidget {
  const ModalOption({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = AppColors.primary,
    required this.onTap,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      if (subtitle != null) Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ],
                  ),
                ),
                trailing ?? const Icon(LucideIcons.chevronRight, color: AppColors.muted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// Toasts
// =====================================================================

void showToast(String title, {String? description, bool error = false, IconData? icon, BuildContext? context}) {
  toastification.show(
    context: context,
    type: error ? ToastificationType.error : ToastificationType.success,
    style: ToastificationStyle.flat,
    alignment: Alignment.topCenter,
    autoCloseDuration: const Duration(seconds: 4),
    title: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.text),
    ),
    description: description == null ? null : Text(description, maxLines: 3, overflow: TextOverflow.ellipsis),
    icon: icon == null ? null : Icon(icon),
    primaryColor: error ? AppColors.danger : (icon != null ? AppColors.primary : AppColors.success),
    backgroundColor: AppColors.surface,
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: AppColors.border),
    boxShadow: cardShadow,
    showProgressBar: false,
    closeOnClick: true,
    dragToClose: true,
  );
}
