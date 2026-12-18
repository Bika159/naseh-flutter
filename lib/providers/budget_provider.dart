import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math' as math;
import '../models/models.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/exchange_rate_service.dart';
import '../services/exchange_sync_service.dart';
import '../utils/wallet_transfer.dart';

class BudgetProvider extends ChangeNotifier {
  final FirestoreService _firestoreService = FirestoreService();
  final ExchangeRateService _rateService = ExchangeRateService();
  final ExchangeSyncService _syncService = ExchangeSyncService();
  List<Wallet> _wallets = [];
  List<Wallet> get wallets => _wallets;
  
  Future<void> signOut() async {
    await AuthService.signOut();
    setCurrentUser(null);
  }

  List<Debt> _debts = [];
  List<Debt> get debts => _debts;
  List<TransactionLog> _transactions = [];
  List<TransactionLog> get transactions => _transactions;
  List<GrowthGoal> _growthGoals = [];
  List<GrowthGoal> get growthGoals => _growthGoals;

  AppUser? _currentUser;
  AppUser? get currentUser => _currentUser;

  List<Debt> get debtsOwedToMe => _debts.where((d) => d.type == 'receivable').toList();
  List<Debt> get debtsIOwe => _debts.where((d) => d.type == 'payable').toList();

  double usdToEgpRate = 55.3;
  Map<String, double> rates = {
    'USDT_EGP': 55.3,
    'BTC_USDT': 80000.0,
    'USD_EGP': 55.3,
  };
  bool isUsdPreferred = false;
  bool isSyncing = false;
  /// BTC price (USD) when it moved more than 3% since the previous fetch; null otherwise.
  String? rateAlert;
  bool _ratesFetchedOnce = false;
  bool ratesAreFallback = false;

  /// Fires ONLY when the user logs in or out — used by GoRouter refreshListenable
  /// so the router doesn't rebuild on every Firestore data update.
  final ChangeNotifier authNotifier = _AuthChangeNotifier();
  
  // Persistence & Loading State
  bool _isInitialDataLoading = true;
  bool get isInitialDataLoading => _isInitialDataLoading;
  
  // Privacy Mode State
  bool _isGlobalHide = true;
  bool get isGlobalHide => _isGlobalHide;
  final Set<String> _revealedIds = {};
  String? _privacyPin; // 4-digit PIN stored locally

  bool get hasPinSet => _privacyPin != null && _privacyPin!.isNotEmpty;

  bool shouldHide(String id) {
    if (!_isGlobalHide) return false;
    return !_revealedIds.contains(id);
  }

  /// Called by the UI after PIN is verified — reveals all values.
  void revealGlobal() {
    _isGlobalHide = false;
    _revealedIds.clear();
    notifyListeners();
  }

  /// Hides all values immediately — no PIN needed.
  void hideGlobal() {
    _isGlobalHide = true;
    notifyListeners();
  }

  /// Legacy toggle kept for compatibility (used internally).
  void toggleGlobalPrivacy() {
    _isGlobalHide = !_isGlobalHide;
    if (!_isGlobalHide) _revealedIds.clear();
    notifyListeners();
  }

  bool verifyPin(String input) => _privacyPin == input;

  Future<void> setPrivacyPin(String pin) async {
    _privacyPin = pin;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('privacy_pin', pin);
    notifyListeners();
  }

  Future<void> _loadPrivacyPin() async {
    final prefs = await SharedPreferences.getInstance();
    _privacyPin = prefs.getString('privacy_pin');
  }

  void toggleIndividualPrivacy(String id) {
    if (_revealedIds.contains(id)) {
      _revealedIds.remove(id);
    } else {
      _revealedIds.add(id);
    }
    notifyListeners();
  }
  
  // Timer for real-time updates
  Timer? _refreshTimer;

  double get totalAssets {
    return _wallets.fold(0.0, (sum, item) => sum + getWalletEgpValue(item));
  }

  double get totalAssetsUsd {
    double egpTotal = totalAssets;
    double usdRate = rates['USD_EGP'] ?? 55.3;
    return egpTotal / usdRate;
  }

  double getWalletEgpValue(Wallet item) {
    double totalEgp = 0;

    // 1. If it's a Crypto Platform, we exclusively use multiAssets if present
    if (item.assetType == 'Crypto Platform' && item.multiAssets != null && item.multiAssets!.isNotEmpty) {
      item.multiAssets!.forEach((symbol, amount) {
        totalEgp += _convertToEgp(amount, symbol);
      });
      return totalEgp;
    }

    // 2. For other wallets (Cash, Bank, etc.), sum base balance and multi-assets carefully
    // We only add the base balance if it's not already represented in multiAssets
    bool baseAlreadyInMulti = item.multiAssets?.containsKey(item.currency.toUpperCase()) ?? false;
    
    if (!baseAlreadyInMulti) {
      totalEgp += _convertToEgp(item.balance, item.currency);
    }

    if (item.multiAssets != null && item.multiAssets!.isNotEmpty) {
      item.multiAssets!.forEach((symbol, amount) {
        totalEgp += _convertToEgp(amount, symbol);
      });
    }

    return totalEgp;
  }

  void toggleDisplayCurrency() {
    isUsdPreferred = !isUsdPreferred;
    notifyListeners();
  }

  String formatValue(double amount, {String? sourceCurrency, bool forceEgp = false, bool forceUsd = false}) {
    double value = amount;
    String targetCurr = 'EGP';
    if (forceUsd) {
      targetCurr = 'USD';
    } else if (forceEgp) {
      targetCurr = 'EGP';
    } else {
      targetCurr = isUsdPreferred ? 'USD' : 'EGP';
    }
    
    // Simplest conversion for dashboard
    if (sourceCurrency != null && sourceCurrency.toUpperCase() != targetCurr) {
      if (sourceCurrency.toUpperCase() == 'EGP' && targetCurr == 'USD') {
        value = amount / (rates['USD_EGP'] ?? 55.3);
      } else if (sourceCurrency.toUpperCase() == 'USD' && targetCurr == 'EGP') {
        value = amount * (rates['USD_EGP'] ?? 55.3);
      } else if (sourceCurrency.toUpperCase() == 'SAR' && targetCurr == 'EGP') {
        value = amount * (rates['SAR_EGP'] ?? 14.74);
      }
    } else if (sourceCurrency == null) {
       if (targetCurr == 'USD') {
         value = amount / (rates['USD_EGP'] ?? 55.3);
       }
    }

    return '${value.toStringAsFixed(targetCurr == 'USD' ? 2 : 0)} $targetCurr';
  }

  double get foreignAssetsTotal {
    return _wallets.fold(0.0, (sum, item) {
       bool isForeign = item.currency.toUpperCase() != 'EGP' || item.assetType == 'Crypto Platform';
       if (!isForeign) return sum;
       return sum + getWalletEgpValue(item);
    });
  }

  double get totalCryptoUsd {
    return _wallets.where((w) => w.assetType == 'Crypto Platform').fold(0.0, (sum, item) {
       if (item.multiAssets != null && item.multiAssets!.isNotEmpty) {
         double walletUsd = 0;
         item.multiAssets!.forEach((symbol, amount) {
           final sym = symbol.toUpperCase();
           if (sym == 'BTC') {
             walletUsd += (amount * (rates['BTC_USDT'] ?? 0));
           } else if (sym == 'USDT' || sym == 'USD') {
             walletUsd += amount;
           } else {
             // Generic price check
             final rateKey = '${sym}_USDT';
             if (rates.containsKey(rateKey)) {
               walletUsd += amount * rates[rateKey]!;
             }
           }
         });
         return sum + walletUsd;
       }
       
       // Fallback for flat balance wallets
       double balance = item.balance;
       String curr = item.currency.toUpperCase();
       if (curr == 'USDT' || curr == 'USD') return sum + balance;
       if (curr == 'BTC') return sum + (balance * (rates['BTC_USDT'] ?? 0));
       return sum;
    });
  }

