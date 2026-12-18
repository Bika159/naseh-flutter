// Demo build for screen recordings and presentations: the real app screens with in-memory data.
// Nothing is read from or written to the user's Firebase data.
//   flutter build web -t lib/demo/demo_main.dart -o build/demo --no-pub --no-wasm-dry-run
// URL params: page=dashboard|expenses|billing|owed|payable|chat|goals|tasks, state=before|after (breakfast recorded), lang=ar|en
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;

import '../firebase_options.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../screens/ai_advisor_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/expenses_screen.dart';
import '../screens/growth_hub_screen.dart';
import '../screens/history_screen.dart';
import '../screens/main_navigation.dart';
import '../screens/money_i_owe_screen.dart';
import '../screens/owed_to_me_screen.dart';
import '../screens/tasks_screen.dart';
import '../theme.dart';
import '../models/exchange_rates.dart';
import '../screens/rates_screen.dart';
import '../screens/rate_detail_screen.dart';

const _breakfast = 35.0;

DateTime _at(int daysAgo, int hour, int minute) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day, hour, minute).subtract(Duration(days: daysAgo));
}

List<Wallet> _wallets(bool after) => [
      Wallet(id: 'nbe', name: 'البنك الأهلي', icon: '', assetType: 'Bank', balance: 18450, currency: 'EGP'),
      Wallet(id: 'insta', name: 'InstaPay', icon: '', assetType: 'Digital Wallet', balance: 3250, currency: 'EGP'),
      Wallet(id: 'voda', name: 'Vodafone Cash', icon: '', assetType: 'Digital Wallet', balance: 1180, currency: 'EGP'),
      Wallet(id: 'cash', name: 'Cash/Physical', icon: '', assetType: 'Cash', balance: after ? 965 - _breakfast : 965, currency: 'EGP'),
      Wallet(id: 'payoneer', name: 'Payoneer', icon: '', assetType: 'Bank', balance: 350, currency: 'USD'),
      Wallet(id: 'binance', name: 'Binance', icon: '', assetType: 'Crypto Platform', balance: 0, currency: 'USDT',
          multiAssets: {'USDT': 420, 'BTC': 0.0035}),
    ];

Expense _exp(String desc, double amount, String walletId, String walletName, String category, DateTime at, {String type = 'daily', String? ob}) =>
    Expense(
      id: 'e${at.millisecondsSinceEpoch}',
      description: desc,
      amount: amount,
      originalAmount: amount,
      originalCurrency: 'EGP',
      walletId: walletId,
      walletName: walletName,
      category: category,
      timestamp: at,
      type: ob != null ? 'obligation' : type,
      obligationId: ob,
      userId: 'demo',
    );

List<Expense> _expenses(bool after) => [
      if (after) _exp('فطار', _breakfast, 'cash', 'Cash/Physical', 'Food', _at(0, 8, 42)),
      _exp('سوبر ماركت', 420, 'insta', 'InstaPay', 'Shopping', _at(1, 19, 10)),
      _exp('بنزين', 300, 'cash', 'Cash/Physical', 'Transport', _at(1, 7, 55), ob: 'o_fuel'),
      _exp('قهوة مع الزميلات', 85, 'voda', 'Vodafone Cash', 'Food', _at(2, 13, 20)),
      _exp('فاتورة النت', 250, 'voda', 'Vodafone Cash', 'Utilities', _at(3, 18, 5), ob: 'o_net'),
      _exp('الكهربا', 380, 'insta', 'InstaPay', 'Utilities', _at(2, 10, 0), ob: 'o_elec'),
      _exp('مصروف أخويا', 350, 'cash', 'Cash/Physical', 'Family', _at(1, 9, 0), ob: 'o_allow'),
      _exp('كورس Deep Learning', 1200, 'insta', 'InstaPay', 'Other', _at(4, 21, 30), type: 'work'),
      _exp('صيدلية', 140, 'cash', 'Cash/Physical', 'Medical', _at(5, 17, 45)),
    ];

TransactionLog _tx(String id, String action, String entity, double amount, String wallet, DateTime at, {String person = '', String note = ''}) =>
    TransactionLog(
      id: id,
      transactionId: 'TX-${id.toUpperCase()}',
      action: action,
      entityName: entity,
      personName: person,
      amount: amount,
      walletSource: wallet,
      note: note,
      timestamp: at,
      userId: 'demo',
    );

