import '../widgets/transfer_dialog.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../providers/language_provider.dart';
import '../widgets/add_wallet_dialog.dart';
import '../widgets/add_debt_dialog.dart';
import '../widgets/add_expense_dialog.dart';
import '../widgets/commitments_section.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/floating_chat.dart';
import '../widgets/pin_entry_dialog.dart';
import '../widgets/telegram_link_dialog.dart';
import '../widgets/auto_capture_dialog.dart';
import '../services/capture_service.dart';
import '../utils/ui_helper.dart';
import '../providers/budget_provider.dart';
import 'person_statement_screen.dart';

class MainNavigationShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainNavigationShell({super.key, required this.navigationShell});

  /// Off in the demo build so screen captures aren't covered by the floating buttons.
  static bool showFloatingButtons = true;

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _NavMeta {
  final String labelKey;
  final IconData icon;
  const _NavMeta(this.labelKey, this.icon);
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  static const _prefsKey = 'nav_order';
  static const _adminIndex = 9;
  static const _ratesIndex = 10;
  static const _moreMenuIndices = {2, 3, 5, 8, _ratesIndex, _adminIndex};
  static const _navMeta = <int, _NavMeta>{
    0: _NavMeta('Dashboard', Icons.dashboard_rounded),
    1: _NavMeta('Spending', Icons.receipt_long_rounded),
    2: _NavMeta('Owed to Me', Icons.handshake_rounded),
    3: _NavMeta('Money I Owe', Icons.account_balance_wallet_rounded),
    4: _NavMeta('Growth Hub', Icons.auto_graph_rounded),
    5: _NavMeta('Tasks', Icons.task_alt_rounded),
    // 6 (Time Compass) is hidden: the Tasks page covers the same priority lists.
    7: _NavMeta('AI Advisor', Icons.psychology_rounded),
    8: _NavMeta('Billing', Icons.settings_rounded),
    _adminIndex: _NavMeta('Admin', Icons.admin_panel_settings_rounded),
    _ratesIndex: _NavMeta('rates_title', Icons.currency_exchange_rounded),
  };

  List<int> _order = _navMeta.keys.toList();
  bool _reorderMode = false;

  Widget _reorderable(Key key, int index, Widget child) => _reorderMode
      ? ReorderableDelayedDragStartListener(key: key, index: index, child: child)
      : KeyedSubtree(key: key, child: child);

  Widget _reorderToggle(VoidCallback onToggled) {
    final on = _reorderMode;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: on ? kPrimaryColor.withOpacity(0.15) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            setState(() => _reorderMode = !_reorderMode);
            onToggled();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(on ? Icons.check_rounded : Icons.swap_vert_rounded, size: 18, color: on ? kPrimaryColor : kSubtextColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t(on ? 'Done' : 'Reorder pages'),
                    style: TextStyle(color: on ? kPrimaryColor : kSubtextColor, fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadOrder();
    // Android app: make sure the phone's auto-capture still has this account's link (reinstall / new login).
    CaptureService.syncIfEnabled();
  }

  Future<void> _loadOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey);
      if (saved == null) return;
      final parsed = saved.map(int.tryParse).whereType<int>().where(_navMeta.containsKey).toSet().toList();
      for (final i in _navMeta.keys) {
        if (!parsed.contains(i)) parsed.add(i);
      }
      if (mounted) setState(() => _order = parsed);
    } catch (e) {
      debugPrint('Nav order load failed: $e');
    }
  }

  Future<void> _saveOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, _order.map((i) => '$i').toList());
    } catch (e) {
      debugPrint('Nav order save failed: $e');
    }
  }

  bool get _isAdmin => Provider.of<BudgetProvider>(context, listen: false).isAdmin;

  List<int> _visible(Iterable<int> candidates) =>
      _order.where((i) => candidates.contains(i) && (i != _adminIndex || _isAdmin)).toList();

  /// Applies a reorder made on a subset (sidebar or "More" sheet) back onto the full order,
  /// keeping items outside the subset where they were.
  void _reorderSubset(List<int> subset, int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    final reordered = List<int>.from(subset);
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    final queue = reordered.iterator;
    setState(() {
      _order = _order.map((i) {
        if (!subset.contains(i)) return i;
        queue.moveNext();
        return queue.current;
      }).toList();
    });
    _saveOrder();
  }

  Widget _dragProxy(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        color: Colors.transparent,
        child: Transform.scale(
          scale: 1 + 0.04 * Curves.easeOut.transform(animation.value),
          child: Container(
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kPrimaryColor.withOpacity(0.6)),
              boxShadow: [BoxShadow(color: kPrimaryColor.withOpacity(0.25), blurRadius: 18)],
            ),
            child: child,
          ),
        ),
      ),
      child: child,
    );
  }

  void _showAddDialog() {
    final selectedIndex = widget.navigationShell.currentIndex;
    final statement = PersonStatementScreen.current;
    final statementBranch = statement?.debtType == 'receivable' ? 2 : 3;
    if (statement != null && selectedIndex == statementBranch) {
      UIHelper.showAnimatedDialog(
        context: context,
        builder: (_) => AddDebtDialog(debtType: statement.debtType, initialPerson: statement.personName),
      );
      return;
    }
    if (selectedIndex == 0) {
      UIHelper.showAnimatedDialog(context: context, builder: (_) => const AddWalletDialog());
    } else if (selectedIndex == 1) {
      _showSpendingSelector();
    } else if (selectedIndex == 2) {
      UIHelper.showAnimatedDialog(context: context, builder: (_) => const AddDebtDialog(debtType: 'receivable'));
    } else if (selectedIndex == 3) {
      UIHelper.showAnimatedDialog(context: context, builder: (_) => const AddDebtDialog(debtType: 'payable'));
    }
  }

  void _showSpendingSelector() {
    UIHelper.showAnimatedDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
        title: Text(context.t('Add New Entry'), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.shopping_cart, color: kPrimaryColor),
              title: Text(context.t('Daily Expense'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                UIHelper.showAnimatedDialog(context: context, builder: (_) => const AddExpenseDialog());
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month, color: kPrimaryColor),
              title: Text(context.t('Monthly Obligation'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                showCommitmentEditor(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded, color: kPrimaryColor),
              title: Text(context.t('Transfer Between Wallets'), style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                UIHelper.showAnimatedDialog(context: context, builder: (_) => const TransferDialog());
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showTelegramLink() {
    UIHelper.showAnimatedDialog(context: context, builder: (_) => const TelegramLinkDialog());
  }

  void _logout() async {
    final budget = Provider.of<BudgetProvider>(context, listen: false);
    await budget.signOut();
    if (mounted) context.go('/login');
  }

  void _showMoreMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
              StatefulBuilder(
                builder: (sheetCtx, setSheet) {
                  final items = _visible(_moreMenuIndices);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReorderableListView(
                        shrinkWrap: true,
                        buildDefaultDragHandles: false,
                        proxyDecorator: _dragProxy,
                        onReorder: (o, n) {
                          _reorderSubset(items, o, n);
                          setSheet(() {});
                        },
                        children: [
                          for (var i = 0; i < items.length; i++)
                            _reorderable(
                              ValueKey('more_${items[i]}'),
                              i,
                              _moreMenuItem(ctx, items[i], context.t(_navMeta[items[i]]!.labelKey), _navMeta[items[i]]!.icon,
                                  dragIndex: _reorderMode ? i : null),
                            ),
                        ],
                      ),
                      _reorderToggle(() => setSheet(() {})),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreMenuItem(BuildContext sheetCtx, int index, String label, IconData icon, {int? dragIndex}) {
    final isSelected = widget.navigationShell.currentIndex == index;
    return ListTile(
      leading: Icon(icon, color: isSelected ? kPrimaryColor : kSubtextColor),
      title: Text(
        label,
        style: TextStyle(
          color: isSelected ? kPrimaryColor : Colors.white,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (isSelected) const Icon(Icons.check_rounded, color: kPrimaryColor, size: 18),
        if (dragIndex != null) _dragHandle(dragIndex),
      ]),
      onTap: () {
        Navigator.pop(sheetCtx);
        widget.navigationShell.goBranch(index);
      },
    );
  }

  Future<void> _handlePrivacyToggle(BudgetProvider budget) async {
    if (!budget.isGlobalHide) {
      budget.hideGlobal();
      return;
    }
    final ok = await showPinEntryDialog(context);
    if (ok && mounted) {
      budget.revealGlobal();
    }
  }

  @override
  Widget build(BuildContext context) {
    final langProv = Provider.of<LanguageProvider>(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        bool isMobile = constraints.maxWidth < 800;
        final int currentIndex = widget.navigationShell.currentIndex;

        // Map branch index to bottom bar index
        int safeBottomIndex = 4; // Default to 'More'
        if (currentIndex == 0) safeBottomIndex = 0;
        else if (currentIndex == 1) safeBottomIndex = 1;
        else if (currentIndex == 4) safeBottomIndex = 2; // Growth Hub
        else if (currentIndex == 7) safeBottomIndex = 3; // AI Advisor

        return SizedBox.expand(
          child: Stack(
            children: [
              Scaffold(
                appBar: AppBar(
                  backgroundColor: kSurfaceColor,
                  title: Text(context.t('BudgetAI'), style: GoogleFonts.manrope(fontWeight: FontWeight.w900, color: kPrimaryColor)),
                  actions: [
                    Consumer<BudgetProvider>(
                      builder: (context, budget, _) => TextButton(
                        onPressed: budget.toggleDisplayCurrency,
                        child: Text(
                          budget.isUsdPreferred ? 'USD' : 'EGP',
                          style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    Consumer<BudgetProvider>(
                      builder: (context, budget, _) => IconButton(
                        icon: Icon(
                          budget.isGlobalHide ? Icons.visibility_off : Icons.visibility, 
                          color: budget.isGlobalHide ? kPrimaryColor : Colors.white,
                          size: 24,
                        ),
                        onPressed: () => _handlePrivacyToggle(budget),
                        tooltip: context.t('Toggle Global Privacy'),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                      onPressed: _showTelegramLink,
                      tooltip: context.t('Telegram bot'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.language, color: Colors.white),
                      onPressed: langProv.toggleLanguage,
                    ),
                    IconButton(
                      icon: const Icon(Icons.logout, color: Colors.redAccent),
                      onPressed: _logout,
                    ),
                  ],
                ),
                floatingActionButton: MainNavigationShell.showFloatingButtons && currentIndex <= 3
                    ? AnimatedButton(
                        onPressed: _showAddDialog,
                        scaleFactor: 0.9,
                        child: FloatingActionButton(
                          onPressed: _showAddDialog,
                          backgroundColor: kPrimaryColor,
                          child: const Icon(Icons.add, color: Colors.black),
                        ),
                      )
                    : null,
                bottomNavigationBar: isMobile ? BottomNavigationBar(
                  currentIndex: safeBottomIndex,
                  showUnselectedLabels: false,
                  selectedItemColor: kPrimaryColor,
                  unselectedItemColor: kSubtextColor,
                  backgroundColor: kSurfaceColor,
                  type: BottomNavigationBarType.fixed,
                  onTap: (index) {
                    if (index == 0) widget.navigationShell.goBranch(0);
                    else if (index == 1) widget.navigationShell.goBranch(1);
                    else if (index == 2) widget.navigationShell.goBranch(4); // Growth Hub
                    else if (index == 3) widget.navigationShell.goBranch(7); // AI Advisor
                    else if (index == 4) _showMoreMenu(context);
                  },
                  items: [
                    BottomNavigationBarItem(icon: const Icon(Icons.dashboard_rounded), label: context.t('Home')),
                    BottomNavigationBarItem(icon: const Icon(Icons.receipt_long_rounded), label: context.t('Spending')),
                    BottomNavigationBarItem(icon: const Icon(Icons.auto_graph_rounded), label: context.t('Growth')),
                    BottomNavigationBarItem(icon: const Icon(Icons.psychology_rounded), label: context.t('AI')),
                    BottomNavigationBarItem(icon: const Icon(Icons.more_horiz_rounded), label: context.t('More')),
                  ],
                ) : null,
                body: isMobile 
                  ? widget.navigationShell
                  : Row(
                    children: [
                      Container(
                        width: 250,
                        color: kSurfaceColor,
                        child: Column(
                          children: [
                            const SizedBox(height: 40),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(context.t('BudgetAI'), style: GoogleFonts.manrope(fontSize: 24, fontWeight: FontWeight.w900, color: kPrimaryColor)),
                                const SizedBox(width: 10),
                                Consumer<BudgetProvider>(
                                  builder: (context, budget, _) => TextButton(
                                    onPressed: budget.toggleDisplayCurrency,
                                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(40, 40)),
                                    child: Text(
                                      budget.isUsdPreferred ? 'USD' : 'EGP',
                                      style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.language, color: Colors.white, size: 20),
                                  onPressed: langProv.toggleLanguage,
                                ),
                                Consumer<BudgetProvider>(
                                  builder: (context, budget, _) => IconButton(
                                    icon: Icon(
                                      budget.isGlobalHide ? Icons.visibility_off : Icons.visibility, 
                                      color: budget.isGlobalHide ? kPrimaryColor : Colors.white,
                                      size: 20,
                                    ),
                                    onPressed: () => _handlePrivacyToggle(budget),
                                    tooltip: context.t('Toggle Global Privacy'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 40),
                            Expanded(
                              child: Consumer<BudgetProvider>(
                                builder: (context, budget, _) {
                                  final items = _visible(_navMeta.keys);
                                  return ReorderableListView(
                                    buildDefaultDragHandles: false,
                                    proxyDecorator: _dragProxy,
                                    onReorder: (o, n) => _reorderSubset(items, o, n),
                                    children: [
                                      for (var i = 0; i < items.length; i++)
                                        _reorderable(
                                          ValueKey('nav_${items[i]}'),
                                          i,
                                          _navItem(items[i], _navMeta[items[i]]!.labelKey, _navMeta[items[i]]!.icon,
                                              dragIndex: _reorderMode ? i : null),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                            _reorderToggle(() {}),
                            ListTile(
                              leading: const Icon(Icons.send_rounded, color: kPrimaryColor),
                              title: Text(context.t('Telegram bot'), style: const TextStyle(color: Colors.white)),
                              onTap: _showTelegramLink,
                            ),
                            ListTile(
                              leading: const Icon(Icons.bolt_rounded, color: kPrimaryColor),
                              title: Text(context.t('Auto-capture'), style: const TextStyle(color: Colors.white)),
                              onTap: () => UIHelper.showAnimatedDialog(context: context, builder: (_) => const AutoCaptureDialog()),
                            ),
                            ListTile(
                              leading: const Icon(Icons.logout, color: Colors.redAccent),
                              title: Text(context.t('Logout'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                              onTap: _logout,
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                      Expanded(child: widget.navigationShell),
                    ],
                  ),
              ),
              if (MainNavigationShell.showFloatingButtons) FloatingNasehChat(currentTabIndex: currentIndex),
            ],
          ),
        );
      },
    );
  }

  Widget _navItem(int index, String labelKey, IconData icon, {int? dragIndex}) {
    bool isSelected = widget.navigationShell.currentIndex == index;
    return ListTile(
      leading: Icon(icon, color: isSelected ? kPrimaryColor : kSubtextColor),
      title: Text(context.t(labelKey), style: TextStyle(color: isSelected ? kPrimaryColor : kSubtextColor, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
      trailing: dragIndex == null ? null : _dragHandle(dragIndex),
      onTap: () => widget.navigationShell.goBranch(index),
      tileColor: isSelected ? kPrimaryColor.withOpacity(0.1) : Colors.transparent,
    );
  }

  /// Immediate drag (no long-press) for mouse users; long-press anywhere on the row still works.
  Widget _dragHandle(int dragIndex) {
    return ReorderableDragStartListener(
      index: dragIndex,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Tooltip(
          message: context.t('Drag to reorder'),
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Icon(Icons.drag_indicator_rounded, size: 18, color: Colors.white24),
          ),
        ),
      ),
    );
  }
}
