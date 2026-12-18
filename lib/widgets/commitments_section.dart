import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/logo_helper.dart';
import '../utils/ui_helper.dart';

/// Quick-add presets for the usual Egyptian monthly commitments.
class _Preset {
  final String key; // translation key, also the default title
  final String kind;
  final String frequency;
  final String category;
  const _Preset(this.key, this.kind, this.frequency, this.category);
}

const _presets = [
  _Preset('cm_internet', 'bill', 'monthly', 'Utilities'),
  _Preset('cm_electricity', 'bill', 'monthly', 'Utilities'),
  _Preset('cm_water', 'bill', 'monthly', 'Utilities'),
  _Preset('cm_gas', 'bill', 'monthly', 'Utilities'),
  _Preset('cm_mobile', 'bill', 'monthly', 'Utilities'),
  _Preset('cm_rent', 'bill', 'monthly', 'Rent'),
  _Preset('cm_fuel', 'budget', 'monthly', 'Transport'),
  _Preset('cm_oil', 'bill', 'monthly', 'Transport'),
  _Preset('cm_allowance', 'budget', 'daily', 'Family'),
  _Preset('cm_groceries', 'budget', 'monthly', 'Family'),
  _Preset('cm_gym', 'bill', 'monthly', 'Subscription'),
];

const _categories = ['Utilities', 'Rent', 'Transport', 'Family', 'Subscription', 'Other'];

String _money(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}$b';
}

/// Amount in a commitment's own currency: whole pounds for EGP, cents kept for dollars.
String _moneyIn(num v, String currency) {
  if (currency == 'EGP') return _money(v);
  final s = v == v.roundToDouble() ? _money(v) : v.toStringAsFixed(2);
  return currency == 'USD' ? '\$$s' : '$s $currency';
}

const _currencies = ['EGP', 'USD'];
const _dollarLike = {'USD', 'USDT'};

const _monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _dayMonth(BuildContext context, DateTime d) =>
    context.locale == 'ar' ? '${d.day} ${_monthsAr[d.month - 1]}' : '${_monthsEn[d.month - 1]} ${d.day}';

/// Everything the section shows for one commitment this month. Amounts are in the commitment's currency;
/// [rate] turns them into EGP for the month's total.
class _Item {
  final Obligation o;
  final double monthly;
  final double paid;
  final int? dueDay; // bills only
  final double rate;
  final bool skipped;
  _Item(this.o, this.monthly, this.paid, this.dueDay, {this.rate = 1, this.skipped = false});

  double get left => math.max(0, monthly - paid);
  double get progress => monthly <= 0 ? 1 : (paid / monthly).clamp(0, 1).toDouble();
  bool get done => skipped || paid >= monthly * 0.995;
  bool get over => !skipped && paid > monthly * 1.005;
  // What counts toward this month's total, in EGP.
  double get monthlyEgp => skipped ? 0 : monthly * rate;
  double get paidEgp => skipped ? 0 : math.min(paid, monthly) * rate;
}

class CommitmentsSection extends StatelessWidget {
  const CommitmentsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final now = DateTime.now();
    final paidMap = provider.obligationPaidIn(now);
    final items = provider.obligations
        .map((o) => _Item(o, o.monthlyAmount(now), paidMap[o.id] ?? 0, o.isBudget ? null : o.dueDayIn(now),
            rate: provider.egpRate(o.currency), skipped: o.isSkippedIn(now)))
        .toList()
      ..sort((a, b) {
        if (a.skipped != b.skipped) return a.skipped ? 1 : -1;
        if (a.done != b.done) return a.done ? 1 : -1;
        return (a.dueDay ?? 99).compareTo(b.dueDay ?? 99);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          const Icon(Icons.calendar_month_rounded, color: kPrimaryColor, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('Monthly Obligations'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          if (items.isNotEmpty)
            TextButton.icon(
              onPressed: () => showCommitmentEditor(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.t('cm_add')),
              style: TextButton.styleFrom(foregroundColor: kPrimaryColor),
            ),
        ]),
        const SizedBox(height: 16),
        if (items.isEmpty) _Onboarding() else ...[
          _Summary(items: items, now: now),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth < 620 ? 1 : c.maxWidth < 1000 ? 2 : 3;
            const gap = 12.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final it in items) SizedBox(width: w, child: _CommitmentTile(item: it, now: now))],
            );
          }),
          const SizedBox(height: 14),
          _PresetChips(existing: items.map((i) => i.o.title).toSet()),
        ],
      ],
    );
  }
}