  /// Equivalent of Crypto Portfolio in EGP based on live rates
  double get totalCryptoEgp {
    return _wallets
        .where((w) => w.assetType == 'Crypto Platform')
        .fold(0.0, (sum, item) => sum + getWalletEgpValue(item));
  }

  bool get isDebtRatioHealthy => debtRatio < 30;

  double get activeReceivables => debtsOwedToMe.where((d) => !d.isPaid).fold(0.0, (sum, item) => sum + item.amount);
  double get activePayables => debtsIOwe.where((d) => !d.isPaid).fold(0.0, (sum, item) => sum + item.amount);
  double get netWorth => (totalAssets + activeReceivables) - activePayables;

  double get debtRatio {
    double payables = activePayables;
    double assetsAndReceivables = totalAssets + activeReceivables;
    if (assetsAndReceivables <= 0) return 0.0;
    return (payables / assetsAndReceivables) * 100;
  }

  /// Groups active (unpaid) debts by person name for the given type.
  /// Returns Map<personName, List<Debt>> sorted by person name.
  Map<String, List<Debt>> debtsByPerson(String type) {
    final list = _debts.where((d) => d.type == type && !d.isPaid).toList();
    final Map<String, List<Debt>> grouped = {};
    for (final debt in list) {
      grouped.putIfAbsent(debt.person, () => []).add(debt);
    }
    // Sort each person's records newest-first
    for (final key in grouped.keys) {
      grouped[key]!.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return Map.fromEntries(
      grouped.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
  }

  /// Groups SETTLED debts by person for the given type, newest settlement first —
  /// the hidden "history" list under each debts screen.
  Map<String, List<Debt>> settledDebtsByPerson(String type) {
    final Map<String, List<Debt>> grouped = {};
    for (final d in _debts.where((d) => d.type == type && d.isPaid)) {
      grouped.putIfAbsent(d.person, () => []).add(d);
    }
    DateTime last(List<Debt> l) =>
        l.map((d) => settledAt(d) ?? d.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
    final entries = grouped.entries.toList()..sort((a, b) => last(b.value).compareTo(last(a.value)));
    return Map.fromEntries(entries);
  }

  /// When a paid debt was settled: its own paidAt, else the matching 'Repay Debt' log entry
  /// (same person, same amount, on/after the record was created). Null when unknown.
  DateTime? settledAt(Debt d) {
    if (!d.isPaid) return null;
    if (d.paidAt != null) return d.paidAt;
    TransactionLog? best;
    for (final t in _transactions) {
      if (t.action != 'Repay Debt' || t.personName != d.person || t.entityName.endsWith('(partial)')) continue;
      if ((t.amount - d.amount).abs() > 0.01) continue;
      if (t.timestamp.isBefore(d.createdAt.subtract(const Duration(minutes: 1)))) continue;
      if (best == null || t.timestamp.isBefore(best.timestamp)) best = t;
    }
    return best?.timestamp;
  }

  /// The wallet a paid debt was settled through, from the 'Repay Debt' log (if found).
  String? settledVia(Debt d) {
    if (!d.isPaid) return null;
    final when = settledAt(d);
    for (final t in _transactions) {
      if (t.action != 'Repay Debt' || t.personName != d.person || t.entityName.endsWith('(partial)')) continue;
      if ((t.amount - d.amount).abs() > 0.01) continue;
      if (when != null && t.timestamp.difference(when).inMinutes.abs() > 5) continue;
      return t.walletSource;
    }
    return null;
  }

  /// Every debt record (open and settled, both directions) with this person.
  List<Debt> allDebtsWith(String person) => _debts.where((d) => d.person == person).toList();

  /// Returns unique person names that already exist in the debt records of given type.
  List<String> existingPersonNames(String type) {
    return _debts
        .where((d) => d.type == type)
        .map((d) => d.person)
        .toSet()
        .toList()
      ..sort();
  }

  /// Deletes all debt records associated with a specific person and type from Firestore.
  Future<void> deletePersonRecords(String name, String type) async {
    try {
      final targets = _debts.where((d) => d.person == name && d.type == type && d.id != null).toList();
      for (var d in targets) {
        await _firestoreService.deleteDebt(d.id!);
      }
      // Local list will update via Firestore stream listener
    } catch (e) {
      debugPrint('Error deleting person records: $e');
    }
  }

  BudgetProvider() {
    _fetchExchangeRates();
    _startAutoRefresh();
    _loadPrivacyPin();       // Load saved PIN from SharedPreferences
    _clearLegacyLocalSession();
    AuthService.authChanges().listen(_onAuthChanged);
  }

  /// True once Firebase has told us whether someone is signed in (used to avoid a login-page flash).
  bool _authReady = false;
  bool get authReady => _authReady;

  bool get isAdmin => (_currentUser?.email ?? '').toLowerCase() == kAdminEmail;

  /// Demo mode (screen recordings, presentations): in-memory data, Firebase auth ignored, nothing is written.
  bool _demo = false;
  void seedDemo({
    required AppUser user,
    required List<Wallet> wallets,
    List<Expense> expenses = const [],
    List<Debt> debts = const [],
    List<TransactionLog> transactions = const [],
    List<GrowthGoal> goals = const [],
    List<TimeTask> tasks = const [],
    List<Obligation> obligations = const [],
  }) {
    _demo = true;
    _obligations = obligations;
    _authReady = true;
    _currentUser = user;
    _wallets = wallets;
    _expenses = expenses;
    _debts = debts;
    _transactions = transactions;
    _growthGoals = goals;
    _timeTasks = tasks;
    _isInitialDataLoading = false;
    notifyListeners();
  }

  Future<void> _onAuthChanged(User? user) async {
    if (_demo) return;
    if (user == null || !user.emailVerified) {
      if (_currentUser != null) setCurrentUser(null);
    } else if (_currentUser == null || _currentUser!.email.toLowerCase() != user.email?.toLowerCase()) {
      await _loadProfile(user);
    }
    if (!_authReady) {
      _authReady = true;
      (authNotifier as _AuthChangeNotifier).fire();
    }
  }

  /// Call after sign-in or after the user confirms their email. Returns false if not verified yet.
  Future<bool> completeLogin() async {
    final user = AuthService.currentUser;
    if (user == null) return false;
    if (!await AuthService.refreshVerified()) return false;
    await _loadProfile(AuthService.currentUser!);
    return _currentUser != null;
  }

  Future<void> _loadProfile(User user) async {
    final email = user.email!;
    var profile = await _firestoreService.getOwnUser(email);
    if (profile == null) {
      profile = AppUser(
        uid: AuthService.normalize(email),
        name: user.displayName ?? email.split('@').first,
        email: AuthService.normalize(email),
        governorate: 'Cairo',
      );
      await _firestoreService.saveUser(profile);
    }
    setCurrentUser(profile);
  }

  /// Older versions kept the whole session (and an encrypted password) in browser storage.
  Future<void> _clearLegacyLocalSession() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in const ['persistent_user_session', 'saved_password']) {
      await prefs.remove(key);
    }
  }

  Future<void> debugPrintStats() async {
    final prefs = await SharedPreferences.getInstance();
    debugPrint('--- DEBUG DATA TRACE ---');
    debugPrint('Active User UID: ${_currentUser?.uid}');
    debugPrint('SharedPreferences Keys: ${prefs.getKeys()}');
    for (String key in prefs.getKeys()) {
      debugPrint('Storage [$key]: ${prefs.get(key)}');
    }
    debugPrint('Current Wallets Count: ${_wallets.length}');
    debugPrint('Current Rates: $rates');
    debugPrint('------------------------');
  }

  void setCurrentUser(AppUser? user) {
    _currentUser = user;
    dailyBudgetLimit = user?.dailyBudgetLimit ?? 500.0;
    if (user != null) {
      _initStreams();
    } else {
      _clearData();
    }
    notifyListeners();
    (authNotifier as _AuthChangeNotifier).fire(); // notify router of auth change only
  }

  /// One-time recovery: Find all records in Firestore with userId == null
  /// and link them to the current user. This fixes the "Empty Screens" issue
  /// caused by the new per-user isolation logic for old data.
  Future<void> performDataRecovery() async {
    if (_currentUser == null) return;
    final uid = _currentUser!.uid;

    debugPrint('🚀 Recovery Started for UID: $uid');

    try {
      // 1. Wallets
      final wallets = await _firestoreService.getAllWalletsAdmin().first;
      for (var w in wallets) {
        if (w.userId == null && w.id != null) {
          final updated = Wallet(
            id: w.id, name: w.name, icon: w.icon, assetType: w.assetType, balance: w.balance, 
            currency: w.currency, accountNumber: w.accountNumber, isSynced: w.isSynced, 
            lastSynced: w.lastSynced, encryptedApiKey: w.encryptedApiKey, 
            encryptedSecretKey: w.encryptedSecretKey, multiAssets: w.multiAssets, 
            logoUrl: w.logoUrl, userId: uid
          );
          await _firestoreService.updateWallet(updated);
        }
      }

      // 2. Debts
      final debts = await _firestoreService.getAllDebtsAdmin().first;
      for (var d in debts) {
        if (d.userId == null && d.id != null) {
          final updated = Debt(
            id: d.id, person: d.person, amount: d.amount, dueDate: d.dueDate, dueTime: d.dueTime,
            isPaid: d.isPaid, type: d.type, note: d.note, createdAt: d.createdAt, userId: uid
          );
          await _firestoreService.updateDebt(updated);
        }
      }

      // 3. Transactions
      final txs = await _firestoreService.getAllTransactionsAdmin().first;
      for (var tx in txs) {
        if (tx.userId == null && tx.id != null) {
          await _firestoreService.updateTransactionUserId(tx.id!, uid);
        }
      }

      // 4. Expenses
      final expenses = await _firestoreService.getAllExpensesAdmin().first;
      for (var e in expenses) {
        if (e.userId == null && e.id != null) {
          await _firestoreService.updateExpenseUserId(e.id!, uid);
        }
      }

      // 5. Obligations
      final obligations = await _firestoreService.getAllObligationsAdmin().first;
      for (var o in obligations) {
        if (o.userId == null && o.id != null) {
          final updated = Obligation(
            id: o.id, title: o.title, amount: o.amount, category: o.category, 
            isPaid: o.isPaid, dueDate: o.dueDate, lastPaidAt: o.lastPaidAt, userId: uid, note: o.note,
          );
          await _firestoreService.updateObligation(updated);
        }
      }

      // 6. Growth Goals
      final goals = await _firestoreService.getAllGrowthGoalsAdmin().first;
      for (var g in goals) {
        if (g.userId == null && g.id != null) {
          final updated = GrowthGoal(
            id: g.id, title: g.title, type: g.type, priorityQuadrant: g.priorityQuadrant, 
            roiTag: g.roiTag, targetAmount: g.targetAmount, currentAmount: g.currentAmount, 
            orderIndex: g.orderIndex, createdAt: g.createdAt, userId: uid
          );
          await _firestoreService.updateGrowthGoal(updated);
        }
      }

      debugPrint('✅ Recovery Completed Successfully');
    } catch (e) {
      debugPrint('❌ Recovery Error: $e');
    }
  }

  void _clearData() {
    _cancelStreams();
    _wallets = [];
    _debts = [];
    _transactions = [];
    _growthGoals = [];
    _expenses = [];
    _obligations = [];
    _contacts = [];
    _timeTasks = [];
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    // Refresh every 30 seconds for near-real-time prices
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _fetchExchangeRates();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _cancelStreams();
    super.dispose();
  }

  Future<void> _fetchExchangeRates() async {
    final newRates = await _rateService.fetchLiveRates();
    
    // Check volatility alert (example: BTC moves > 3%)
    // Only compare against rates that came from a real fetch, not the startup defaults.
    if (_ratesFetchedOnce && rates['BTC_USDT'] != null && !_rateService.lastWasFallback) {
      double oldBtc = rates['BTC_USDT']!;
      double newBtc = newRates['BTC_USDT']!;
      double diff = ((newBtc - oldBtc) / oldBtc).abs();
      rateAlert = diff > 0.03 ? newBtc.toStringAsFixed(0) : null;
    }
    _ratesFetchedOnce = true;

    ratesAreFallback = _rateService.lastWasFallback;

    rates = newRates;
    usdToEgpRate = rates['USD_EGP'] ?? 55.3;
    notifyListeners();
  }

  Future<void> syncExchangeWallet(Wallet wallet) async {
    isSyncing = true;
    notifyListeners();

    try {
      Map<String, dynamic>? syncResult;
      if (wallet.name.toLowerCase().contains('binance')) {
        syncResult = await _syncService.fetchBinanceBalance(wallet);
      } else if (wallet.name.toLowerCase().contains('bybit')) {
        syncResult = await _syncService.fetchBybitBalance(wallet);
      }

      if (syncResult != null) {
        final double newBalance = syncResult['total'];
        final Map<String, double>? newAssets = syncResult['assets'] != null 
            ? Map<String, double>.from(syncResult['assets']) 
            : null;

        final updatedWallet = Wallet(
          id: wallet.id,
          name: wallet.name,
          icon: wallet.icon,
          assetType: wallet.assetType,
          balance: newBalance,
          currency: wallet.currency,
          accountNumber: wallet.accountNumber,
          isSynced: true,
          lastSynced: DateTime.now(),
          encryptedApiKey: wallet.encryptedApiKey,
          encryptedSecretKey: wallet.encryptedSecretKey,
          multiAssets: newAssets ?? wallet.multiAssets,
          userId: _currentUser?.uid,
        );
        await _firestoreService.updateWallet(updatedWallet);
      } else {
        print('Sync failed for ${wallet.name}. Check terminal for details.');
      }
    } catch (e) {
      debugPrint('General Sync Error: $e');
      if (e.toString().contains('Failed to fetch')) {
        print('🛑 ALERT: Browser detected. CORS blocks direct API calls. Use Windows Desktop target.');
      }
    }

    isSyncing = false;
    notifyListeners();
  }

  final List<StreamSubscription> _subscriptions = [];

  void _cancelStreams() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
  }

