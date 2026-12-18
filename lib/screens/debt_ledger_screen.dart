import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../utils/csv_export_service.dart';
import 'package:printing/printing.dart';
import '../services/ledger_pdf.dart';

/// Full account statement (كشف حساب) with one person: every debt record in both directions,
/// open and settled, as dated movements with a running balance, filtered by a date range.
///
/// Balance sign: positive = the person owes me, negative = I owe the person.
class DebtLedgerScreen extends StatefulWidget {
  final String personName;

  const DebtLedgerScreen({super.key, required this.personName});

  static Future<void> open(BuildContext context, String personName) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => DebtLedgerScreen(personName: personName)),
      );

  @override
  State<DebtLedgerScreen> createState() => _DebtLedgerScreenState();
}

enum _Range { all, thisMonth, lastMonth, last3Months, thisYear, custom }

enum _Side { both, receivable, payable }

class _Movement {
  final DateTime? date; // null = settled on an unknown date (old record)
  final DateTime sortDate;
  final double delta; // + raises what he owes me, − lowers it
  final String kind; // 'lent' | 'borrowed' | 'received' | 'paid'
  final Debt debt;
  final String? via;
  final bool partial;
  double balance = 0;

  _Movement({required this.date, required this.sortDate, required this.delta, required this.kind, required this.debt, this.via, this.partial = false});
}

class _DebtLedgerScreenState extends State<DebtLedgerScreen> {
  _Range _range = _Range.all;
  _Side _side = _Side.both;
  DateTime? _customFrom;
  DateTime? _customTo;

  (DateTime?, DateTime?) get _bounds {
    final now = DateTime.now();
    switch (_range) {
      case _Range.all:
        return (null, null);
      case _Range.thisMonth:
        return (DateTime(now.year, now.month, 1), null);
      case _Range.lastMonth:
        return (DateTime(now.year, now.month - 1, 1), DateTime(now.year, now.month, 1));
      case _Range.last3Months:
        return (DateTime(now.year, now.month - 2, 1), null);
      case _Range.thisYear:
        return (DateTime(now.year, 1, 1), null);
      case _Range.custom:
        return (
          _customFrom == null ? null : DateTime(_customFrom!.year, _customFrom!.month, _customFrom!.day),
          _customTo == null ? null : DateTime(_customTo!.year, _customTo!.month, _customTo!.day + 1),
        );
    }
  }