// ── Summary: animated ring + the month's numbers ──────────────────────────────
class _Summary extends StatelessWidget {
  final List<_Item> items;
  final DateTime now;
  const _Summary({required this.items, required this.now});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final hide = provider.shouldHide('cm_summary');
    final total = items.fold(0.0, (s, i) => s + i.monthlyEgp);
    final paid = items.fold(0.0, (s, i) => s + i.paidEgp);
    final left = math.max(0.0, total - paid);
    final fraction = total <= 0 ? 0.0 : paid / total;
    final allDone = left < 1;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysLeft = daysInMonth - now.day;
    final skipped = items.where((i) => i.skipped).length;
    final bills = items.where((i) => !i.o.isBudget && !i.skipped).toList();
    final billsDone = bills.where((i) => i.done).length;
    final next = bills.where((i) => !i.done).toList()..sort((a, b) => a.dueDay!.compareTo(b.dueDay!));
    final overdue = next.where((i) => i.dueDay! < now.day).length;

    final ring = SizedBox(
      width: 190,
      height: 190,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => CustomPaint(
          painter: _RingPainter(v, done: allDone),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(context.t(allDone ? 'cm_all_clear' : 'cm_left'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(
                  hide ? '****' : _money(allDone ? total : total * (1 - v)), // counts down to what's left as the ring fills
                  style: GoogleFonts.manrope(fontSize: 30, fontWeight: FontWeight.w900, color: allDone ? kPrimaryColor : kTextColor),
                ),
              ),
              Text(allDone ? context.t('cm_paid_in_full') : 'EGP', style: const TextStyle(color: kSubtextColor, fontSize: 11)),
              const SizedBox(height: 4),
              Text('${(v * 100).round()}%', style: TextStyle(color: kPrimaryColor.withOpacity(0.9), fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
    );

    final stats = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          allDone ? context.t('cm_done_title') : context.t('cm_progress_title'),
          style: GoogleFonts.readexPro(fontSize: 20, fontWeight: FontWeight.w800, color: allDone ? kPrimaryColor : kTextColor),
        ),
        const SizedBox(height: 6),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(context.t('cm_paid_of'), style: const TextStyle(color: kSubtextColor, fontSize: 13)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(hide ? '****' : '${_money(paid)} / ${_money(total)} EGP',
                style: GoogleFonts.manrope(color: kTextColor, fontSize: 14, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            onPressed: () => provider.toggleIndividualPrivacy('cm_summary'),
            icon: Icon(hide ? Icons.visibility_off : Icons.visibility, color: Colors.white30),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (bills.isNotEmpty)
            _StatChip(icon: Icons.receipt_long_rounded, text: context.t('cm_bills_paid').replaceAll('{0}', '$billsDone').replaceAll('{1}', '${bills.length}')),
          _StatChip(icon: Icons.hourglass_bottom_rounded, text: context.t('cm_days_left').replaceAll('{0}', '$daysLeft')),
          if (overdue > 0)
            _StatChip(icon: Icons.warning_amber_rounded, color: Colors.redAccent, text: context.t('cm_overdue_count').replaceAll('{0}', '$overdue'))
          else if (next.isNotEmpty)
            _StatChip(
              icon: Icons.event_rounded,
              color: Colors.amber,
              text: context.t('cm_next_bill').replaceAll('{0}', next.first.o.title).replaceAll('{1}', '${next.first.dueDay}'),
            ),
          if (skipped > 0) _StatChip(icon: Icons.skip_next_rounded, text: context.t('cm_skipped_count').replaceAll('{0}', '$skipped')),
        ]),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [kPrimaryColor.withOpacity(allDone ? 0.16 : 0.08), kSurfaceColor],
        ),
        border: Border.all(color: kPrimaryColor.withOpacity(allDone ? 0.45 : 0.15)),
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 520) {
          return Column(children: [ring, const SizedBox(height: 16), stats]);
        }
        return Row(children: [ring, const SizedBox(width: 28), Expanded(child: stats)]);
      }),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final bool done;
  _RingPainter(this.value, {required this.done});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..color = Colors.white.withOpacity(0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke);
    if (value <= 0) return;
    final sweep = math.pi * 2 * value;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: done ? const [kPrimaryColor, Color(0xFFB8FF8A), kPrimaryColor] : const [Color(0xFF1FA34A), kPrimaryColor, Color(0xFFB8FF8A)],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(r, -math.pi / 2, sweep, false, Paint()
      ..color = kPrimaryColor.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke + 8
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawArc(r, -math.pi / 2, sweep, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.done != done;
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _StatChip({required this.icon, required this.text, this.color = kSubtextColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: TextStyle(color: color == kSubtextColor ? kTextColor : color, fontSize: 12, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}

// ── One commitment ──────────────────────────────────────────────────────────
class _CommitmentTile extends StatelessWidget {
  final _Item item;
  final DateTime now;
  const _CommitmentTile({required this.item, required this.now});

  @override
  Widget build(BuildContext context) {
    final o = item.o;
    final cur = o.currency;
    final overdue = !o.isBudget && !item.done && item.dueDay! < now.day;
    final color = item.skipped
        ? kSubtextColor
        : item.over
            ? Colors.redAccent
            : item.done
                ? kPrimaryColor
                : overdue
                    ? Colors.redAccent
                    : o.isBudget
                        ? const Color(0xFF4DD0E1)
                        : Colors.amber;

    String status;
    if (item.skipped) {
      status = context.t('cm_skipped');
    } else if (o.isBudget) {
      status = item.over
          ? context.t('cm_over_by').replaceAll('{0}', _moneyIn(item.paid - item.monthly, cur))
          : context.t('cm_available').replaceAll('{0}', _moneyIn(item.left, cur));
    } else if (item.done) {
      status = context.t('cm_paid_month');
    } else if (overdue) {
      status = context.t('cm_late_days').replaceAll('{0}', '${now.day - item.dueDay!}');
    } else {
      final d = item.dueDay! - now.day;
      status = d == 0 ? context.t('cm_due_today') : context.t('cm_due_in').replaceAll('{0}', '$d');
    }

    final freq = context.t('cm_freq_${o.frequency}');
    final sub = o.isBudget
        ? (o.frequency == 'monthly' ? context.t('cm_kind_budget') : '${_moneyIn(o.amount, cur)} $freq')
        : context.t('cm_due_day').replaceAll('{0}', '${item.dueDay}');
    final provider = Provider.of<BudgetProvider>(context, listen: false);

    Widget actions;
    if (item.skipped) {
      actions = _SmallButton(
        icon: Icons.undo_rounded,
        label: context.t('cm_unskip'),
        onTap: () => provider.setObligationMark(o, now, null),
      );
    } else if (item.done && !item.over) {
      actions = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 500),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(color: kPrimaryColor, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 16, color: Colors.black),
        ),
      );
    } else {
      actions = Row(mainAxisSize: MainAxisSize.min, children: [
        // Only offered before anything was paid toward it this month.
        if (item.paid <= 0)
          Tooltip(
            message: context.t('cm_skip_tip'),
            child: _SmallButton(icon: Icons.skip_next_rounded, label: context.t('cm_skip'), onTap: () => _skip(context, provider)),
          ),
        if (item.paid <= 0) const SizedBox(width: 6),
        _PayButton(onTap: () => showCommitmentPay(context, o, suggested: item.left)),
      ]);
    }

    return Opacity(
      opacity: item.skipped ? 0.6 : 1,
      child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showCommitmentEditor(context, existing: o),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kSurfaceColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: item.done ? kPrimaryColor.withOpacity(0.35) : Colors.white.withOpacity(0.05)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                LogoHelper.brandLogo(name: o.title, fallbackIcon: Icons.receipt_long_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(o.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(sub, style: const TextStyle(color: kSubtextColor, fontSize: 11)),
                  ]),
                ),
                actions,
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: item.progress),
                  duration: const Duration(milliseconds: 1100),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    backgroundColor: Colors.white.withOpacity(0.06),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                PrivacyValue(
                  id: 'cm_${o.id}',
                  value: '${_moneyIn(item.paid, cur)} / ${_moneyIn(item.monthly, cur)}',
                  style: GoogleFonts.manrope(fontSize: 12, fontWeight: FontWeight.w800, color: kTextColor),
                ),
                const Spacer(),
                Flexible(
                  child: Text(status,
                      overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ]),
            ],
          ),
        ),
      ),
      ),
    );
  }

  void _skip(BuildContext context, BudgetProvider provider) {
    final o = item.o;
    provider.setObligationMark(o, now, 'skip');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(context.t('cm_skipped_snack').replaceAll('{0}', o.title)),
        action: SnackBarAction(
          label: context.t('cm_undo'),
          textColor: kPrimaryColor,
          onPressed: () => provider.setObligationMark(o, now, o.markIn(now)),
        ),
      ));
  }
}