  void _initStreams() {
    _cancelStreams();
    if (_currentUser == null) return;
    final uid = _currentUser!.uid;
    _isInitialDataLoading = true;

    _subscriptions.add(_firestoreService.getWallets(uid).listen((walletsData) {
      _wallets = walletsData;
      _isInitialDataLoading = false; // Data arrived!
      notifyListeners();
    }, onError: (e) {
       debugPrint('GET_WALLETS_ERROR: $e');
       _isInitialDataLoading = false;
       notifyListeners();
    }));

    _subscriptions.add(_firestoreService.getDebts(uid).listen((debtsData) {
      debtsData.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _debts = debtsData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_DEBTS_ERROR: $e')));

    _subscriptions.add(_firestoreService.getTransactions(uid).listen((txData) {
      txData.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _transactions = txData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_TX_ERROR: $e')));

    _subscriptions.add(_firestoreService.getExpenses(uid).listen((expData) {
      expData.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _expenses = expData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_EXP_ERROR: $e')));

    _subscriptions.add(_firestoreService.getObligations(uid).listen((obData) {
      obData.sort((a, b) => a.dueDate.compareTo(b.dueDate));
      _obligations = obData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_OB_ERROR: $e')));

    _subscriptions.add(_firestoreService.getContacts(uid).listen((data) {
      _contacts = data;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_CONTACTS_ERROR: $e')));

    _subscriptions.add(_firestoreService.getGrowthGoals(uid).listen((goalsData) {
      goalsData.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _growthGoals = goalsData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_GOALS_ERROR: $e')));

    _subscriptions.add(_firestoreService.getTimeTasks(uid).listen((tasksData) {
      tasksData.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _timeTasks = tasksData;
      notifyListeners();
    }, onError: (e) => debugPrint('GET_TIME_ERROR: $e')));
  }

  List<Expense> _expenses = [];
  List<Expense> get expenses => _expenses;
  List<Obligation> _obligations = [];
  List<Obligation> get obligations => _obligations;

  // ── People ─────────────────────────────────────────────────────────────────
  // Names are matched loosely (case, أ/ا, ة/ه, ى/ي, extra spaces), and a contact's aliases resolve to its main name.
  List<Contact> _contacts = [];
  List<Contact> get contacts => _contacts;

  static String normName(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');

  Contact? contactFor(String name) {
    final k = normName(name);
    for (final c in _contacts) {
      if (normName(c.name) == k || c.aliases.any((a) => normName(a) == k)) return c;
    }
    return null;
  }

  /// The main name for [name]: a contact's name if it's one of its aliases, else an existing spelling of it, else as typed.
  String resolvePerson(String name) {
    final c = contactFor(name);
    if (c != null) return c.name;
    final k = normName(name);
    for (final n in knownPeople) {
      if (normName(n) == k) return n;
    }
    return name.trim();
  }

  /// Everyone the user has dealt with (debts, payments, contacts), by main name.
  List<String> get knownPeople {
    final out = <String, String>{};
    void add(String? n) {
      if (n == null || n.trim().isEmpty) return;
      final main = contactFor(n)?.name ?? n.trim();
      out.putIfAbsent(normName(main), () => main);
    }
    for (final c in _contacts) {
      add(c.name);
    }
    for (final d in _debts) {
      add(d.person);
    }
    for (final t in _transactions) {
      add(t.personName);
    }
    return out.values.toList()..sort();
  }

  List<String> aliasesOf(String name) => contactFor(name)?.aliases ?? const [];

  /// People whose name or alias contains [query] — for suggestions while typing a name.
  List<String> suggestPeople(String query, {int limit = 5}) {
    final q = normName(query);
    if (q.length < 2) return const [];
    return knownPeople
        .where((n) => normName(n).contains(q) || aliasesOf(n).any((a) => normName(a).contains(q)))
        .take(limit)
        .toList();
  }

  /// Records that [alias] is another name of [main]: debts saved under the alias move to [main], and if the alias
  /// was itself a contact its other names come along.
  Future<void> linkPersonName(String main, String alias) async {
    main = resolvePerson(main);
    alias = alias.trim();
    if (alias.isEmpty || normName(alias) == normName(main)) return;
    final existing = contactFor(main);
    final merged = _contacts.where((c) => c.id != existing?.id && (normName(c.name) == normName(alias) || c.aliases.any((a) => normName(a) == normName(alias)))).toList();
    final aliases = <String>{...?existing?.aliases, alias, for (final c in merged) ...[c.name, ...c.aliases]}
        .where((a) => normName(a) != normName(main))
        .toList();
    final contact = Contact(id: existing?.id, name: main, aliases: aliases, userId: _currentUser?.uid);
    final mergedNames = {normName(alias), for (final c in merged) ...[normName(c.name), ...c.aliases.map(normName)]};
    final renameIds = _debts.where((d) => d.id != null && mergedNames.contains(normName(d.person))).map((d) => d.id!).toList();
    if (_demo) {
      _contacts = [..._contacts.where((c) => c.id != existing?.id && !merged.contains(c)), contact..id ??= 'local_${_contacts.length}'];
      for (final d in _debts) {
        if (renameIds.contains(d.id)) d.person = main;
      }
      notifyListeners();
      return;
    }
    await _firestoreService.mergeContact(contact, renameDebtIds: renameIds, deleteContactIds: merged.map((c) => c.id!).toList());
  }

  Future<void> removePersonAlias(String main, String alias) async {
    final c = contactFor(main);
    if (c == null) return;
    final updated = Contact(id: c.id, name: c.name, aliases: c.aliases.where((a) => normName(a) != normName(alias)).toList(), userId: c.userId);
    if (_demo) {
      _contacts = [for (final x in _contacts) x.id == c.id ? updated : x];
      notifyListeners();
      return;
    }
    await _firestoreService.mergeContact(updated);
  }

  List<TimeTask> _timeTasks = [];
  List<TimeTask> get timeTasks => _timeTasks;

  List<TimeTask> tasksByQuadrant(int quadrant) {
    return _timeTasks.where((t) => t.quadrant == quadrant).toList();
  }

  final Map<String, Map<String, dynamic>> savedBillsCatalog = {
     'Internet': {'amount': 500.0, 'category': 'Utilities', 'icon': Icons.wifi},
     'Gym': {'amount': 800.0, 'category': 'Shopping', 'icon': Icons.fitness_center},
     'Rent': {'amount': 10000.0, 'category': 'Rent', 'icon': Icons.home},
     'Electric': {'amount': 300.0, 'category': 'Utilities', 'icon': Icons.flash_on},
     'Mobile': {'amount': 200.0, 'category': 'Utilities', 'icon': Icons.phone_android},
     'Netflix': {'amount': 350.0, 'category': 'Subscription', 'icon': Icons.subscriptions},
  };

  double dailyBudgetLimit = 500.0;

  double get totalSpentToday {
    final now = DateTime.now();
    return _expenses
        .where((e) => e.timestamp.year == now.year && e.timestamp.month == now.month && e.timestamp.day == now.day && !e.isRefunded && e.type == 'daily')
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  Map<String, double> get categorySpendingToday {
    final now = DateTime.now();
    final today = _expenses.where((e) => e.timestamp.year == now.year && e.timestamp.month == now.month && e.timestamp.day == now.day && !e.isRefunded && e.type == 'daily');
    Map<String, double> map = {};
    for (var e in today) {
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  Future<void> addExpense(Expense expense, {String currency = 'EGP', String? loanToPerson}) async {
    final wallet = _wallets.firstWhere((w) => w.id == expense.walletId);
    double egpAmount = expense.amount; 

    if (currency != 'EGP') {
      egpAmount = _convertToEgp(expense.amount, currency);
    }

    // Lending sends money to a person, so InstaPay / Vodafone Cash charge their transfer fee.
    final fee = expense.type == 'loan' && currency == 'EGP' ? TransferFees.feeFor(wallet, egpAmount) : 0.0;
    final error = await _deductFromWallet(wallet, egpAmount + fee, specificAsset: currency);
    if (error != null) throw Exception(error);
    if (fee > 0) await _recordFeeExpense(wallet, fee, 'Loan to ${loanToPerson ?? ''}'.trim());

    final finalExpense = Expense(
      description: expense.description,
      amount: egpAmount, 
      originalAmount: expense.originalAmount ?? expense.amount,
      originalCurrency: currency,
      walletId: expense.walletId,
      walletName: wallet.name,
      category: expense.category,
      timestamp: DateTime.now(),
      sourceIcon: wallet.icon,
      userId: _currentUser?.uid,
      type: expense.type,
      note: expense.note,
      obligationId: expense.obligationId,
    );

    await _firestoreService.addExpense(finalExpense);

    // Link to Debt if it's a loan
    if (expense.type == 'loan' && loanToPerson != null) {
      await addDebt(Debt(
        person: loanToPerson,
        amount: egpAmount,
        dueDate: 'Flexible',
        type: 'receivable',
        note: 'Loan: ${expense.description}',
        userId: _currentUser?.uid,
      ));
    }

    await _firestoreService.logTransaction(
      _currentUser?.uid ?? '',
      switch (expense.type) { 'loan' => 'Lent Money', 'investment' => 'Investment Purchase', 'work' => 'Work Expense', 'obligation' => 'Monthly Obligation', _ => 'Daily Expense' },
      'Spent ${expense.amount.toStringAsFixed(2)} $currency on ${expense.category}',
      egpAmount,
      walletSource: wallet.name,
      note: [expense.description, if ((expense.note ?? '').isNotEmpty) expense.note!].where((s) => s.isNotEmpty).join(' — '),
      personName: loanToPerson == null ? '' : resolvePerson(loanToPerson),
    );
  }

  double _convertToEgp(double amount, String currency) {
    if (currency == 'USD') return amount * (rates['USD_EGP'] ?? 55.3);
    if (currency == 'USDT') return amount * (rates['USDT_EGP'] ?? 55.3);
    if (currency == 'SAR') return amount * (rates['SAR_EGP'] ?? 14.74);
    if (currency == 'BTC') return amount * (rates['BTC_USDT'] ?? 80000.0) * (rates['USDT_EGP'] ?? 55.3);
    return amount;
  }

  /// Converts between any two supported currencies via EGP using the live rates.
  double convertCurrency(double amount, String from, String to) {
    if (from == to) return amount;
    final egp = _convertToEgp(amount, from);
    return to == 'EGP' ? egp : egp / _convertToEgp(1, to);
  }

  Future<void> refundExpense(Expense expense) async {
    if (expense.isRefunded) return;
    
    try {
      final wallet = _wallets.firstWhere((w) => w.id == expense.walletId);
      
      // Reverse deduction
      if (wallet.assetType == 'Crypto Platform' && wallet.multiAssets != null && expense.originalCurrency != 'EGP') {
         final assets = Map<String, double>.from(wallet.multiAssets!);
         assets[expense.originalCurrency!] = (assets[expense.originalCurrency!] ?? 0) + (expense.originalAmount ?? 0);
         
         await _firestoreService.updateWallet(Wallet(
            id: wallet.id, name: wallet.name, icon: wallet.icon, assetType: wallet.assetType,
            balance: wallet.balance, currency: wallet.currency, multiAssets: assets,
         ));
      } else {
         // expense.amount is in EGP; a wallet kept in another currency gets it back in that currency.
         final walletCur = wallet.currency.toUpperCase();
         wallet.balance += walletCur == 'EGP' ? expense.amount : expense.amount / _convertToEgp(1, walletCur);
         await _firestoreService.updateWallet(wallet);
      }

      // Mark as refunded in Firestore
      await _firestoreService.updateExpenseRefundStatus(expense.id!, true);
      
      await _firestoreService.logTransaction(
        _currentUser?.uid ?? '',
        'Refund',
        'Refunded ${expense.originalAmount?.toStringAsFixed(2) ?? expense.amount} ${expense.originalCurrency ?? 'EGP'} to ${wallet.name}',
        expense.amount,
        walletSource: wallet.name,
        note: 'Refund for ${expense.description}',
      );
    } catch (e) {
      debugPrint('Refund error: $e');
    }
  }

  Future<void> addObligation(Obligation obligation) async {
    await _firestoreService.addObligation(obligation.copyWith(userId: _currentUser?.uid));
  }

  Future<void> updateObligation(Obligation obligation) async {
    final updated = obligation.copyWith(userId: _currentUser?.uid);
    final i = _obligations.indexWhere((o) => o.id == updated.id);
    if (i != -1) {
      _obligations[i] = updated;
      notifyListeners();
    }
    if (_demo) return;
    await _firestoreService.updateObligation(updated);
  }

  /// Marks [month] as already paid outside the app ('paid'), not due ('skip'), or clears the mark (null).
  Future<void> setObligationMark(Obligation o, DateTime month, String? mark) => updateObligation(o.withMark(month, mark));

  /// How much went toward each commitment in [month]: its non-refunded payment expenses.
  /// Bills paid before payments were recorded as expenses count in full for the month they were paid.
  // Before payments were linked to commitments, paying one only stamped lastPaidAt.
  static final _linkedPaymentsSince = DateTime(2026, 10, 27);

  /// Amounts are in each commitment's own currency; a month marked 'paid' counts in full.
  Map<String, double> obligationPaidIn(DateTime month) {
    final byId = {for (final o in _obligations) if (o.id != null) o.id!: o};
    final paid = <String, double>{};
    final hasPayments = <String>{};
    for (final e in _expenses) {
      if (e.obligationId == null || e.isRefunded) continue;
      if (e.timestamp.year != month.year || e.timestamp.month != month.month) continue;
      final cur = byId[e.obligationId]?.currency ?? 'EGP';
      final orig = (e.originalCurrency ?? 'EGP').toUpperCase();
      final sameMoney = orig == cur || ({orig, cur}.difference({'USD', 'USDT'}).isEmpty);
      final v = cur == 'EGP' ? e.amount : sameMoney ? (e.originalAmount ?? e.amount) : convertCurrency(e.amount, 'EGP', cur);
      paid[e.obligationId!] = (paid[e.obligationId!] ?? 0) + v;
      hasPayments.add(e.obligationId!);
    }
    for (final o in _obligations) {
      if (o.id == null) continue;
      final at = o.lastPaidAt;
      final legacyPaid = !hasPayments.contains(o.id) && at != null && at.isBefore(_linkedPaymentsSince) && at.year == month.year && at.month == month.month && o.markIn(month) == null;
      if (o.markIn(month) == 'paid' || legacyPaid) paid[o.id!] = math.max(paid[o.id!] ?? 0, o.monthlyAmount(month));
    }
    return paid;
  }

  /// What one unit of [currency] is worth in EGP right now.
  double egpRate(String currency) => _convertToEgp(1, currency);

  /// Pays toward a commitment from a wallet. It's recorded as an expense of type 'obligation' (so it shows in
  /// spending reports but not in the daily limit) and refunding that expense takes it back off the progress.
  /// [overrideAmount] is in the commitment's currency.
  Future<String?> payObligation(Obligation obligation, String walletId, {double? overrideAmount}) async {
    final wallet = _wallets.where((w) => w.id == walletId).firstOrNull;
    if (wallet == null) return 'auth_error_generic';
    final amount = overrideAmount ?? obligation.amount;
    // A dollar bill paid from a platform that holds USDT comes out of the USDT.
    var currency = obligation.currency;
    if (currency == 'USD' && wallet.assetType == 'Crypto Platform' && !(wallet.multiAssets ?? {}).containsKey('USD')) currency = 'USDT';
    try {
      await addExpense(currency: currency, Expense(
        description: obligation.title,
        amount: amount,
        walletId: walletId,
        walletName: wallet.name,
        category: obligation.category,
        timestamp: DateTime.now(),
        type: 'obligation',
        note: obligation.title,
        obligationId: obligation.id,
      ));
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      return msg.startsWith('error_') ? msg : 'auth_error_generic';
    }
    if (!_demo) await _firestoreService.updateObligation(obligation.copyWith(isPaid: true, lastPaidAt: DateTime.now(), userId: _currentUser?.uid));
    return null;
  }

  Future<void> deleteObligation(String id) async {
    await _firestoreService.deleteObligation(id);
  }

  Future<void> setDailyLimit(double limit) async {
    dailyBudgetLimit = limit;
    notifyListeners();
    final uid = _currentUser?.uid;
    if (uid != null) await _firestoreService.updateUserSettings(uid, {'dailyBudgetLimit': limit});
  }

  /// Settle a single debt record. Returns null on success, or a localization key on failure.
  Future<String?> repayDebtRecord(
    Debt debt, {
    String? targetWalletId,
    required bool isReceivable,
  }) async {
    return await repayMultipleDebts([debt], targetWalletId: targetWalletId, isReceivable: isReceivable);
  }

  Future<String?> repayMultipleDebts(
    List<Debt> debts, {
    String? targetWalletId,
    required bool isReceivable,
  }) async {
    if (debts.isEmpty) return null;
    final totalAmount = debts.fold(0.0, (sum, d) => sum + d.amount);
    
    String usedWalletName = 'نقدي';
    if (targetWalletId != null) {
      Wallet wallet;
      try {
        wallet = _wallets.firstWhere((w) => w.id == targetWalletId);
      } catch (_) {
        return 'error_wallet_not_found';
      }
      usedWalletName = wallet.name;

      if (!isReceivable) {
        final fee = TransferFees.feeFor(wallet, totalAmount);
        final error = await _deductFromWallet(wallet, totalAmount + fee);
        if (error != null) return error;
        if (fee > 0) await _recordFeeExpense(wallet, fee, 'Debt payment to ${debts.first.person}');
      } else {
        wallet.balance += totalAmount;
        if (wallet.multiAssets != null) {
           final map = Map<String, double>.from(wallet.multiAssets!);
           final curr = wallet.currency.toUpperCase();
           final targetAsset = map.containsKey(curr) ? curr : 'USDT';
           
           double amountToAdd = totalAmount;
           if (targetAsset == 'USDT' || targetAsset == 'USD') {
             amountToAdd = totalAmount / (rates['USD_EGP'] ?? 55.3);
           } else if (targetAsset == 'SAR') {
             amountToAdd = totalAmount / (rates['SAR_EGP'] ?? 14.74);
           } else if (targetAsset == 'BTC') {
             amountToAdd = totalAmount / ((rates['BTC_USDT'] ?? 80000.0) * (rates['USDT_EGP'] ?? 55.3));
           }
           
           map[targetAsset] = (map[targetAsset] ?? 0.0) + amountToAdd;
           await _firestoreService.updateWallet(Wallet(
             id: wallet.id, name: wallet.name, icon: wallet.icon, assetType: wallet.assetType,
             balance: wallet.balance, currency: wallet.currency, multiAssets: map,
             userId: _currentUser?.uid,
           ));
        } else {
           await _firestoreService.updateWallet(wallet);
        }
      }
    }

    for (var debt in debts) {
      if (debt.id == null) continue;
      await _firestoreService.updateDebtPaidStatus(debt.id!, true);
      await _firestoreService.logTransaction(
        _currentUser?.uid ?? '',
        'Repay Debt',
        '${isReceivable ? "Received" : "Paid"} ${debt.amount.toStringAsFixed(2)} EGP',
        debt.amount,
        walletSource: usedWalletName,
        personName: debt.person,
        note: debt.note ?? '',
      );
    }

    // Optimistic local update so UI refreshes immediately without waiting for Firestore stream
    for (var debt in debts) {
      final idx = _debts.indexWhere((d) => d.id == debt.id);
      if (idx != -1) {
        _debts[idx].isPaid = true;
        _debts[idx].paidAt = DateTime.now();
      }
    }
    notifyListeners();

    return null;
  }

  Future<void> _recordFeeExpense(Wallet wallet, double fee, String purpose) {
    return _firestoreService.addExpense(_feeExpense(wallet, fee, purpose));
  }

  Expense _feeExpense(Wallet wallet, double fee, String purpose) => Expense(
        description: 'رسوم تحويل ${TransferFees.provider(wallet) ?? ''}'.trim(),
        amount: fee,
        originalAmount: fee,
        originalCurrency: 'EGP',
        walletId: wallet.id!,
        walletName: wallet.name,
        category: 'Other',
        timestamp: DateTime.now(),
        sourceIcon: wallet.icon,
        userId: _currentUser?.uid,
        type: 'fee', // not personal spending, so it stays out of the daily limit
        note: purpose,
      );

  /// Moves money between two of the user's wallets, possibly across currencies
  /// (e.g. 3,000 EGP out of InstaPay arriving as 52.47 USDT on a Bybit card).
  /// [fee] is in EGP and only charged when sending EGP; it is recorded as an expense.
  /// Returns null on success, or a translation key on failure.
  Future<String?> transferBetweenWallets({
    required Wallet from,
    required String fromCurrency,
    required double amount,
    required Wallet to,
    required String toCurrency,
    required double received,
    double fee = 0,
    String note = '',
  }) async {
    if (from.id == null || to.id == null) return 'error_wallet_not_found';
    if (from.id == to.id) return 'transfer_same_wallet';
    if (amount <= 0 || received <= 0) return 'transfer_invalid_amount';
    final appliedFee = fromCurrency == 'EGP' ? fee : 0.0;
    final available = WalletAssets.holdings(from)[fromCurrency] ?? 0;
    if (available + 1e-9 < amount + appliedFee) return 'error_low_balance';

    await _firestoreService.transferBetweenWallets(
      fromId: from.id!,
      fromField: WalletAssets.field(from, fromCurrency),
      debit: amount + appliedFee,
      toId: to.id!,
      toField: WalletAssets.field(to, toCurrency),
      credit: received,
      feeExpense: appliedFee > 0 ? _feeExpense(from, appliedFee, 'Transfer to ${to.name}') : null,
    );
    String num(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
    await _firestoreService.logTransaction(
      _currentUser?.uid ?? '',
      'Transfer',
      'Moved ${num(amount)} $fromCurrency from ${from.name} to ${to.name}',
      _convertToEgp(amount, fromCurrency),
      walletSource: from.name,
      note: [
        if (note.trim().isNotEmpty) note.trim(),
        if (toCurrency != fromCurrency || received != amount) 'Received ${num(received)} $toCurrency',
        if (appliedFee > 0) 'Fee ${num(appliedFee)} EGP',
      ].join(' — '),
    );
    return null;
  }

  /// Internal helper for smart deduction (handles Crypto-to-EGP conversion)
  Future<String?> _deductFromWallet(Wallet wallet, double egpAmount, {String? specificAsset}) async {
    if (wallet.assetType == 'Crypto Platform' && wallet.multiAssets != null) {
       final assets = Map<String, double>.from(wallet.multiAssets!);
       double usdtToEgp = rates['USDT_EGP'] ?? 55.3;
       double btcUsdt = rates['BTC_USDT'] ?? 80000.0;
       double usdtNeeded = egpAmount / usdtToEgp;

        if (specificAsset != null && specificAsset != 'EGP') {
           final sym = specificAsset.toUpperCase();
           double neededInAsset = usdtNeeded;
           if (sym == 'BTC') {
              neededInAsset = usdtNeeded / btcUsdt;
           }
           
           if ((assets[sym] ?? 0.0) >= neededInAsset) {
              assets[sym] = assets[sym]! - neededInAsset;
           } else {
              return 'error_low_balance';
           }
        } else {
          // Fallback to automatic prioritization (USDT -> BTC)
          if ((assets['USDT'] ?? 0.0) >= usdtNeeded) {
             assets['USDT'] = assets['USDT']! - usdtNeeded;
          } else {
             double btcNeeded = usdtNeeded / btcUsdt;
             if ((assets['BTC'] ?? 0.0) >= btcNeeded) {
                assets['BTC'] = assets['BTC']! - btcNeeded;
             } else {
                return 'error_low_balance';
             }
          }
        }

       // Calculate new virtual "balance" (main currency) for backward compatibility
       double mainBal = assets[wallet.currency.toUpperCase()] ?? 0.0;

       await _firestoreService.updateWallet(Wallet(
          id: wallet.id,
          name: wallet.name,
          icon: wallet.icon,
          assetType: wallet.assetType,
          balance: mainBal,
          currency: wallet.currency,
          multiAssets: assets,
          isSynced: wallet.isSynced,
          lastSynced: wallet.lastSynced,
          encryptedApiKey: wallet.encryptedApiKey,
          encryptedSecretKey: wallet.encryptedSecretKey,
          userId: _currentUser?.uid,
       ));
       return null;
    }

    // Local Wallet Deduction - ensure UID persists even here
    final walletCur = wallet.currency.toUpperCase();
    final debit = walletCur == 'EGP' ? egpAmount : egpAmount / _convertToEgp(1, walletCur);
    if (wallet.balance < debit - 0.0001) return 'error_low_balance';
    
    final updated = Wallet(
      id: wallet.id,
      name: wallet.name,
      icon: wallet.icon,
      assetType: wallet.assetType,
      balance: wallet.balance - debit,
      currency: wallet.currency,
      accountNumber: wallet.accountNumber,
      isSynced: wallet.isSynced,
      lastSynced: wallet.lastSynced,
      encryptedApiKey: wallet.encryptedApiKey,
      encryptedSecretKey: wallet.encryptedSecretKey,
      multiAssets: wallet.multiAssets,
      logoUrl: wallet.logoUrl,
      userId: _currentUser?.uid,
    );
    await _firestoreService.updateWallet(updated);
    return null;
  }

  /// Legacy repayDebt kept for backward compatibility.
  Future<String?> repayDebt(String debtId, {String? targetWalletId, required bool isReceivable, required double amount, required Debt debt}) async {
    return repayDebtRecord(debt, targetWalletId: targetWalletId, isReceivable: isReceivable);
  }

  Future<void> addWallet(Wallet wallet, {String? note}) async {
    final finalWallet = Wallet(
      name: wallet.name,
      icon: wallet.icon,
      assetType: wallet.assetType,
      balance: wallet.balance,
      currency: wallet.currency,
      accountNumber: wallet.accountNumber,
      isSynced: wallet.isSynced,
      lastSynced: wallet.lastSynced,
      encryptedApiKey: wallet.encryptedApiKey,
      encryptedSecretKey: wallet.encryptedSecretKey,
      multiAssets: wallet.multiAssets,
      logoUrl: wallet.logoUrl,
      userId: _currentUser?.uid,
    );
    await _firestoreService.addWallet(finalWallet);
    if (wallet.balance > 0) {
      await _firestoreService.logTransaction(
        _currentUser?.uid ?? '',
        'Add New Asset',
        'Initialized ${wallet.name} with ${wallet.balance.toStringAsFixed(2)} ${wallet.currency}',
        wallet.balance,
        walletSource: wallet.name,
        note: note ?? 'Initial Balance',
      );
    }
  }
  Future<void> updateWallet(Wallet wallet) async {
    final updated = Wallet(
      id: wallet.id, name: wallet.name, icon: wallet.icon, assetType: wallet.assetType,
      balance: wallet.balance, currency: wallet.currency, accountNumber: wallet.accountNumber,
      isSynced: wallet.isSynced, lastSynced: wallet.lastSynced,
      encryptedApiKey: wallet.encryptedApiKey, encryptedSecretKey: wallet.encryptedSecretKey,
      multiAssets: wallet.multiAssets, logoUrl: wallet.logoUrl,
      userId: _currentUser?.uid, // Ensure UID persists
    );
    await _firestoreService.updateWallet(updated);
  }

  /// Top-up an existing wallet and log the funding source
  Future<void> updateWalletWithNote(Wallet wallet, {required String note, required double addedAmount, String? assetSymbol, bool isReset = false}) async {
    if (assetSymbol != null && assetSymbol != wallet.currency) {
      // If adding/setting a specific asset in a multi-asset wallet
      final assets = Map<String, double>.from(wallet.multiAssets ?? {});
      final oldVal = assets[assetSymbol] ?? 0;
      assets[assetSymbol] = isReset ? addedAmount : (oldVal + addedAmount);
      
      final updatedWallet = Wallet(
        id: wallet.id,
        name: wallet.name,
        icon: wallet.icon,
        assetType: wallet.assetType,
        balance: wallet.balance, 
        currency: wallet.currency,
        accountNumber: wallet.accountNumber,
        isSynced: wallet.isSynced,
        lastSynced: wallet.lastSynced,
        encryptedApiKey: wallet.encryptedApiKey,
        encryptedSecretKey: wallet.encryptedSecretKey,
        multiAssets: assets,
        logoUrl: wallet.logoUrl,
        userId: _currentUser?.uid,
      );
      await _firestoreService.updateWallet(updatedWallet);
      
      await _firestoreService.logTransaction(
        _currentUser?.uid ?? '',
        isReset ? 'Balance Correction' : 'Add Funds',
        isReset 
          ? 'Set $assetSymbol balance to ${addedAmount.toStringAsFixed(4)} (Actual Total)'
          : 'Added ${addedAmount.toStringAsFixed(4)} $assetSymbol to ${wallet.name}',
        _convertToEgp(addedAmount, assetSymbol),
        walletSource: wallet.name,
        note: note,
      );
    } else {
      // Standard balance update
      if (isReset) {
        wallet.balance = addedAmount;
      } else {
        wallet.balance += addedAmount;
      }
      await _firestoreService.updateWallet(wallet);
      await _firestoreService.logTransaction(
        _currentUser?.uid ?? '',
        isReset ? 'Balance Correction' : 'Add Funds',
        isReset 
          ? 'Manual correction: Set total to ${addedAmount.toStringAsFixed(2)} ${wallet.currency}'
          : 'Added ${addedAmount.toStringAsFixed(2)} ${wallet.currency} to ${wallet.name}',
        addedAmount,
        walletSource: wallet.name,
        note: note,
      );
    }
  }

  Future<void> deleteWallet(String id) async => await _firestoreService.deleteWallet(id);
  Future<void> addDebt(Debt debt) async {
    final finalDebt = Debt(
      person: resolvePerson(debt.person),
      amount: debt.amount,
      dueDate: debt.dueDate,
      dueTime: debt.dueTime,
      isPaid: debt.isPaid,
      type: debt.type,
      note: debt.note,
      createdAt: debt.createdAt,
      userId: _currentUser?.uid,
    );
    await _firestoreService.addDebt(finalDebt);
  }
  Future<void> updateDebt(Debt debt) async {
    final updated = Debt(
      id: debt.id, person: debt.person, amount: debt.amount, dueDate: debt.dueDate, dueTime: debt.dueTime,
      isPaid: debt.isPaid, paidAt: debt.paidAt, type: debt.type, note: debt.note, createdAt: debt.createdAt,
      userId: _currentUser?.uid,
    );
    await _firestoreService.updateDebt(updated);
    notifyListeners();
  }
  Future<void> deleteDebt(String id) async {
    await _firestoreService.deleteDebt(id);
    notifyListeners();
  }

  Future<void> deleteMultipleDebts(List<String> ids) async {
    for (final id in ids) {
      await _firestoreService.deleteDebt(id);
    }
    notifyListeners();
  }

  // Growth Hub Methods
  Future<void> addGrowthGoal(GrowthGoal goal) async {
    // Set orderIndex as max + 1 for the specific quadrant
    final quadrantGoals = _growthGoals.where((g) => g.priorityQuadrant == goal.priorityQuadrant).toList();
    int nextIndex = 0;
    if (quadrantGoals.isNotEmpty) {
      nextIndex = quadrantGoals.map((g) => g.orderIndex).reduce((a, b) => a > b ? a : b) + 1;
    }
    
    final finalGoal = GrowthGoal(
      id: goal.id,
      title: goal.title,
      type: goal.type,
      priorityQuadrant: goal.priorityQuadrant,
      roiTag: goal.roiTag,
      note: goal.note,
      targetAmount: goal.targetAmount,
      currentAmount: goal.currentAmount,
      orderIndex: nextIndex,
      createdAt: goal.createdAt,
      userId: _currentUser?.uid,
    );
    await _firestoreService.addGrowthGoal(finalGoal);
  }

  Future<void> addContributionToGoal(String goalId, double amount) async {
    try {
      final goal = _growthGoals.firstWhere((g) => g.id == goalId, orElse: () => _growthGoals.first);
      if (goal.id != goalId) return;
      goal.currentAmount = (goal.currentAmount + amount).clamp(0.0, double.infinity);
      notifyListeners();
      await _firestoreService.updateGrowthGoal(goal);
    } catch (e) {
      debugPrint('Error adding contribution: $e');
    }
  }

  Future<void> updateGrowthGoalOrder(List<GrowthGoal> reorderedGoals) async {
    for (int i = 0; i < reorderedGoals.length; i++) {
      final goal = reorderedGoals[i];
      final updatedGoal = GrowthGoal(
        id: goal.id,
        title: goal.title,
        type: goal.type,
        priorityQuadrant: goal.priorityQuadrant,
        roiTag: goal.roiTag,
        targetAmount: goal.targetAmount,
        currentAmount: goal.currentAmount,
        orderIndex: i, // Use the new list index as order
        createdAt: goal.createdAt,
        userId: _currentUser?.uid, // Ensure UID persists
      );
      await _firestoreService.updateGrowthGoal(updatedGoal);
    }
  }

  Future<void> updateGrowthGoal(GrowthGoal goal) async {
    final updated = GrowthGoal(
      id: goal.id, title: goal.title, type: goal.type, priorityQuadrant: goal.priorityQuadrant,
      roiTag: goal.roiTag, note: goal.note, targetAmount: goal.targetAmount, currentAmount: goal.currentAmount,
      orderIndex: goal.orderIndex, createdAt: goal.createdAt,
      userId: _currentUser?.uid, // Ensure UID persists
    );
    final idx = _growthGoals.indexWhere((g) => g.id == goal.id);
    if (idx != -1) {
      _growthGoals[idx] = updated;
      notifyListeners();
    }
    await _firestoreService.updateGrowthGoal(updated);
  }

  Future<void> deleteGrowthGoal(String id) async {
    _growthGoals.removeWhere((g) => g.id == id);
    notifyListeners();
    await _firestoreService.deleteGrowthGoal(id);
  }

  GrowthGoal? get topPriorityInvestment {
    final list = _growthGoals.where((g) => g.type == 'investment' && !g.isCompleted).toList();
    if (list.isEmpty) return null;
    list.sort((a, b) => a.priorityQuadrant.compareTo(b.priorityQuadrant)); // lower number is higher priority
    return list.first;
  }

  // --- Time Task Actions ---

  Future<void> addTimeTask(String title, String note, int quadrant) async {
    final task = TimeTask(
      title: title,
      note: note,
      quadrant: quadrant,
      userId: _currentUser?.uid,
    );
    if (_demo) {
      _timeTasks = [TimeTask(id: 'demo_${DateTime.now().microsecondsSinceEpoch}', title: title, note: note, quadrant: quadrant), ..._timeTasks];
      notifyListeners();
      return;
    }
    await _firestoreService.addTimeTask(task);
  }

  /// Used to bring over tasks that the old standalone tasks page kept in browser storage.
  Future<void> importTimeTask(String title, {String note = '', int quadrant = 1, bool isDone = false}) async {
    await _firestoreService.addTimeTask(TimeTask(
      title: title,
      note: note,
      quadrant: quadrant,
      isDone: isDone,
      userId: _currentUser?.uid,
    ));
  }

  void _replaceTimeTaskLocally(TimeTask updated) {
    final idx = _timeTasks.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      _timeTasks[idx] = updated;
      notifyListeners();
    }
  }

  Future<void> toggleTimeTaskDone(TimeTask task) async {
    final updated = task.copyWith(isDone: !task.isDone, userId: _currentUser?.uid);
    _replaceTimeTaskLocally(updated);
    if (_demo) return;
    await _firestoreService.updateTimeTask(updated);
  }

  Future<void> moveTimeTaskQuadrant(TimeTask task, int newQuadrant) async {
    final updated = task.copyWith(quadrant: newQuadrant, userId: _currentUser?.uid);
    _replaceTimeTaskLocally(updated);
    await _firestoreService.updateTimeTask(updated);
  }

  Future<void> deleteTimeTask(String id) async {
    _timeTasks.removeWhere((t) => t.id == id);
    notifyListeners();
    if (_demo) return;
    await _firestoreService.deleteTimeTask(id);
  }

  /// Saves edits from the task details sheet (title, details, steps, due date, quadrant).
  Future<void> updateTimeTask(TimeTask task) async {
    final updated = task.copyWith(userId: _currentUser?.uid);
    _replaceTimeTaskLocally(updated);
    if (_demo) return;
    await _firestoreService.updateTimeTask(updated);
  }

  /// The hand-arranged order: tasks never dragged (new ones, ones from the bot) first, newest on top.
  static int compareManualOrder(TimeTask a, TimeTask b) {
    if (a.order == null || b.order == null) {
      if (a.order == null && b.order == null) return b.createdAt.compareTo(a.createdAt);
      return a.order == null ? -1 : 1;
    }
    return a.order!.compareTo(b.order!);
  }

  /// [visible] is the list the user just rearranged (possibly filtered). Those tasks take their new order inside
  /// the slots they already held in the full list, so tasks hidden by the filter keep their place.
  Future<void> reorderTimeTasks(List<TimeTask> visible) async {
    final all = [..._timeTasks]..sort(compareManualOrder);
    final ids = visible.map((t) => t.id).toSet();
    final queue = [...visible];
    final arranged = [for (final t in all) ids.contains(t.id) ? queue.removeAt(0) : t];
    final changes = <String, int>{};
    for (var i = 0; i < arranged.length; i++) {
      final t = arranged[i];
      if (t.id != null && t.order != i) changes[t.id!] = i;
    }
    if (changes.isEmpty) return;
    _timeTasks = [for (final t in _timeTasks) changes.containsKey(t.id) ? t.copyWith(order: changes[t.id]) : t];
    notifyListeners();
    if (_demo) return;
    await _firestoreService.setTimeTaskOrders(changes);
  }
}

/// Minimal ChangeNotifier used exclusively by GoRouter as refreshListenable.
/// Only fires on actual auth state changes (login / logout) — never on data updates.
class _AuthChangeNotifier extends ChangeNotifier {
  void fire() => notifyListeners();
}