  List<_Movement> _movements(BudgetProvider p) {
    final list = <_Movement>[];
    final debts = p.allDebtsWith(widget.personName);

    // Partial payments shrink the record in place and leave only a log line
    // ("Received 300.00 of 350.00 EGP (partial)", note "<record note> — باقي 50"),
    // so add them back as their own movements and restore the record's original size.
    final partialRe = RegExp(r'^(Paid|Received) ([\d.]+) of ([\d.]+) EGP \(partial\)$');
    final extra = <String, double>{}; // debt id → amount paid in earlier partials
    for (final t in p.transactions) {
      if (t.action != 'Repay Debt' || t.personName != widget.personName) continue;
      final m = partialRe.firstMatch(t.entityName);
      if (m == null) continue;
      final isRec = m[1] == 'Received';
      if (_side == _Side.receivable && !isRec) continue;
      if (_side == _Side.payable && isRec) continue;
      final paid = double.tryParse(m[2]!) ?? t.amount;
      final baseNote = t.note.split(' — ').first.trim();
      Debt? match;
      for (final d in debts) {
        if ((d.type == 'receivable') == isRec && (d.note ?? '').trim() == baseNote && !d.createdAt.isAfter(t.timestamp)) {
          match = d;
          break;
        }
      }
      final ref = match ??
          // The original record was deleted: show the paid part as its own record + payment.
          Debt(id: null, person: widget.personName, amount: paid, dueDate: 'Flexible', type: isRec ? 'receivable' : 'payable',
              note: '$baseNote (السجل الأصلي اتحذف)', isPaid: true, createdAt: t.timestamp.subtract(const Duration(milliseconds: 1)));
      if (match != null && match.id != null) {
        extra[match.id!] = (extra[match.id!] ?? 0) + paid;
      } else {
        list.add(_Movement(date: null, sortDate: ref.createdAt, delta: isRec ? paid : -paid, kind: isRec ? 'lent' : 'borrowed', debt: ref));
      }
      list.add(_Movement(
        date: t.timestamp,
        sortDate: t.timestamp,
        delta: isRec ? -paid : paid,
        kind: isRec ? 'received' : 'paid',
        debt: ref,
        via: t.walletSource,
        partial: true,
      ));
    }

    for (final d in debts) {
      final isRec = d.type == 'receivable';
      if (_side == _Side.receivable && !isRec) continue;
      if (_side == _Side.payable && isRec) continue;
      final original = d.amount + (extra[d.id] ?? 0);
      list.add(_Movement(
        date: d.createdAt,
        sortDate: d.createdAt,
        delta: isRec ? original : -original,
        kind: isRec ? 'lent' : 'borrowed',
        debt: d,
      ));
      if (d.isPaid) {
        final when = p.settledAt(d);
        list.add(_Movement(
          date: when,
          // Unknown settle date: keep it right after the record so the balance still adds up.
          sortDate: when ?? d.createdAt.add(const Duration(milliseconds: 1)),
          delta: isRec ? -d.amount : d.amount,
          kind: isRec ? 'received' : 'paid',
          debt: d,
          via: p.settledVia(d),
        ));
      }
    }
    list.sort((a, b) => a.sortDate.compareTo(b.sortDate));
    double running = 0;
    for (final m in list) {
      running += m.delta;
      m.balance = running;
    }
    return list;
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _money(double v) {
    final s = v.abs().toStringAsFixed(2);
    return s.endsWith('.00') ? s.substring(0, s.length - 3) : s;
  }

  String _balanceText(double b, bool isAr) {
    if (b.abs() < 0.005) return isAr ? 'خالصين' : 'Settled up';
    return b > 0
        ? (isAr ? 'ليك عنده ${_money(b)} ج' : 'Owes you ${_money(b)} EGP')
        : (isAr ? 'عليك له ${_money(b)} ج' : 'You owe ${_money(b)} EGP');
  }

  Color _balanceColor(double b) =>
      b.abs() < 0.005 ? kSubtextColor : (b > 0 ? kPrimaryColor : Colors.orangeAccent);

  String _kindLabel(String kind, bool isAr) => switch (kind) {
        'lent' => isAr ? 'ليا عنده (دين جديد)' : 'He owes me (new)',
        'borrowed' => isAr ? 'عليا له (دين جديد)' : 'I owe him (new)',
        'received' => isAr ? 'استلمت منه (سداد)' : 'Received (settled)',
        _ => isAr ? 'دفعتله (سداد)' : 'Paid him (settled)',
      };

  IconData _kindIcon(String kind) => switch (kind) {
        'lent' => Icons.call_made_rounded,
        'borrowed' => Icons.call_received_rounded,
        'received' => Icons.task_alt_rounded,
        _ => Icons.payments_rounded,
      };

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _customFrom != null && _customTo != null
          ? DateTimeRange(start: _customFrom!, end: _customTo!)
          : DateTimeRange(start: DateTime(now.year, now.month - 1, 1), end: now),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(primary: kPrimaryColor, onPrimary: Colors.black, surface: kSurfaceColor),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _customFrom = picked.start;
        _customTo = picked.end;
        _range = _Range.custom;
      });
    }
  }

  void _export(List<_Movement> rows, double opening, bool isAr) {
    CsvExportService.exportCsv(
      headers: isAr
          ? ['التاريخ', 'الحركة', 'الملاحظة', 'المحفظة', 'ليا (+)', 'عليا / استلمت (−)', 'الرصيد']
          : ['Date', 'Movement', 'Note', 'Wallet', '+', '−', 'Balance'],
      rows: [
        [isAr ? 'رصيد أول المدة' : 'Opening balance', '', '', '', '', '', opening.toStringAsFixed(2)],
        for (final m in rows)
          [
            m.date == null ? (isAr ? 'غير معروف' : 'unknown') : _fmtDate(m.date!),
            _rowLabel(m, isAr),
            m.debt.note ?? '',
            m.via ?? '',
            m.delta > 0 ? m.delta.toStringAsFixed(2) : '',
            m.delta < 0 ? (-m.delta).toStringAsFixed(2) : '',
            m.balance.toStringAsFixed(2),
          ],
      ],
      fileName: 'كشف_حساب_${widget.personName}',
    );
  }

  String _rowLabel(_Movement m, bool isAr) =>
      m.partial ? '${_kindLabel(m.kind, isAr)} ${isAr ? '— جزئي' : '— partial'}' : _kindLabel(m.kind, isAr);

  Future<void> _exportPdf(List<_Movement> rows, double opening, double plus, double minus, double closing, String period, bool isAr) async {
    final font = await PdfGoogleFonts.cairoRegular();
    final bold = await PdfGoogleFonts.cairoBold();
    final bytes = await buildLedgerPdf(
      font: font,
      boldFont: bold,
      personName: widget.personName,
      periodLabel: period,
      opening: opening,
      increases: plus,
      decreases: minus,
      closing: closing,
      isAr: isAr,
      rows: [
        for (final m in rows)
          LedgerPdfRow(
            date: m.date == null ? (isAr ? 'غير معروف' : 'unknown') : _fmtDate(m.date!),
            movement: _rowLabel(m, isAr),
            note: m.debt.note ?? '',
            wallet: m.via ?? '',
            delta: m.delta,
            balance: m.balance,
          ),
      ],
    );
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'كشف_حساب_${widget.personName}.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final isAr = context.locale == 'ar';
    final p = Provider.of<BudgetProvider>(context);
    final all = _movements(p);
    final (from, to) = _bounds;

    bool inRange(_Movement m) {
      final d = m.sortDate;
      if (from != null && d.isBefore(from)) return false;
      if (to != null && !d.isBefore(to)) return false;
      return true;
    }

    final before = from == null ? <_Movement>[] : all.where((m) => m.sortDate.isBefore(from)).toList();
    final opening = before.isEmpty ? 0.0 : before.last.balance;
    final rows = all.where(inRange).toList();
    final closing = rows.isEmpty ? opening : rows.last.balance;
    final plus = rows.where((m) => m.delta > 0).fold(0.0, (s, m) => s + m.delta);
    final minus = rows.where((m) => m.delta < 0).fold(0.0, (s, m) => s - m.delta);
    final isMobile = MediaQuery.of(context).size.width < 800;

    String rangeLabel(_Range r) => switch (r) {
          _Range.all => isAr ? 'من أول تعامل' : 'All time',
          _Range.thisMonth => isAr ? 'الشهر ده' : 'This month',
          _Range.lastMonth => isAr ? 'الشهر اللي فات' : 'Last month',
          _Range.last3Months => isAr ? 'آخر 3 شهور' : 'Last 3 months',
          _Range.thisYear => isAr ? 'السنة دي' : 'This year',
          _Range.custom => _customFrom == null
              ? (isAr ? 'من تاريخ لتاريخ…' : 'Custom range…')
              : '${_fmtDate(_customFrom!)} → ${_fmtDate(_customTo!)}',
        };

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: kBgColor,
        appBar: AppBar(
          backgroundColor: kBgColor,
          title: Text(isAr ? 'كشف حساب: ${widget.personName}' : 'Statement: ${widget.personName}'),
          actions: [
            PopupMenuButton<String>(
              tooltip: isAr ? 'تصدير' : 'Export',
              enabled: rows.isNotEmpty,
              icon: Icon(Icons.download_rounded, color: rows.isEmpty ? kSubtextColor : kPrimaryColor),
              color: kSurfaceColor,
              onSelected: (v) {
                if (v == 'csv') {
                  _export(rows, opening, isAr);
                } else {
                  final today = _fmtDate(DateTime.now());
                  final period = switch (_range) {
                    _Range.all => isAr ? 'الفترة: من أول تعامل حتى $today' : 'Period: all time to $today',
                    _Range.custom => '${isAr ? 'الفترة' : 'Period'}: ${rangeLabel(_range)}',
                    _ => '${isAr ? 'الفترة' : 'Period'}: ${rangeLabel(_range)} (${from == null ? '' : _fmtDate(from)} → ${to == null ? today : _fmtDate(to.subtract(const Duration(days: 1)))})',
                  };
                  UIHelper.runProcessingAction(
                    context,
                    action: () async {
                      await _exportPdf(rows, opening, plus, minus, closing, period, isAr);
                      return null;
                    },
                    successKey: 'Export',
                    showSuccessMessage: false,
                    shouldPopParent: false,
                  );
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Row(children: [
                    const Icon(Icons.picture_as_pdf_rounded, color: Colors.redAccent, size: 20),
                    const SizedBox(width: 10),
                    Text(isAr ? 'PDF (للطباعة / الإرسال)' : 'PDF'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Row(children: [
                    const Icon(Icons.table_chart_rounded, color: Colors.greenAccent, size: 20),
                    const SizedBox(width: 10),
                    Text(isAr ? 'Excel / CSV' : 'Excel / CSV'),
                  ]),
                ),
              ],
            ),
          ],
        ),
        body: ListView(
          padding: EdgeInsets.all(isMobile ? 14 : 28),
          children: [
            // ── Date range ───────────────────────────────────────────────
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _Range.values)
                  ChoiceChip(
                    label: Text(rangeLabel(r)),
                    selected: _range == r,
                    selectedColor: kPrimaryColor.withOpacity(0.25),
                    onSelected: (_) => r == _Range.custom ? _pickCustom() : setState(() => _range = r),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<_Side>(
              segments: [
                ButtonSegment(value: _Side.both, label: Text(isAr ? 'الكل' : 'Both')),
                ButtonSegment(value: _Side.receivable, label: Text(isAr ? 'ليا عنده' : 'Owed to me')),
                ButtonSegment(value: _Side.payable, label: Text(isAr ? 'عليا له' : 'I owe')),
              ],
              selected: {_side},
              onSelectionChanged: (s) => setState(() => _side = s.first),
            ),
            const SizedBox(height: 16),

            // ── Summary ──────────────────────────────────────────────────
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _SummaryTile(label: isAr ? 'رصيد أول المدة' : 'Opening', value: _balanceText(opening, isAr), color: _balanceColor(opening)),
                _SummaryTile(label: isAr ? 'زيادة (ليا / دفعتله)' : 'Increases', value: '+${_money(plus)}', color: kPrimaryColor),
                _SummaryTile(label: isAr ? 'نقص (عليا / استلمت)' : 'Decreases', value: '−${_money(minus)}', color: Colors.orangeAccent),
                _SummaryTile(label: isAr ? 'رصيد آخر المدة' : 'Closing', value: _balanceText(closing, isAr), color: _balanceColor(closing), bold: true),
              ],
            ),
            const SizedBox(height: 18),

            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(isAr ? 'مفيش حركات في الفترة دي' : 'No movements in this period',
                      style: const TextStyle(color: kSubtextColor)),
                ),
              )
            else ...[
              if (from != null)
                _row(
                  context,
                  isAr,
                  dateText: _fmtDate(from),
                  title: isAr ? 'رصيد أول المدة' : 'Opening balance',
                  icon: Icons.flag_outlined,
                  delta: null,
                  balance: opening,
                ),
              for (final m in rows)
                _row(
                  context,
                  isAr,
                  dateText: m.date == null ? (isAr ? 'التاريخ مش متسجل' : 'date unknown') : _fmtDate(m.date!),
                  title: _rowLabel(m, isAr),
                  icon: _kindIcon(m.kind),
                  note: [
                    if ((m.debt.note ?? '').isNotEmpty) m.debt.note!,
                    if (m.via != null) (isAr ? 'عن طريق: ${m.via}' : 'via ${m.via}'),
                  ].join(' · '),
                  delta: m.delta,
                  balance: m.balance,
                  open: !m.debt.isPaid,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    bool isAr, {
    required String dateText,
    required String title,
    required IconData icon,
    String note = '',
    required double? delta,
    required double balance,
    bool open = false,
  }) {
    final dColor = delta == null ? kSubtextColor : (delta > 0 ? kPrimaryColor : Colors.orangeAccent);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Icon(icon, color: dColor, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600))),
                  if (open) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(6)),
                      child: Text(isAr ? 'لسه مفتوح' : 'open', style: const TextStyle(fontSize: 10, color: kSubtextColor)),
                    ),
                  ],
                ]),
                const SizedBox(height: 2),
                Text(dateText, style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                if (note.isNotEmpty)
                  Text(note, style: const TextStyle(color: kSubtextColor, fontSize: 12), maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (delta != null)
                PrivacyValue(
                  id: 'ledger_d_${identityHashCode(title)}_$dateText',
                  value: '${delta > 0 ? '+' : '−'}${_money(delta)}',
                  style: TextStyle(color: dColor, fontWeight: FontWeight.bold, fontSize: 15),
                  alignment: MainAxisAlignment.end,
                ),
              const SizedBox(height: 2),
              Text(_balanceText(balance, isAr), style: TextStyle(color: _balanceColor(balance), fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool bold;

  const _SummaryTile({required this.label, required this.value, required this.color, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 150),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(bold ? 0.6 : 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: kSubtextColor, fontSize: 12)),
          const SizedBox(height: 4),
          PrivacyValue(
            id: 'ledger_sum_$label',
            value: value,
            style: TextStyle(color: color, fontWeight: bold ? FontWeight.bold : FontWeight.w600, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