class _SmallButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SmallButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
      style: OutlinedButton.styleFrom(
        foregroundColor: kTextColor,
        side: const BorderSide(color: Colors.white24),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

class _PayButton extends StatelessWidget {
  final VoidCallback onTap;
  const _PayButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.payments_outlined, size: 15),
      label: Text(context.t('cm_pay'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
      style: ElevatedButton.styleFrom(
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.black,
        elevation: 0,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

// ── Empty state / presets ───────────────────────────────────────────────────
class _Onboarding extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kPrimaryColor.withOpacity(0.15)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.donut_large_rounded, color: kPrimaryColor),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(context.t('cm_onboard_title'), style: GoogleFonts.readexPro(fontSize: 18, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 10),
        Text(context.t('cm_onboard_body'), style: const TextStyle(color: kSubtextColor, height: 1.6, fontSize: 13)),
        const SizedBox(height: 18),
        const _PresetChips(existing: {}),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => showCommitmentEditor(context),
          icon: const Icon(Icons.add_rounded),
          label: Text(context.t('cm_add_custom')),
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimaryColor,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ]),
    );
  }
}

class _PresetChips extends StatelessWidget {
  final Set<String> existing;
  const _PresetChips({required this.existing});

  @override
  Widget build(BuildContext context) {
    final left = _presets.where((p) => !existing.contains(context.t(p.key))).toList();
    if (left.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final p in left)
        ActionChip(
          avatar: LogoHelper.brandLogo(name: context.t(p.key), size: 20),
          label: Text(context.t(p.key)),
          onPressed: () => showCommitmentEditor(context, preset: p),
          backgroundColor: Colors.white.withOpacity(0.03),
          side: const BorderSide(color: Colors.white12),
          labelStyle: const TextStyle(color: kTextColor, fontSize: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
    ]);
  }
}