List<TransactionLog> _transactions(bool after) => [
      if (after) _tx('n35f8k', 'Daily Expense', 'Spent 35.00 EGP on Food', _breakfast, 'Cash/Physical', _at(0, 8, 42), note: 'فطار'),
      _tx('s42q1a', 'Daily Expense', 'Spent 420.00 EGP on Shopping', 420, 'InstaPay', _at(1, 19, 10), note: 'سوبر ماركت'),
      _tx('b30z9c', 'Daily Expense', 'Spent 300.00 EGP on Transport', 300, 'Cash/Physical', _at(1, 7, 55), note: 'بنزين'),
      _tx('l50m2d', 'Lent Money', 'Lent 500.00 EGP', 500, 'InstaPay', _at(2, 11, 0), person: 'منى', note: 'سلفة'),
      _tx('t1k7pe', 'Transfer', 'Moved 2000 EGP from البنك الأهلي to InstaPay', 2000, 'البنك الأهلي', _at(3, 10, 15), note: 'رسوم InstaPay 2 ج.م'),
      _tx('f12r8g', 'Add Funds', 'Received 9500.00 EGP', 9500, 'البنك الأهلي', _at(6, 9, 0), note: 'المرتب'),
    ];

List<Debt> _debts() => [
      Debt(id: 'd1', person: 'منى', amount: 500, dueDate: 'Flexible', type: 'receivable', note: 'سلفة', createdAt: _at(2, 11, 0), userId: 'demo'),
      Debt(id: 'd2', person: 'سارة', amount: 1200, dueDate: 'Flexible', type: 'receivable', note: 'حجز الرحلة', createdAt: _at(9, 16, 0), userId: 'demo'),
      Debt(id: 'd3', person: 'سارة', amount: 300, dueDate: 'Flexible', type: 'receivable', note: 'هدية عيد ميلاد ريم', createdAt: _at(4, 14, 0), userId: 'demo'),
      Debt(id: 'd4', person: 'مدام هالة', amount: 1000, dueDate: 'Flexible', type: 'payable', note: 'قسط الجمعية', createdAt: _at(7, 12, 0), userId: 'demo'),
      // Settled records — shown in the collapsed "settled history" list and the full statement.
      Debt(id: 'd5', person: 'سارة', amount: 800, dueDate: 'Flexible', type: 'receivable', note: 'تذكرة القطر', createdAt: _at(48, 13, 0), isPaid: true, paidAt: _at(35, 18, 0), userId: 'demo'),
      Debt(id: 'd6', person: 'كريم', amount: 2500, dueDate: 'Flexible', type: 'receivable', note: 'تصوير ومونتاج', createdAt: _at(40, 12, 0), isPaid: true, paidAt: _at(20, 15, 0), userId: 'demo'),
      Debt(id: 'd7', person: 'كريم', amount: 1500, dueDate: 'Flexible', type: 'payable', note: 'تمويل إعلانات', createdAt: _at(30, 10, 0), isPaid: true, paidAt: _at(12, 11, 0), userId: 'demo'),
      Debt(id: 'd8', person: 'كريم', amount: 600, dueDate: 'Flexible', type: 'receivable', note: 'إدارة صفحة', createdAt: _at(5, 10, 0), userId: 'demo'),
    ];

