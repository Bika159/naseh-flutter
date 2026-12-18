import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../widgets/animated_widgets.dart';
import 'dashboard_screen.dart' show AnimatedCounter;

class _Quad {
  final int q;
  final String title;
  final String hint;
  final Color color;
  final IconData icon;
  const _Quad(this.q, this.title, this.hint, this.color, this.icon);
}

const _quads = <_Quad>[
  _Quad(1, 'Urgent & Important', 'Buy first', Color(0xFFFF5A5F), Icons.local_fire_department_rounded),
  _Quad(2, 'Important / Not Urgent', 'Plan & save', Color(0xFF46EC13), Icons.event_available_rounded),
  _Quad(3, 'Urgent / Not Important', 'Find a cheaper option', Color(0xFFFFA726), Icons.swap_horiz_rounded),
  _Quad(4, 'Not Urgent / Not Important', 'Can wait', Color(0xFF90A4AE), Icons.hourglass_bottom_rounded),
];

_Quad _quadOf(int q) => _quads.firstWhere((x) => x.q == q, orElse: () => _quads.last);

IconData _goalIcon(GrowthGoal g) {
  switch (g.roiTag) {
    case 'Health':
      return Icons.favorite_rounded;
    case 'Time':
      return Icons.schedule_rounded;
    case 'Skill':
      return Icons.school_rounded;
    case 'Fun':
      return Icons.celebration_rounded;
  }
  return g.type == 'investment' ? Icons.trending_up_rounded : Icons.shopping_bag_rounded;
}

String _money(double v) => NumberFormat('#,##0', 'en_US').format(v);

class GrowthHubScreen extends StatefulWidget {
  const GrowthHubScreen({super.key});
  @override
  State<GrowthHubScreen> createState() => _GrowthHubScreenState();
}

class _GrowthHubScreenState extends State<GrowthHubScreen> {
  int? _quadFilter;
  String _typeFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final budget = Provider.of<BudgetProvider>(context);
    final goals = budget.growthGoals;
    final visible = goals
        .where((g) => _quadFilter == null || g.priorityQuadrant == _quadFilter)
        .where((g) => _typeFilter == 'all' || g.type == _typeFilter)
        .toList()
      ..sort((a, b) {
        if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
        final byQuad = a.priorityQuadrant.compareTo(b.priorityQuadrant);
        if (byQuad != 0) return byQuad;
        return (a.targetAmount - a.currentAmount).compareTo(b.targetAmount - b.currentAmount);
      });

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showGoalForm(context),
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add_rounded),
        label: Text(context.t('Add Goal'), style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;
        final pad = isMobile ? 16.0 : 28.0;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 28, pad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('Growth Hub'),
                        style: GoogleFonts.manrope(fontSize: isMobile ? 24 : 32, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.5)),
                    Text(context.t('Save for what matters first'), style: const TextStyle(color: kSubtextColor, fontSize: 13)),
                    const SizedBox(height: 20),
                    if (goals.isNotEmpty) ...[
                      _OverviewCard(goals: goals, isMobile: isMobile),
                      const SizedBox(height: 24),
                    ],
                    Text(context.t('Priority Matrix'),
                        style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white70)),
                    const SizedBox(height: 4),
                    Text(context.t('Tap a box to filter your goals'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                    const SizedBox(height: 12),
                    _matrix(goals, isMobile),
                    const SizedBox(height: 20),
                    _typeTabs(goals),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            if (visible.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 120),
                  child: EmptyStateWidget(
                    icon: Icons.savings_outlined,
                    title: context.t(goals.isEmpty ? 'No goals yet' : 'No goals match this filter'),
                    subtitle: context.t('Add a goal to get started.'),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 120),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 420,
                    mainAxisExtent: 236,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) => AnimatedEntry(
                      key: ValueKey('goal_entry_${visible[i].id}'),
                      delay: Duration(milliseconds: 60 + i * 70),
                      duration: const Duration(milliseconds: 500),
                      slideOffset: 12,
                      child: _GoalCard(key: ValueKey(visible[i].id), goal: visible[i]),
                    ),
                    childCount: visible.length,
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _matrix(List<GrowthGoal> goals, bool isMobile) {
    final tiles = _quads.map((q) {
      final qGoals = goals.where((g) => g.priorityQuadrant == q.q).toList();
      final remaining = qGoals.fold(0.0, (s, g) => s + math.max(0.0, g.targetAmount - g.currentAmount));
      return _MatrixTile(
        quad: q,
        count: qGoals.length,
        remaining: remaining,
        selected: _quadFilter == q.q,
        dimmed: _quadFilter != null && _quadFilter != q.q,
        onTap: () => setState(() => _quadFilter = _quadFilter == q.q ? null : q.q),
      );
    }).toList();

    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: isMobile ? 104 : 78,
      ),
      children: tiles,
    );
  }

  Widget _typeTabs(List<GrowthGoal> goals) {
    Widget tab(String value, String label, int count) {
      final active = _typeFilter == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _typeFilter = value),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: active ? kPrimaryColor.withOpacity(0.15) : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: active ? kPrimaryColor.withOpacity(0.45) : Colors.transparent),
              ),
              alignment: Alignment.center,
              child: Text('$label ($count)',
                  style: TextStyle(color: active ? kPrimaryColor : kSubtextColor, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(children: [
        tab('all', context.t('All'), goals.length),
        tab('investment', context.t('Needs'), goals.where((g) => g.type == 'investment').length),
        tab('desire', context.t('Wants'), goals.where((g) => g.type == 'desire').length),
      ]),
    );
  }
}