// ── Add / edit ──────────────────────────────────────────────────────────────
Future<void> showCommitmentEditor(BuildContext context, {Obligation? existing, _Preset? preset}) {
  return showDialog(context: context, builder: (_) => _CommitmentEditor(existing: existing, preset: preset));
}

class _CommitmentEditor extends StatefulWidget {
  final Obligation? existing;
  final _Preset? preset;
  const _CommitmentEditor({this.existing, this.preset});

  @override
  State<_CommitmentEditor> createState() => _CommitmentEditorState();
}

class _CommitmentEditorState extends State<_CommitmentEditor> {
  late final _title = TextEditingController();
  late final _amount = TextEditingController();
  late final _dueCtl = TextEditingController();
  final _now = DateTime.now();
  String _kind = 'bill';
  String _frequency = 'monthly';
  String _category = 'Utilities';
  String _currency = 'EGP';
  int _dueDay = 1;
  // This month: 'due' (still to pay), 'paid' (already paid before adding it), 'skip' (starts next month).
  String _thisMonth = 'due';
  bool _thisMonthTouched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title.text = e.title;
      _amount.text = e.amount == e.amount.roundToDouble() ? e.amount.toStringAsFixed(0) : '${e.amount}';
      _kind = e.kind;
      _frequency = e.frequency;
      _category = _categories.contains(e.category) ? e.category : 'Other';
      _currency = _currencies.contains(e.currency) ? e.currency : 'EGP';
      _dueDay = e.dueDate.day;
      _thisMonth = e.markIn(_now) ?? 'due';
      _thisMonthTouched = true;
    } else {
      if (widget.preset != null) {
        _kind = widget.preset!.kind;
        _frequency = widget.preset!.frequency;
        _category = widget.preset!.category;
      }
      _dueDay = _now.day;
    }
    _dueCtl.text = '$_dueDay';
  }

  bool get _duePassed => _dueDay < _now.day;

  void _setDueDay(int d, {bool fromField = false}) {
    setState(() {
      _dueDay = ((d - 1) % 31 + 31) % 31 + 1; // the stepper wraps 31 → 1 and 1 → 31
      if (!fromField) _dueCtl.text = '$_dueDay';
      // A new bill whose day already passed this month was most likely paid already — ask with that as the default.
      if (!_thisMonthTouched) _thisMonth = _duePassed ? 'paid' : 'due';
    });
  }

  /// The next date this bill is due, counting this month's status.
  DateTime _nextDue() {
    DateTime inMonth(int y, int m) => DateTime(y, m, math.min(_dueDay, DateTime(y, m + 1, 0).day));
    final thisOne = inMonth(_now.year, _now.month);
    final open = _thisMonth == 'due';
    return open ? thisOne : inMonth(_now.year, _now.month + 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.preset != null && _title.text.isEmpty) _title.text = context.t(widget.preset!.key);
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _dueCtl.dispose();
    super.dispose();
  }

  void _save() {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', '')) ?? 0;
    if (_title.text.trim().isEmpty) return setState(() => _error = context.t('Enter the obligation title'));
    if (amount <= 0) return setState(() => _error = context.t('Enter the amount'));
    // Only the day matters; January has 31 days, so any due day fits without rolling into the next month.
    final due = DateTime(DateTime.now().year, 1, _dueDay);
    final base = widget.existing ?? Obligation(title: '', amount: 0, category: _category, dueDate: due);
    final o = base.copyWith(
      title: _title.text.trim(),
      amount: amount,
      category: _category,
      kind: _kind,
      frequency: _kind == 'bill' ? 'monthly' : _frequency,
      currency: _currency,
      dueDate: due,
      note: _category == 'Other' ? _title.text.trim() : null,
    ).withMark(_now, _thisMonth == 'due' || (_kind == 'budget' && _thisMonth == 'paid') ? null : _thisMonth);
    Navigator.of(context).pop();
    if (widget.existing != null) {
      provider.updateObligation(o);
    } else {
      provider.addObligation(o);
    }
  }

  Future<void> _delete() async {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Text(context.t('Confirm Delete')),
        content: Text('${context.t('Are you sure you want to delete')} "${widget.existing!.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.t('Cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: Text(context.t('Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).pop();
    provider.deleteObligation(widget.existing!.id!);
  }

  Widget _segment(List<(String, String, IconData)> options, String value, ValueChanged<String> onChanged) {
    return Row(children: [
      for (final (v, label, icon) in options)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => onChanged(v)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                decoration: BoxDecoration(
                  color: value == v ? kPrimaryColor.withOpacity(0.14) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: value == v ? kPrimaryColor.withOpacity(0.6) : Colors.white12),
                ),
                child: Column(children: [
                  Icon(icon, size: 18, color: value == v ? kPrimaryColor : kSubtextColor),
                  const SizedBox(height: 4),
                  Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: value == v ? kPrimaryColor : kSubtextColor, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', '')) ?? 0;
    final preview = Obligation(title: '', amount: amount, category: _category, dueDate: DateTime.now(), kind: _kind, frequency: _kind == 'bill' ? 'monthly' : _frequency)
        .monthlyAmount(DateTime.now());
    final label = TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w700);
    InputDecoration deco(String hint, {String? suffix}) => InputDecoration(
          hintText: hint,
          suffixText: suffix,
          filled: true,
          fillColor: Colors.black.withOpacity(0.15),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: kPrimaryColor.withOpacity(0.5))),
        );

    return Dialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: kPrimaryColor.withOpacity(0.2))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              LogoHelper.brandLogo(name: _title.text.isEmpty ? '?' : _title.text, fallbackIcon: Icons.receipt_long_rounded, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text(context.t(widget.existing == null ? 'cm_new' : 'cm_edit'),
                    style: GoogleFonts.readexPro(fontSize: 19, fontWeight: FontWeight.w800, color: kPrimaryColor)),
              ),
              if (widget.existing != null)
                IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent), tooltip: context.t('Delete')),
            ]),
            const SizedBox(height: 18),
            Text(context.t('cm_name'), style: label),
            const SizedBox(height: 6),
            TextField(controller: _title, onChanged: (_) => setState(() {}), decoration: deco(context.t('cm_name_hint'))),
            const SizedBox(height: 16),
            Text(context.t('cm_type'), style: label),
            const SizedBox(height: 6),
            _segment([
              ('bill', context.t('cm_kind_bill_long'), Icons.receipt_long_rounded),
              ('budget', context.t('cm_kind_budget_long'), Icons.account_balance_wallet_rounded),
            ], _kind, (v) => _kind = v),
            const SizedBox(height: 16),
            if (_kind == 'budget') ...[
              Text(context.t('cm_how_often'), style: label),
              const SizedBox(height: 6),
              _segment([
                ('daily', context.t('cm_freq_daily_long'), Icons.today_rounded),
                ('weekly', context.t('cm_freq_weekly_long'), Icons.view_week_rounded),
                ('monthly', context.t('cm_freq_monthly_long'), Icons.calendar_month_rounded),
              ], _frequency, (v) => _frequency = v),
              const SizedBox(height: 16),
            ],
            Text(context.t(_kind == 'budget' && _frequency != 'monthly' ? 'cm_amount_each' : 'cm_amount_month'), style: label),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: deco('0', suffix: _currency),
                ),
              ),
              const SizedBox(width: 8),
              _CurrencyToggle(value: _currency, onChanged: (c) => setState(() => _currency = c)),
            ]),
            if (_kind == 'budget' && _frequency != 'monthly' && amount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  context.t('cm_month_total').replaceAll('{0}', _currency == 'EGP' ? '${_money(preview)} ${context.t('cm_egp')}' : _moneyIn(preview, _currency)),
                  style: const TextStyle(color: kPrimaryColor, fontSize: 12),
                ),
              ),
            if (_currency != 'EGP' && amount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  context.t('cm_approx_egp').replaceAll('{0}', _money(preview * Provider.of<BudgetProvider>(context, listen: false).egpRate(_currency))),
                  style: const TextStyle(color: kSubtextColor, fontSize: 12),
                ),
              ),
            if (_kind == 'bill') ...[
              const SizedBox(height: 16),
              Text(context.t('cm_due_day_label'), style: label),
              const SizedBox(height: 6),
              _DueDayField(
                controller: _dueCtl,
                day: _dueDay,
                onChanged: _setDueDay,
                hint: context.t('cm_next_payment').replaceAll('{0}', _dayMonth(context, _nextDue())),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              _kind == 'bill'
                  ? context.t(_duePassed ? 'cm_q_passed' : 'cm_q_coming').replaceAll('{0}', '$_dueDay')
                  : context.t('cm_this_month'),
              style: label,
            ),
            const SizedBox(height: 6),
            _segment([
              if (_kind == 'bill') ...[
                ('paid', context.t('cm_m_paid'), Icons.task_alt_rounded),
                ('due', context.t(_duePassed ? 'cm_m_owe' : 'cm_m_will_pay'), Icons.schedule_rounded),
              ] else
                ('due', context.t('cm_m_budget_now'), Icons.play_circle_outline_rounded),
              ('skip', context.t('cm_m_next_month'), Icons.skip_next_rounded),
            ], _kind == 'budget' && _thisMonth == 'paid' ? 'due' : _thisMonth, (v) {
              _thisMonth = v;
              _thisMonthTouched = true;
            }),
            const SizedBox(height: 16),
            Text(context.t('Select Category'), style: label),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in _categories)
                ChoiceChip(
                  label: Text(context.t(c)),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                  selectedColor: kPrimaryColor.withOpacity(0.18),
                  backgroundColor: Colors.transparent,
                  side: BorderSide(color: _category == c ? kPrimaryColor.withOpacity(0.6) : Colors.white12),
                  labelStyle: TextStyle(color: _category == c ? kPrimaryColor : kSubtextColor, fontSize: 12),
                  showCheckmark: false,
                ),
            ]),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 20),
            Row(children: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
              const Spacer(),
              ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(context.t('Save'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _CurrencyToggle extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _CurrencyToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.black.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in _currencies)
          GestureDetector(
            onTap: () => onChanged(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(color: value == c ? kPrimaryColor : Colors.transparent, borderRadius: BorderRadius.circular(9)),
              child: Text(c == 'USD' ? '\$ USD' : context.t('cm_egp'),
                  style: TextStyle(color: value == c ? Colors.black : kSubtextColor, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ),
      ]),
    );
  }
}

