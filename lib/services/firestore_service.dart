import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // --- User Methods ---
  
  Future<void> saveUser(AppUser user) {
    return _db.collection('users').doc(user.uid).set(user.toMap(), SetOptions(merge: true));
  }

  Future<void> updateUserSettings(String uid, Map<String, dynamic> fields) {
    return _db.collection('users').doc(uid).set(fields, SetOptions(merge: true));
  }

  Future<AppUser?> getUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromFirestore(doc.data()!, doc.id);
  }

  /// Loads the signed-in user's own profile. Each lookup is allowed separately by the
  /// security rules, so a denied variant is skipped instead of failing the login.
  Future<AppUser?> getOwnUser(String authEmail) async {
    final ids = {authEmail, authEmail.toLowerCase(), authEmail.replaceAll('.', '_')};
    for (final id in ids) {
      try {
        final u = await getUser(id);
        if (u != null) return u;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
    }
    final query = await _db.collection('users').where('email', isEqualTo: authEmail).limit(1).get();
    if (query.docs.isNotEmpty) return AppUser.fromFirestore(query.docs.first.data(), query.docs.first.id);
    return null;
  }

  Future<AppUser?> findUserAnywhere(String email) async {
    final cleanEmail = email.trim();
    
    // 1. Try exact doc ID (original)
    AppUser? u = await getUser(cleanEmail);
    if (u != null) return u;
    
    // 2. Try lowercase doc ID
    u = await getUser(cleanEmail.toLowerCase());
    if (u != null) return u;
    
    // 3. Try underscore doc ID
    u = await getUser(cleanEmail.replaceAll('.', '_'));
    if (u != null) return u;

    // 4. Try collection query by email field
    final query = await _db.collection('users').where('email', isEqualTo: cleanEmail).limit(1).get();
    if (query.docs.isNotEmpty) return AppUser.fromFirestore(query.docs.first.data(), query.docs.first.id);

    // 5. Try collection query by lowercase email field
    final queryLower = await _db.collection('users').where('email', isEqualTo: cleanEmail.toLowerCase()).limit(1).get();
    if (queryLower.docs.isNotEmpty) return AppUser.fromFirestore(queryLower.docs.first.data(), queryLower.docs.first.id);

    return null;
  }

  Future<AppUser?> getUserByEmail(String email) async {
    final query = await _db.collection('users').where('email', isEqualTo: email).limit(1).get();
    if (query.docs.isEmpty) return null;
    final doc = query.docs.first;
    return AppUser.fromFirestore(doc.data(), doc.id);
  }

  /// Admin only: removes a user's profile, all their records and their Telegram links.
  /// Their login is removed separately by the bot worker (see AdminScreen._deleteUser).
  Future<void> deleteUserData(AppUser user) async {
    const collections = ['wallets', 'debts', 'transactions', 'expenses', 'obligations', 'growth_goals', 'time_tasks', 'contacts', 'appointments'];
    final ids = {user.uid, if (user.email.isNotEmpty) user.email};
    final refs = <DocumentReference>[];
    for (final c in collections) {
      for (final id in ids) {
        final snap = await _db.collection(c).where('userId', isEqualTo: id).get();
        refs.addAll(snap.docs.map((d) => d.reference));
      }
    }
    if (user.email.isNotEmpty) {
      for (final c in ['telegram_links', 'capture_tokens']) {
        final snap = await _db.collection(c).where('email', isEqualTo: user.email).get();
        refs.addAll(snap.docs.map((d) => d.reference));
      }
    }
    for (final c in ['auto_txns', 'merchant_rules']) {
      for (final id in ids) {
        final snap = await _db.collection(c).where('uid', isEqualTo: id).get();
        refs.addAll(snap.docs.map((d) => d.reference));
      }
    }
    refs.add(_db.collection('users').doc(user.uid));
    // Firestore batches hold at most 500 writes.
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final r in refs.skip(i).take(400)) {
        batch.delete(r);
      }
      await batch.commit();
    }
  }

  Stream<List<AppUser>> getAllUsers() {
    return _db.collection('users').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => AppUser.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  // --- Wallet Methods ---

  Stream<List<Wallet>> getWallets(String userId) {
    return _db.collection('wallets')
        .where('userId', isEqualTo: userId)
        .snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Wallet.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  // Admin version to see everything
  Stream<List<Wallet>> getAllWalletsAdmin() {
    return _db.collection('wallets').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Wallet.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addWallet(Wallet wallet) {
    return _db.collection('wallets').add(wallet.toMap());
  }

  Future<void> updateWallet(Wallet wallet) {
    return _db.collection('wallets').doc(wallet.id).update(wallet.toMap());
  }

  /// Moves money between two wallet fields atomically; the optional fee expense is written in the same batch.
  Future<void> transferBetweenWallets({
    required String fromId,
    required String fromField,
    required double debit,
    required String toId,
    required String toField,
    required double credit,
    Expense? feeExpense,
  }) {
    final batch = _db.batch();
    batch.update(_db.collection('wallets').doc(fromId), {fromField: FieldValue.increment(-debit)});
    batch.update(_db.collection('wallets').doc(toId), {toField: FieldValue.increment(credit)});
    if (feeExpense != null) batch.set(_db.collection('expenses').doc(), feeExpense.toMap());
    return batch.commit();
  }

  Future<void> deleteWallet(String id) {
    return _db.collection('wallets').doc(id).delete();
  }

  // --- Debt Methods ---

  Stream<List<Debt>> getDebts(String userId) {
    return _db
        .collection('debts')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Debt.fromFirestore(doc.data(), doc.id))
            .toList());
  }

  Stream<List<Debt>> getAllDebtsAdmin() {
    return _db.collection('debts').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Debt.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addDebt(Debt debt) {
    final map = debt.toMap();
    map['createdAt'] = FieldValue.serverTimestamp();
    return _db.collection('debts').add(map);
  }

  Future<void> updateDebt(Debt debt) {
    final map = debt.toMap()..remove('createdAt');
    return _db.collection('debts').doc(debt.id).update(map);
  }

  Future<void> deleteDebt(String id) {
    return _db.collection('debts').doc(id).delete();
  }

  Future<void> updateDebtPaidStatus(String id, bool isPaid) {
    return _db.collection('debts').doc(id).update({
      'isPaid': isPaid,
      'paidAt': isPaid ? DateTime.now().toIso8601String() : null,
    });
  }

  // --- Transaction Logs ---

  Stream<List<TransactionLog>> getTransactions(String userId) {
    return _db.collection('transactions')
        .where('userId', isEqualTo: userId)
        .snapshots().map((snapshot) => snapshot.docs
        .map((doc) => TransactionLog.fromMap(doc.id, doc.data()))
        .toList());
  }

  Stream<List<TransactionLog>> getAllTransactionsAdmin() {
    return _db.collection('transactions').orderBy('timestamp', descending: true).snapshots().map((snapshot) => snapshot.docs
        .map((doc) => TransactionLog.fromMap(doc.id, doc.data()))
        .toList());
  }

  String _generateTxId() {
    final random = Random();
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final p1 = String.fromCharCodes(Iterable.generate(3, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
    final p2 = String.fromCharCodes(Iterable.generate(3, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
    return 'TX-$p1-$p2';
  }

  Future<void> logTransaction(
    String userId,
    String action,
    String entityName,
    double amount, {
    String walletSource = 'نقدي',
    String personName = '',
    String note = '',
  }) {
    final log = TransactionLog(
      id: '',
      transactionId: _generateTxId(),
      action: action,
      entityName: entityName,
      personName: personName,
      amount: amount,
      walletSource: walletSource,
      note: note,
      timestamp: DateTime.now(),
      userId: userId,
    );
    return _db.collection('transactions').add(log.toMap());
  }

  // --- Growth Goals ---
  Stream<List<GrowthGoal>> getGrowthGoals(String userId) {
    return _db
        .collection('growth_goals')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => GrowthGoal.fromFirestore(doc.data(), doc.id))
            .toList());
  }

  Stream<List<GrowthGoal>> getAllGrowthGoalsAdmin() {
    return _db.collection('growth_goals').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => GrowthGoal.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addGrowthGoal(GrowthGoal goal) {
    return _db.collection('growth_goals').add(goal.toMap());
  }

  Future<void> updateGrowthGoal(GrowthGoal goal) {
    return _db.collection('growth_goals').doc(goal.id).update(goal.toMap());
  }

  Future<void> deleteGrowthGoal(String id) {
    return _db.collection('growth_goals').doc(id).delete();
  }

  // --- Expenses Methods ---

  Stream<List<Expense>> getExpenses(String userId) {
    return _db.collection('expenses')
        .where('userId', isEqualTo: userId)
        .snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Expense.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Stream<List<Expense>> getAllExpensesAdmin() {
    return _db.collection('expenses').orderBy('timestamp', descending: true).snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Expense.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addExpense(Expense expense) {
    return _db.collection('expenses').add(expense.toMap());
  }

  Future<void> updateExpenseRefundStatus(String id, bool isRefunded) {
    return _db.collection('expenses').doc(id).update({'isRefunded': isRefunded});
  }

  Future<void> updateTransactionUserId(String id, String userId) {
    return _db.collection('transactions').doc(id).update({'userId': userId});
  }

  Future<void> updateExpenseUserId(String id, String userId) {
    return _db.collection('expenses').doc(id).update({'userId': userId});
  }

  // --- Contacts (one person, several names) ---

  Stream<List<Contact>> getContacts(String userId) {
    return _db.collection('contacts').where('userId', isEqualTo: userId).snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Contact.fromFirestore(doc.data(), doc.id)).toList());
  }

  /// Saves the contact, moves the given debt records to its main name, and removes contacts merged into it — in one batch.
  Future<void> mergeContact(Contact contact, {List<String> renameDebtIds = const [], List<String> deleteContactIds = const []}) {
    final batch = _db.batch();
    final ref = contact.id == null ? _db.collection('contacts').doc() : _db.collection('contacts').doc(contact.id);
    batch.set(ref, contact.toMap());
    for (final id in renameDebtIds) {
      batch.update(_db.collection('debts').doc(id), {'person': contact.name});
    }
    for (final id in deleteContactIds) {
      batch.delete(_db.collection('contacts').doc(id));
    }
    return batch.commit();
  }

  // --- Obligations Methods ---

  Stream<List<Obligation>> getObligations(String userId) {
    return _db.collection('obligations')
        .where('userId', isEqualTo: userId)
        .snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Obligation.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Stream<List<Obligation>> getAllObligationsAdmin() {
    return _db.collection('obligations').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => Obligation.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addObligation(Obligation obligation) {
    return _db.collection('obligations').add(obligation.toMap());
  }

  Future<void> updateObligation(Obligation obligation) {
    return _db.collection('obligations').doc(obligation.id).update(obligation.toMap());
  }

  Future<void> deleteObligation(String id) {
    return _db.collection('obligations').doc(id).delete();
  }

  double getWalletEgpValueForUser(Wallet item, Map<String, double> rates) {
    if (item.assetType == 'Crypto Platform' && item.multiAssets != null && item.multiAssets!.isNotEmpty) {
      double walletEgp = 0;
      item.multiAssets!.forEach((symbol, amount) {
        final sym = symbol.toUpperCase();
        if (sym == 'BTC') {
          walletEgp += (amount * (rates['BTC_USDT'] ?? 80000.0) * (rates['USDT_EGP'] ?? 55.3));
        } else if (sym == 'USDT' || sym == 'USD') {
          walletEgp += (amount * (rates['USDT_EGP'] ?? 55.3));
        } else if (sym == 'EGP') {
          walletEgp += amount;
        }
      });
      return walletEgp;
    }

    double balance = item.balance;
    String curr = item.currency.toUpperCase();
    if (curr == 'EGP') return balance;
    if (curr == 'USD') return (balance * (rates['USD_EGP'] ?? 55.3));
    if (curr == 'USDT') return (balance * (rates['USDT_EGP'] ?? 55.3));
    if (curr == 'BTC') return (balance * (rates['BTC_USDT'] ?? 80000.0) * (rates['USDT_EGP'] ?? 55.3));
    return balance;
  }

  // --- Time Task Methods ---

  Stream<List<Appointment>> getAppointments(String userId) {
    return _db.collection('appointments').where('userId', isEqualTo: userId).snapshots().map(
        (snapshot) => snapshot.docs.map((doc) => Appointment.fromFirestore(doc.data(), doc.id)).toList()
          ..sort((a, b) => a.startAt.compareTo(b.startAt)));
  }

  /// Saving resets which reminders the bot already sent, so a moved meeting is reminded again.
  Future<void> saveAppointment(Appointment a) {
    final map = {...a.toMap(), 'remindersSent': <String>[]};
    return a.id == null ? _db.collection('appointments').add(map) : _db.collection('appointments').doc(a.id).set(map);
  }

  Future<void> setAppointmentDone(String id, bool done) => _db.collection('appointments').doc(id).update({'isDone': done});

  Future<void> deleteAppointment(String id) => _db.collection('appointments').doc(id).delete();

  Stream<List<TimeTask>> getTimeTasks(String userId) {
    return _db.collection('time_tasks')
        .where('userId', isEqualTo: userId)
        .snapshots().map((snapshot) => snapshot.docs
        .map((doc) => TimeTask.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Stream<List<TimeTask>> getAllTimeTasksAdmin() {
    return _db.collection('time_tasks').snapshots().map((snapshot) => snapshot.docs
        .map((doc) => TimeTask.fromFirestore(doc.data(), doc.id))
        .toList());
  }

  Future<void> addTimeTask(TimeTask task) {
    return _db.collection('time_tasks').add(task.toMap());
  }

  Future<void> updateTimeTask(TimeTask task) {
    return _db.collection('time_tasks').doc(task.id).update(task.toMap());
  }

  Future<void> deleteTimeTask(String id) {
    return _db.collection('time_tasks').doc(id).delete();
  }

  /// Saves a drag-and-drop arrangement: task id → its new position.
  Future<void> setTimeTaskOrders(Map<String, int> orders) {
    final batch = _db.batch();
    orders.forEach((id, order) => batch.update(_db.collection('time_tasks').doc(id), {'order': order}));
    return batch.commit();
  }
}
