import 'package:flutter/widgets.dart';
import '../models/models.dart';
import '../providers/language_provider.dart';

/// Transaction descriptions are stored in English ("Spent 35.00 EGP on Food").
/// This renders the common patterns in Arabic when the app is in Arabic; anything else is shown as stored.
String transactionText(BuildContext context, TransactionLog tx) {
  if (context.locale != 'ar') return tx.entityName;
  String n(String v) {
    final d = double.tryParse(v);
    if (d == null) return v;
    final s = d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);
    return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  }
  String cur(String c) => c == 'EGP' ? 'ج.م' : c;
  final rules = <RegExp, String Function(Match)>{
    RegExp(r'^Spent ([\d.]+) (\w+) on (.+)$'): (m) => '${n(m[1]!)} ${cur(m[2]!)} على ${context.t(m[3]!)}',
    RegExp(r'^(Paid|Received) ([\d.]+) of ([\d.]+) EGP \(partial\)$'): (m) => 'سداد جزئي ${n(m[2]!)} من ${n(m[3]!)} ج.م',
    RegExp(r'^Lent ([\d.]+) EGP$'): (m) => 'سلفة ${n(m[1]!)} ج.م',
    RegExp(r'^Borrowed ([\d.]+) EGP$'): (m) => 'استلاف ${n(m[1]!)} ج.م',
    RegExp(r'^Received ([\d.]+) EGP from (.+)$'): (m) => 'استلام ${n(m[1]!)} ج.م من ${m[2]}',
    RegExp(r'^Received ([\d.]+) EGP$'): (m) => 'استلام ${n(m[1]!)} ج.م',
    RegExp(r'^Paid ([\d.]+) EGP$'): (m) => 'دفع ${n(m[1]!)} ج.م',
    RegExp(r'^Moved ([\d.]+) (\w+) from (.+) to (.+)$'): (m) => '${n(m[1]!)} ${cur(m[2]!)} من ${m[3]} إلى ${m[4]}',
    RegExp(r'^Added ([\d.]+) (\w+) to (.+)$'): (m) => 'إضافة ${n(m[1]!)} ${cur(m[2]!)} إلى ${m[3]}',
    RegExp(r'^Refunded ([\d.]+) (\w+) to (.+)$'): (m) => 'استرداد ${n(m[1]!)} ${cur(m[2]!)} إلى ${m[3]}',
  };
  for (final e in rules.entries) {
    final m = e.key.firstMatch(tx.entityName.trim());
    if (m != null) return e.value(m);
  }
  return tx.entityName;
}
