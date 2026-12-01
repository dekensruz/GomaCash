import 'dart:math' as math;

import 'package:intl/intl.dart';

final _usd = NumberFormat('#,##0.00', 'fr_FR');
final _cdf = NumberFormat('#,##0', 'fr_FR');

String money(num? amount, String currency) {
  final v = amount ?? 0;
  return currency == 'USD' ? '${_usd.format(v)} \$' : '${_cdf.format(v)} FC';
}

String dateShort(DateTime? d) => d == null ? '—' : DateFormat('d MMM yyyy', 'fr').format(d.toLocal());
String dateTime(DateTime? d) => d == null ? '—' : DateFormat("d MMM yyyy 'à' HH:mm", 'fr').format(d.toLocal());

String relative(DateTime d) {
  final diff = DateTime.now().difference(d.toLocal());
  if (diff.inMinutes < 1) return "à l'instant";
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
  if (diff.inDays < 7) return 'il y a ${diff.inDays} j';
  return dateShort(d);
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((p) => p[0].toUpperCase()).join();
}

/// Mensualité constante (même formule que la fonction SQL loan_installment_amount).
double installmentAmount(double amount, double monthlyRatePercent, int months) {
  if (months <= 0) return 0;
  final r = monthlyRatePercent / 100;
  if (r == 0) return _round2(amount / months);
  return _round2(amount * r / (1 - math.pow(1 + r, -months)));
}

double _round2(double v) => (v * 100).roundToDouble() / 100;

class ScheduleLine {
  final int number;
  final double principal, interest, total, balance;
  ScheduleLine(this.number, this.principal, this.interest, this.total, this.balance);
}

List<ScheduleLine> simulateSchedule(double amount, double rate, int months) {
  final inst = installmentAmount(amount, rate, months);
  var balance = amount;
  final lines = <ScheduleLine>[];
  for (var i = 1; i <= months; i++) {
    final interest = _round2(balance * rate / 100);
    final principal = i == months ? balance : _round2(inst - interest);
    balance = _round2(balance - principal);
    lines.add(ScheduleLine(i, principal, interest, _round2(principal + interest), balance));
  }
  return lines;
}