// ── Overview ───────────────────────────────────────────────────────────────────
class _OverviewCard extends StatelessWidget {
  final List<GrowthGoal> goals;
  final bool isMobile;
  const _OverviewCard({required this.goals, required this.isMobile});

  @override
  Widget build(BuildContext context) {
    final budget = Provider.of<BudgetProvider>(context);
    final saved = goals.fold(0.0, (s, g) => s + math.min(g.currentAmount, g.targetAmount));
    final target = goals.fold(0.0, (s, g) => s + g.targetAmount);
    final pct = target > 0 ? (saved / target).clamp(0.0, 1.0) : 0.0;
    final ready = goals.where((g) => g.isCompleted).length;
    final open = goals.where((g) => !g.isCompleted).toList()
      ..sort((a, b) {
        final byQuad = a.priorityQuadrant.compareTo(b.priorityQuadrant);
        if (byQuad != 0) return byQuad;
        return (a.targetAmount - a.currentAmount).compareTo(b.targetAmount - b.currentAmount);
      });
    final next = open.isEmpty ? null : open.first;
    final hide = budget.isGlobalHide;

    final ring = SizedBox(
      width: 96,
      height: 96,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: pct),
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: v,
                strokeWidth: 9,
                strokeCap: StrokeCap.round,
                backgroundColor: Colors.white.withOpacity(0.07),
                color: kPrimaryColor,
              ),
            ),
            Text('${(v * 100).round()}%', style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
          ],
        ),
      ),
    );

    final stats = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.t('Saved so far'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w600)),
        hide
            ? Text('•••••• EGP', style: GoogleFonts.manrope(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white))
            : AnimatedCounter(
                targetValue: saved,
                suffix: ' EGP',
                style: GoogleFonts.manrope(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
              ),
        Text('${context.t('of')} ${hide ? '••••' : _money(target)} EGP',
            style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _pill(Icons.flag_rounded, '${goals.length} ${context.t('goals')}', Colors.white70),
          if (ready > 0) _pill(Icons.check_circle_rounded, '$ready ${context.t('ready to buy')}', kPrimaryColor),
        ]),
      ],
    );

    return Container(
      padding: EdgeInsets.all(isMobile ? 18 : 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.alphaBlend(kPrimaryColor.withOpacity(0.12), kSurfaceColor), kSurfaceColor],
        ),
        border: Border.all(color: kPrimaryColor.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [ring, const SizedBox(width: 20), Expanded(child: stats)]),
          if (next != null) ...[
            const SizedBox(height: 16),
            _NextUp(goal: next),
          ],
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _NextUp extends StatelessWidget {
  final GrowthGoal goal;
  const _NextUp({required this.goal});

  @override
  Widget build(BuildContext context) {
    final q = _quadOf(goal.priorityQuadrant);
    final remaining = math.max(0.0, goal.targetAmount - goal.currentAmount);
    final hide = Provider.of<BudgetProvider>(context).isGlobalHide;
    return Material(
      color: Colors.black.withOpacity(0.18),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showAddSavings(context, goal.id!),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.lightbulb_rounded, color: q.color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${context.t('Next up')}: ', style: const TextStyle(color: kSubtextColor)),
                    TextSpan(text: goal.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    TextSpan(
                      text: '  ·  ${context.t('remaining')} ${hide ? '••••' : _money(remaining)} EGP',
                      style: const TextStyle(color: kSubtextColor),
                    ),
                  ]),
                  style: const TextStyle(fontSize: 13),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(context.t('Add Savings'), style: TextStyle(color: q.color, fontWeight: FontWeight.w800, fontSize: 12)),
              Icon(Icons.chevron_right_rounded, color: q.color, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Matrix tile ────────────────────────────────────────────────────────────────
class _MatrixTile extends StatefulWidget {
  final _Quad quad;
  final int count;
  final double remaining;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  const _MatrixTile({
    required this.quad,
    required this.count,
    required this.remaining,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  @override
  State<_MatrixTile> createState() => _MatrixTileState();
}

class _MatrixTileState extends State<_MatrixTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.quad;
    final hide = Provider.of<BudgetProvider>(context).isGlobalHide;
    final strong = widget.selected || _hovered;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: widget.dimmed ? 0.45 : 1,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(q.color.withOpacity(strong ? 0.20 : 0.10), kSurfaceColor),
                  kSurfaceColor,
                ],
              ),
              border: Border.all(color: q.color.withOpacity(widget.selected ? 0.9 : (_hovered ? 0.5 : 0.22)), width: widget.selected ? 1.6 : 1.1),
              boxShadow: [if (widget.selected) BoxShadow(color: q.color.withOpacity(0.25), blurRadius: 18)],
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: q.color.withOpacity(0.16), borderRadius: BorderRadius.circular(12)),
                  child: Icon(q.icon, color: q.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.t(q.title),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: q.color, fontWeight: FontWeight.w800, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(
                        widget.count == 0
                            ? context.t(q.hint)
                            : '${widget.count} ${context.t('goals')} · ${context.t('remaining')} ${hide ? '••••' : _money(widget.remaining)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kSubtextColor, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                if (widget.selected) Icon(Icons.filter_alt_rounded, color: q.color, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Goal card ──────────────────────────────────────────────────────────────────
class _GoalCard extends StatefulWidget {
  final GrowthGoal goal;
  const _GoalCard({super.key, required this.goal});

  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final g = widget.goal;
    final q = _quadOf(g.priorityQuadrant);
    final accent = g.isCompleted ? kPrimaryColor : q.color;
    final pct = g.progress.clamp(0.0, 1.0);
    final remaining = math.max(0.0, g.targetAmount - g.currentAmount);
    final hide = provider.isGlobalHide;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(accent.withOpacity(_hovered ? 0.18 : 0.11), kSurfaceColor),
              kSurfaceColor,
              Color.alphaBlend(Colors.black.withOpacity(0.15), kSurfaceColor),
            ],
            stops: const [0, 0.55, 1],
          ),
          border: Border.all(color: accent.withOpacity(_hovered ? 0.5 : 0.18), width: 1.2),
          boxShadow: [BoxShadow(color: accent.withOpacity(_hovered ? 0.18 : 0), blurRadius: 26, offset: const Offset(0, 10))],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [Color.lerp(accent, Colors.white, 0.12)!, accent]),
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [BoxShadow(color: accent.withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 3))],
                    ),
                    child: Icon(_goalIcon(g), color: Colors.black.withOpacity(0.8), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.manrope(fontWeight: FontWeight.w800, fontSize: 15, color: Colors.white)),
                        const SizedBox(height: 2),
                        Row(children: [
                          Container(width: 7, height: 7, decoration: BoxDecoration(color: q.color, shape: BoxShape.circle)),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '${context.t(g.type == 'investment' ? 'Need' : 'Want')}${g.roiTag != null ? ' · ${context.t(g.roiTag!)}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: kSubtextColor, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  _menu(context, provider, g),
                ],
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: hide
                            ? Text('••••••', style: GoogleFonts.manrope(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white38))
                            : AnimatedCounter(
                                targetValue: g.currentAmount,
                                suffix: ' EGP',
                                style: GoogleFonts.manrope(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                      ),
                    ),
                    Text(hide ? '/ ••••' : '/ ${_money(g.targetAmount)}',
                        style: GoogleFonts.manrope(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: _ProgressBar(progress: pct, color: accent),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: g.isCompleted
                        ? Row(children: [
                            const Icon(Icons.verified_rounded, color: kPrimaryColor, size: 16),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(context.t('Ready to buy!'),
                                  style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w800, fontSize: 12)),
                            ),
                          ])
                        : Text(
                            '${(pct * 100).round()}% · ${context.t('remaining')} ${hide ? '••••' : _money(remaining)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                  ),
                  if (!g.isCompleted) ...[
                    _QuickAdd(label: '+100', color: accent, onTap: () => provider.addContributionToGoal(g.id!, 100)),
                    const SizedBox(width: 6),
                    _QuickAdd(label: '+500', color: accent, onTap: () => provider.addContributionToGoal(g.id!, 500)),
                    const SizedBox(width: 6),
                    _QuickAdd(icon: Icons.add_rounded, color: accent, filled: true, onTap: () => showAddSavings(context, g.id!)),
                  ],
                  const SizedBox(width: 10),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, BudgetProvider provider, GrowthGoal g) {
    return PopupMenuButton<String>(
      tooltip: '',
      color: kSurfaceColor,
      icon: const Icon(Icons.more_vert_rounded, size: 20, color: Colors.white54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.white10)),
      onSelected: (v) {
        switch (v) {
          case 'add':
            showAddSavings(context, g.id!);
          case 'withdraw':
            showAddSavings(context, g.id!, withdraw: true);
          case 'edit':
            showGoalForm(context, existing: g);
          case 'delete':
            _confirmDelete(context, provider, g);
        }
      },
      itemBuilder: (_) => [
        _item('add', Icons.add_circle_rounded, context.t('Add Savings'), kPrimaryColor),
        if (g.currentAmount > 0) _item('withdraw', Icons.remove_circle_rounded, context.t('Withdraw'), Colors.orangeAccent),
        _item('edit', Icons.edit_rounded, context.t('Edit'), Colors.lightBlueAccent),
        const PopupMenuDivider(height: 8),
        _item('delete', Icons.delete_rounded, context.t('Delete'), Colors.redAccent),
      ],
    );
  }

  PopupMenuItem<String> _item(String v, IconData icon, String label, Color color) => PopupMenuItem(
        value: v,
        height: 42,
        child: Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 12), Text(label, style: TextStyle(color: color))]),
      );

  void _confirmDelete(BuildContext context, BudgetProvider provider, GrowthGoal g) {
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(context.t('Delete Goal'), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
        content: Text('${context.t('Are you sure you want to delete')} "${g.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white70))),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dCtx);
              provider.deleteGrowthGoal(g.id!);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: Text(context.t('Delete')),
          ),
        ],
      ),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final Color color;
  final bool filled;
  final VoidCallback onTap;
  const _QuickAdd({this.label, this.icon, required this.color, this.filled = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? color : color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 32,
          constraints: const BoxConstraints(minWidth: 32),
          padding: EdgeInsets.symmetric(horizontal: label != null ? 10 : 0),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(filled ? 0 : 0.3)),
          ),
          child: label != null
              ? Text(label!, style: GoogleFonts.manrope(color: color, fontWeight: FontWeight.w800, fontSize: 12))
              : Icon(icon, size: 18, color: Colors.black),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final double progress;
  final Color color;
  const _ProgressBar({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Stack(
        children: [
          Container(height: 9, color: Colors.white.withOpacity(0.06)),
          TweenAnimationBuilder<double>(
            tween: Tween(end: progress),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => FractionallySizedBox(
              widthFactor: v.clamp(0.0, 1.0),
              child: Container(
                height: 9,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [color.withOpacity(0.55), color]),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [BoxShadow(color: color.withOpacity(0.35), blurRadius: 8)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Add / withdraw savings ─────────────────────────────────────────────────────
void showAddSavings(BuildContext context, String goalId, {bool withdraw = false}) {
  showDialog(context: context, builder: (_) => _SavingsDialog(goalId: goalId, withdraw: withdraw));
}

class _SavingsDialog extends StatefulWidget {
  final String goalId;
  final bool withdraw;
  const _SavingsDialog({required this.goalId, required this.withdraw});

  @override
  State<_SavingsDialog> createState() => _SavingsDialogState();
}

class _SavingsDialogState extends State<_SavingsDialog> {
  final _ctrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save(BudgetProvider provider) {
    final amount = double.tryParse(_ctrl.text.trim()) ?? 0;
    if (amount <= 0) return;
    Navigator.pop(context);
    provider.addContributionToGoal(widget.goalId, widget.withdraw ? -amount : amount);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final goal = provider.growthGoals.where((g) => g.id == widget.goalId).firstOrNull;
    if (goal == null) return const SizedBox.shrink();
    final accent = widget.withdraw ? Colors.orangeAccent : kPrimaryColor;
    final typed = double.tryParse(_ctrl.text.trim()) ?? 0;
    final after = (goal.currentAmount + (widget.withdraw ? -typed : typed)).clamp(0.0, double.infinity);
    final afterPct = goal.targetAmount > 0 ? (after / goal.targetAmount).clamp(0.0, 1.0) : 0.0;
    final remaining = math.max(0.0, goal.targetAmount - goal.currentAmount);
    final quick = widget.withdraw
        ? <double>[100, 500, goal.currentAmount].where((v) => v > 0 && v <= goal.currentAmount).toSet().toList()
        : <double>[100, 500, 1000, if (remaining > 0) remaining].toSet().toList();

    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(context.t(widget.withdraw ? 'Withdraw' : 'Add Savings'), style: TextStyle(color: accent, fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(goal.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _save(provider),
              style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                suffixText: 'EGP',
                hintText: '0',
                filled: true,
                fillColor: kBgColor.withOpacity(0.5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in quick)
                  ActionChip(
                    label: Text(v == remaining && !widget.withdraw
                        ? '${context.t('Complete it')} (${_money(v)})'
                        : v == goal.currentAmount && widget.withdraw
                            ? '${context.t('All')} (${_money(v)})'
                            : _money(v)),
                    labelStyle: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 12),
                    backgroundColor: accent.withOpacity(0.10),
                    side: BorderSide(color: accent.withOpacity(0.3)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    onPressed: () => _ctrl.text = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${_money(goal.currentAmount)} → ${_money(after)} EGP',
                    style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w600)),
                Text('${(afterPct * 100).round()}%', style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            _ProgressBar(progress: afterPct, color: accent),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton(
          onPressed: typed > 0 ? () => _save(provider) : null,
          style: ElevatedButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.black),
          child: Text(context.t('Save'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}

// ── Add / edit goal ────────────────────────────────────────────────────────────
void showGoalForm(BuildContext context, {GrowthGoal? existing}) {
  showDialog(context: context, builder: (_) => _GoalFormDialog(existing: existing));
}

class _GoalFormDialog extends StatefulWidget {
  final GrowthGoal? existing;
  const _GoalFormDialog({this.existing});

  @override
  State<_GoalFormDialog> createState() => _GoalFormDialogState();
}

class _GoalFormDialogState extends State<_GoalFormDialog> {
  late final _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
  late final _targetCtrl = TextEditingController(
      text: widget.existing == null ? '' : widget.existing!.targetAmount.toStringAsFixed(0));
  late final _savedCtrl = TextEditingController(
      text: widget.existing == null ? '' : widget.existing!.currentAmount.toStringAsFixed(0));
  late final _noteCtrl = TextEditingController(text: widget.existing?.note ?? '');
  late String _type = widget.existing?.type ?? 'investment';
  late int _quadrant = widget.existing?.priorityQuadrant ?? 2;
  late String? _tag = widget.existing?.roiTag;
  bool _triedSave = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _targetCtrl.dispose();
    _savedCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  List<String> get _tags => _type == 'investment' ? const ['Health', 'Time', 'Skill'] : const ['Fun'];

  void _save() {
    final title = _titleCtrl.text.trim();
    final target = double.tryParse(_targetCtrl.text.trim()) ?? 0;
    final saved = double.tryParse(_savedCtrl.text.trim()) ?? 0;
    if (title.isEmpty || target <= 0) {
      setState(() => _triedSave = true);
      return;
    }
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final e = widget.existing;
    final goal = GrowthGoal(
      id: e?.id,
      title: title,
      type: _type,
      priorityQuadrant: _quadrant,
      roiTag: _tags.contains(_tag) ? _tag : null,
      note: _noteCtrl.text.trim(),
      targetAmount: target,
      currentAmount: saved,
      orderIndex: e?.orderIndex ?? 0,
      createdAt: e?.createdAt,
    );
    Navigator.pop(context);
    if (e == null) {
      provider.addGrowthGoal(goal);
    } else {
      provider.updateGrowthGoal(goal);
    }
  }

  InputDecoration _dec(String label, IconData icon, {String? suffix, bool error = false}) => InputDecoration(
        labelText: label,
        suffixText: suffix,
        prefixIcon: Icon(icon, size: 20, color: kPrimaryColor),
        filled: true,
        fillColor: kBgColor.withOpacity(0.5),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: error ? Colors.redAccent : Colors.white.withOpacity(0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: kPrimaryColor, width: 1.5),
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _choice(String label, bool selected, Color color, VoidCallback onTap, {IconData? icon}) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? color.withOpacity(0.16) : Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : Colors.white12, width: selected ? 1.5 : 1),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 16, color: selected ? color : kSubtextColor), const SizedBox(width: 6)],
            Text(label, style: TextStyle(color: selected ? color : Colors.white70, fontWeight: selected ? FontWeight.w800 : FontWeight.w500, fontSize: 13)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final targetError = _triedSave && (double.tryParse(_targetCtrl.text.trim()) ?? 0) <= 0;
    final titleError = _triedSave && _titleCtrl.text.trim().isEmpty;
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(context.t(isEdit ? 'Edit Goal' : 'Add Goal'), style: const TextStyle(fontWeight: FontWeight.w800, color: kPrimaryColor)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _titleCtrl, autofocus: !isEdit, decoration: _dec(context.t('Product Name'), Icons.shopping_bag_outlined, error: titleError)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _targetCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: _dec(context.t('Target Price'), Icons.sell_outlined, suffix: 'EGP', error: targetError),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _savedCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: _dec(context.t('Saved so far'), Icons.savings_outlined, suffix: 'EGP'),
                  ),
                ),
              ]),
              _label(context.t('Type')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _choice(context.t('Need'), _type == 'investment', kPrimaryColor, () => setState(() => _type = 'investment'), icon: Icons.trending_up_rounded),
                _choice(context.t('Want'), _type == 'desire', Colors.orangeAccent, () => setState(() => _type = 'desire'), icon: Icons.celebration_rounded),
              ]),
              _label(context.t('What does it give you?')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final tag in _tags)
                  _choice(context.t(tag), _tag == tag, Colors.lightBlueAccent, () => setState(() => _tag = _tag == tag ? null : tag),
                      icon: _goalIcon(GrowthGoal(title: '', type: _type, priorityQuadrant: 1, targetAmount: 0, roiTag: tag))),
              ]),
              _label(context.t('Priority')),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 3.6,
                children: [
                  for (final q in _quads)
                    GestureDetector(
                      onTap: () => setState(() => _quadrant = q.q),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: _quadrant == q.q ? q.color.withOpacity(0.16) : Colors.white.withOpacity(0.03),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _quadrant == q.q ? q.color : Colors.white12, width: _quadrant == q.q ? 1.5 : 1),
                          ),
                          child: Row(children: [
                            Icon(q.icon, size: 16, color: q.color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(context.t(q.title),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _quadrant == q.q ? q.color : Colors.white70,
                                    fontWeight: _quadrant == q.q ? FontWeight.w800 : FontWeight.w500,
                                  )),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: _noteCtrl, decoration: _dec(context.t('Note (optional)'), Icons.notes_rounded)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton(
          onPressed: _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimaryColor,
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(context.t('Save'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}
