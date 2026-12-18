import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:go_router/go_router.dart';
import 'firebase_options.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'theme.dart';
import 'screens/main_navigation.dart';
import 'providers/budget_provider.dart';
import 'providers/language_provider.dart';

import 'screens/auth_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/owed_to_me_screen.dart';
import 'screens/money_i_owe_screen.dart';
import 'screens/growth_hub_screen.dart';
import 'screens/ai_advisor_screen.dart';
import 'screens/history_screen.dart';
import 'screens/admin_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/rates_screen.dart';
import 'screens/rate_detail_screen.dart';
import 'models/exchange_rates.dart';

import 'package:universal_html/html.dart' as html;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization error: $e');
  }

  // ROOT FIX: Prevent White Screens by showing a friendly error UI
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: const Color(0xFF0F1B07),
        body: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_fix_high_rounded, color: Color(0xFFC0A040), size: 64),
                const SizedBox(height: 24),
                const Text('Naseh encountered a slight glitch', textAlign: TextAlign.center, 
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 12),
                const Text('The data sync or UI rendering had a minor hiccup. Please refresh the page or return to the dashboard.', 
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, height: 1.5)),
                const SizedBox(height: 32),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC0A040), foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16)),
                  onPressed: () => html.window.location.reload(),
                  child: const Text('Refresh App', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  runApp(
    // Riverpod (new exchange-rates feature) sits alongside the original provider/ChangeNotifier state.
    ProviderScope(
      child: MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _budgetProviderForRouter),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ],
      child: const BudgetAIApp(),
      ),
    ),
  );
  // Remove the HTML loading screen from web/index.html once Flutter has drawn its first frame.
  WidgetsBinding.instance.addPostFrameCallback((_) => html.document.getElementById('boot')?.remove());
}

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _budgetProviderForRouter = BudgetProvider();

const _authRoutes = {'/login', '/register', '/activate'};

final GoRouter _router = GoRouter(
  initialLocation: '/dashboard',
  navigatorKey: _rootNavigatorKey,
  // Use the dedicated auth-only notifier — NOT the full BudgetProvider —
  // so the router never rebuilds on Firestore data updates.
  refreshListenable: _budgetProviderForRouter.authNotifier,
  redirect: (context, state) {
    final budgetProv = Provider.of<BudgetProvider>(context, listen: false);
    final location = state.matchedLocation;
    final isLoggedIn = budgetProv.currentUser != null;

    // Wait for Firebase to restore the session before deciding where to go.
    if (!budgetProv.authReady) {
      return location == '/loading' ? null : '/loading?from=${Uri.encodeComponent(state.uri.toString())}';
    }
    if (location == '/loading') {
      if (!isLoggedIn) return '/login';
      final from = state.uri.queryParameters['from'];
      final safe = from != null && from.startsWith('/') && !from.startsWith('/loading') && !_authRoutes.contains(Uri.parse(from).path);
      return safe ? from : '/dashboard';
    }
    if (!isLoggedIn && !_authRoutes.contains(location)) return '/login';
    if (isLoggedIn && _authRoutes.contains(location)) return '/dashboard';
    return null;
  },
  routes: [
    GoRoute(
      path: '/',
      redirect: (_, __) => '/dashboard',
    ),
    GoRoute(
      path: '/loading',
      builder: (context, state) => const Scaffold(
        backgroundColor: kBgColor,
        body: Center(child: CircularProgressIndicator(color: kPrimaryColor, strokeWidth: 3)),
      ),
    ),
    GoRoute(
      path: '/activate',
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const AuthScreen(mode: AuthMode.activate),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    ),
    GoRoute(
      path: '/login',
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const AuthScreen(mode: AuthMode.login),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    ),
    GoRoute(
      path: '/register',
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const AuthScreen(mode: AuthMode.register),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainNavigationShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/expenses',
              builder: (context, state) => const ExpensesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/owed-to-me',
              builder: (context, state) => const OwedToMeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/money-i-owe',
              builder: (context, state) => const MoneyIOweScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/growth-hub',
              builder: (context, state) => const GrowthHubScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tasks',
              builder: (context, state) => const TasksScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/time-compass',
              redirect: (_, __) => '/tasks',
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/ai-advisor',
              builder: (context, state) => const AIAdvisorScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/billing',
              builder: (context, state) => const HistoryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/admin',
              builder: (context, state) => const AdminScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/rates',
              builder: (context, state) => const RatesScreen(),
              routes: [
                // Data passing: the code travels in the path, the full rate in `extra`.
                GoRoute(
                  path: ':code',
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => RateDetailScreen(
                    code: state.pathParameters['code']!.toUpperCase(),
                    args: state.extra is RateDetailArgs ? state.extra as RateDetailArgs : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);

class BudgetAIApp extends StatelessWidget {
  const BudgetAIApp({super.key});

  @override
  Widget build(BuildContext context) {
    final langProvider = Provider.of<LanguageProvider>(context);
    final base = ThemeData.dark().textTheme;
    final arabicFamily = GoogleFonts.readexPro().fontFamily!;
    final latinFamily = GoogleFonts.manrope().fontFamily!;
    // Fallbacks make Arabic text inside Latin-styled widgets (and vice versa) use the matching font.
    final textTheme = langProvider.locale == 'ar'
        ? GoogleFonts.readexProTextTheme(base).apply(fontFamilyFallback: [latinFamily])
        : GoogleFonts.manropeTextTheme(base).apply(fontFamilyFallback: [arabicFamily]);
    return MaterialApp.router(
      title: 'ناصح | مدير فلوسك الذكي', // Flutter web writes this into the browser tab title
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: kBgColor,
        textTheme: textTheme,
      ),
      locale: langProvider.locale == 'en' ? const Locale('en', 'GB') : const Locale('ar', 'EG'),
      supportedLocales: const [
        Locale('en', 'GB'),
        Locale('ar', 'EG'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: langProvider.locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        );
      },
    );
  }
}