/// Due day: type it, nudge it with the arrows, or pick it from the list that drops down.
class _DueDayField extends StatelessWidget {
  final TextEditingController controller;
  final int day;
  final void Function(int day, {bool fromField}) onChanged;
  final String hint;
  const _DueDayField({required this.controller, required this.day, required this.onChanged, required this.hint});

  @override
  Widget build(BuildContext context) {
    Widget arrow(IconData icon, int delta) => InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => onChanged(day + delta),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Icon(icon, size: 20, color: kPrimaryColor)),
        );

    return Container(
      padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
      decoration: BoxDecoration(color: Colors.black.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.event_rounded, size: 18, color: kSubtextColor),
        const SizedBox(width: 8),
        Text(context.t('cm_day'), style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w600)),
        const SizedBox(width: 6),
        SizedBox(
          width: 44,
          child: TextField(
            controller: controller,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: 2,
            style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w900, color: kTextColor),
            decoration: const InputDecoration(counterText: '', border: InputBorder.none, isDense: true),
            onChanged: (v) {
              final d = int.tryParse(v.trim());
              if (d != null && d >= 1 && d <= 31) onChanged(d, fromField: true);
            },
            onSubmitted: (_) => controller.text = '$day',
            onTapOutside: (_) => controller.text = '$day',
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          arrow(Icons.keyboard_arrow_up_rounded, 1),
          arrow(Icons.keyboard_arrow_down_rounded, -1),
        ]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        PopupMenuButton<int>(
          tooltip: context.t('cm_pick_day'),
          initialValue: day,
          color: kSurfaceColor,
          constraints: const BoxConstraints(maxHeight: 300, minWidth: 120),
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.white12)),
          onSelected: (d) => onChanged(d),
          icon: const Icon(Icons.arrow_drop_down_circle_outlined, color: kSubtextColor),
          itemBuilder: (_) => [
            for (var d = 1; d <= 31; d++)
              PopupMenuItem<int>(
                value: d,
                height: 38,
                child: Text('${context.t('cm_day')} $d',
                    style: TextStyle(color: d == day ? kPrimaryColor : kTextColor, fontWeight: d == day ? FontWeight.w800 : FontWeight.w500)),
              ),
          ],
        ),
      ]),
    );
  }
}