const _routes = {
  'dashboard': '/dashboard',
  'expenses': '/expenses',
  'owed': '/owed-to-me',
  'payable': '/money-i-owe',
  'goals': '/growth-hub',
  'tasks': '/tasks',
  'chat': '/ai-advisor',
  'billing': '/billing',
  'rates': '/rates',
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
  final q = Uri.base.queryParameters;
  final after = q['state'] != 'before';
  MainNavigationShell.showFloatingButtons = q['buttons'] == '1';

  final budget = BudgetProvider()
    ..seedDemo(
      user: AppUser(uid: 'fatma@demo.naseh', name: 'Dr. Fatma', email: 'fatma@demo.naseh', governorate: 'Kafr El-Sheikh'),
      wallets: _wallets(after),
      expenses: _expenses(after),
      debts: _debts(),
      transactions: _transactions(after),
      tasks: _tasks(),
      obligations: _obligations(),
    )
    ..revealGlobal();
  final lang = LanguageProvider();
  if ((q['lang'] ?? 'ar') == 'ar' && lang.locale != 'ar') lang.toggleLanguage();

  GoRoute route(String path, Widget child) => GoRoute(path: path, builder: (_, __) => child);
  final rootKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: _routes[q['page']] ?? '/dashboard',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainNavigationShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [route('/dashboard', const DashboardScreen())]),
          StatefulShellBranch(routes: [route('/expenses', const ExpensesScreen())]),
          StatefulShellBranch(routes: [route('/owed-to-me', const OwedToMeScreen())]),
          StatefulShellBranch(routes: [route('/money-i-owe', const MoneyIOweScreen())]),
          StatefulShellBranch(routes: [route('/growth-hub', const GrowthHubScreen())]),
          StatefulShellBranch(routes: [route('/tasks', const TasksScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/time-compass', redirect: (_, __) => '/tasks')]),
          StatefulShellBranch(routes: [route('/ai-advisor', const AIAdvisorScreen())]),
          StatefulShellBranch(routes: [route('/billing', const HistoryScreen())]),
          StatefulShellBranch(routes: [route('/admin', const SizedBox())]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/rates',
              builder: (_, __) => const RatesScreen(),
              routes: [
                GoRoute(
                  path: ':code',
                  parentNavigatorKey: rootKey,
                  builder: (_, state) => RateDetailScreen(
                    code: state.pathParameters['code']!.toUpperCase(),
                    args: state.extra is RateDetailArgs ? state.extra as RateDetailArgs : null,
                  ),
                ),
              ],
            ),
          ]),
        ],
      ),
    ],
  );

  runApp(ProviderScope(child: MultiProvider(
    providers: [
      ChangeNotifierProvider<BudgetProvider>.value(value: budget),
      ChangeNotifierProvider.value(value: lang),
    ],
    child: Builder(builder: (context) {
      final isAr = lang.locale == 'ar';
      final base = ThemeData.dark().textTheme;
      final textTheme = isAr
          ? GoogleFonts.readexProTextTheme(base).apply(fontFamilyFallback: [GoogleFonts.manrope().fontFamily!])
          : GoogleFonts.manropeTextTheme(base).apply(fontFamilyFallback: [GoogleFonts.readexPro().fontFamily!]);
      return MaterialApp.router(
        title: 'ناصح',
        debugShowCheckedModeBanner: false,
        routerConfig: router,
        theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: kBgColor, textTheme: textTheme),
        builder: (c, child) => Directionality(textDirection: isAr ? TextDirection.rtl : TextDirection.ltr, child: child!),
      );
    }),
  )));
}


List<TimeTask> _tasks() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return [
    TimeTask(id: 't1', title: 'تصحيح كويز سكشن 3', note: 'الدفعة التانية — 42 ورقة', quadrant: 1, dueAt: today.add(const Duration(hours: 14)), dueHasTime: true,
        steps: const [TaskStep('سكشن أ', done: true), TaskStep('سكشن ب'), TaskStep('رفع الدرجات على السيستم')]),
    TimeTask(id: 't2', title: 'تحضير محاضرة Machine Learning', note: '', quadrant: 2, dueAt: today.add(const Duration(days: 1))),
    TimeTask(id: 't3', title: 'دفع اشتراك النت', note: '', quadrant: 1, dueAt: today.subtract(const Duration(days: 1))),
    TimeTask(id: 't4', title: 'مراجعة مشروع تخرج فريق AH', note: 'ناصح — البوت والديون', quadrant: 2, dueAt: today.add(const Duration(days: 4))),
    TimeTask(id: 't5', title: 'شراء هدية لمنى', note: '', quadrant: 3),
    TimeTask(id: 't6', title: 'رد على إيميلات الطلاب', note: '', quadrant: 3, isDone: true),
    TimeTask(id: 't7', title: 'حجز صيانة العربية', note: '', quadrant: 2, isDone: true),
  ];
}

List<Obligation> _obligations() {
  final d = DateTime(2026, 1, 1);
  return [
    Obligation(id: 'o_net', title: 'النت', amount: 250, category: 'Utilities', dueDate: d.copyWith(day: 5)),
    Obligation(id: 'o_elec', title: 'الكهربا', amount: 380, category: 'Utilities', dueDate: d.copyWith(day: 10)),
    Obligation(id: 'o_mobile', title: 'باقة فودافون', amount: 200, category: 'Utilities', dueDate: d.copyWith(day: 15)),
    Obligation(id: 'o_water', title: 'المية', amount: 90, category: 'Utilities', dueDate: d.copyWith(day: 20)),
    Obligation(id: 'o_fuel', title: 'بنزين الموتوسيكل', amount: 800, category: 'Transport', dueDate: d, kind: 'budget'),
    Obligation(id: 'o_oil', title: 'زيت الموتوسيكل', amount: 250, category: 'Transport', dueDate: d.copyWith(day: 28)),
    Obligation(id: 'o_allow', title: 'مصروف أخويا', amount: 50, category: 'Family', dueDate: d, kind: 'budget', frequency: 'daily'),
    Obligation(id: 'o_gpt', title: 'ChatGPT Plus', amount: 20, category: 'Subscription', dueDate: d.copyWith(day: 12), currency: 'USD'),
  ];
}