// ── Pay ─────────────────────────────────────────────────────────────────────
Future<void> showCommitmentPay(BuildContext context, Obligation o, {required double suggested}) {
  return showDialog(context: context, builder: (_) => _PayDialog(o: o, suggested: suggested));
}

class _PayDialog extends StatefulWidget {
  final Obligation o;
  final double suggested;
  const _PayDialog({required this.o, required this.suggested});

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _amount = TextEditingController(text: _initial());
  String? _walletId;

  String _initial() {
    final o = widget.o;
    // A daily/weekly budget is usually paid one portion at a time; a bill is paid in full.
    final v = o.isBudget && o.frequency != 'monthly' ? o.amount : (widget.suggested > 0 ? widget.suggested : o.amount);
    return o.currency == 'EGP' || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);
  }

  /// How many dollars a wallet holds (its USD balance, or USD/USDT on a platform); null when it holds none.
  static double? _dollars(Wallet w) {
    final multi = w.multiAssets ?? {};
    final inMulti = multi.entries.where((e) => _dollarLike.contains(e.key.toUpperCase())).fold(0.0, (s, e) => s + e.value);
    if (inMulti > 0) return inMulti;
    if (w.assetType != 'Crypto Platform' && _dollarLike.contains(w.currency.toUpperCase())) return w.balance;
    return null;
  }

  Widget _groupLabel(String text, IconData icon) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Icon(icon, size: 14, color: kPrimaryColor),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _walletTile(Wallet w, {String? value}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _walletId = w.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _walletId == w.id ? kPrimaryColor.withOpacity(0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _walletId == w.id ? kPrimaryColor.withOpacity(0.6) : Colors.white10),
          ),
          child: Row(children: [
            LogoHelper.brandLogo(name: w.name, assetType: w.assetType, customUrl: w.logoUrl, size: 32),
            const SizedBox(width: 10),
            Expanded(child: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w700))),
            PrivacyValue(
              id: 'cm_pay_${w.id}',
              value: value ?? (w.assetType == 'Crypto Platform' ? w.currency : '${_money(w.balance)} ${w.currency}'),
              style: const TextStyle(color: kSubtextColor, fontSize: 12),
              isSensitive: value != null || w.assetType != 'Crypto Platform',
            ),
            if (_walletId == w.id) const Padding(padding: EdgeInsetsDirectional.only(start: 6), child: Icon(Icons.check_circle_rounded, color: kPrimaryColor, size: 18)),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final o = widget.o;
    final wallets = provider.wallets.where((w) => w.id != null).toList()
      ..sort((a, b) => (a.assetType == 'Crypto Platform' ? 1 : 0).compareTo(b.assetType == 'Crypto Platform' ? 1 : 0));
    final cur = o.currency;
    final dollarBill = cur != 'EGP';
    final dollarWallets = dollarBill ? wallets.where((w) => _dollars(w) != null).toList() : <Wallet>[];
    final otherWallets = wallets.where((w) => !dollarWallets.contains(w)).toList();
    final quick = <double>{
      if (widget.suggested > 0) dollarBill ? widget.suggested : widget.suggested.roundToDouble(),
      if (o.isBudget && o.frequency != 'monthly') o.amount,
      if (o.isBudget && widget.suggested > 100) (widget.suggested / 2).roundToDouble(),
    }.toList();
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', '')) ?? 0;

    return Dialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: kPrimaryColor.withOpacity(0.2))),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              LogoHelper.brandLogo(name: o.title, fallbackIcon: Icons.receipt_long_rounded, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t('cm_pay_title'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                  Text(o.title, style: GoogleFonts.readexPro(fontSize: 19, fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.manrope(fontSize: 26, fontWeight: FontWeight.w900),
              decoration: InputDecoration(
                suffixText: cur,
                helperText: dollarBill && amount > 0
                    ? context.t('cm_approx_egp').replaceAll('{0}', _money(amount * provider.egpRate(cur)))
                    : null,
                filled: true,
                fillColor: Colors.black.withOpacity(0.15),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            if (quick.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 6, children: [
                for (final q in quick)
                  ActionChip(
                    label: Text(_moneyIn(q, cur)),
                    onPressed: () => setState(() => _amount.text = dollarBill && q != q.roundToDouble() ? q.toStringAsFixed(2) : q.round().toString()),
                    backgroundColor: Colors.transparent,
                    side: const BorderSide(color: Colors.white12),
                    labelStyle: const TextStyle(color: kTextColor, fontSize: 12),
                  ),
              ]),
            ],
            const SizedBox(height: 18),
            Text(context.t('Which account did you pay from?'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (dollarBill) ...[
              if (dollarWallets.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(context.t('cm_no_dollar_wallets'), style: const TextStyle(color: Colors.amber, fontSize: 12)),
                )
              else ...[
                _groupLabel(context.t('cm_dollar_wallets'), Icons.attach_money_rounded),
                for (final w in dollarWallets) _walletTile(w, value: _moneyIn(_dollars(w)!, 'USD')),
                if (otherWallets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _groupLabel(context.t('cm_other_wallets'), Icons.currency_exchange_rounded),
                ],
              ],
            ],
            for (final w in otherWallets) _walletTile(w),
            const SizedBox(height: 16),
            Row(children: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: amount <= 0 || _walletId == null
                    ? null
                    : () => UIHelper.runProcessingAction(
                          context,
                          action: () => provider.payObligation(o, _walletId!, overrideAmount: amount),
                          successKey: 'payment_success',
                        ),
                icon: const Icon(Icons.check_rounded),
                label: Text(context.t('cm_confirm_pay')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: Colors.white10,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
