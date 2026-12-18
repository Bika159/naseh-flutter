import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  final String uid;
  final String name;
  final String email;
  final String governorate;
  final String role; // 'user' or 'admin'
  final String? privacyPin;
  final double? dailyBudgetLimit;
  /// Signup date; older profiles were backfilled from their login or first activity.
  final DateTime? createdAt;

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.governorate,
    this.role = 'user',
    this.privacyPin,
    this.dailyBudgetLimit,
    this.createdAt,
  });

  factory AppUser.fromFirestore(Map<String, dynamic> data, String id) {
    return AppUser(
      uid: id,
      name: data['name'] ?? '',
      email: data['email'] ?? '',
      governorate: data['governorate'] ?? '',
      role: data['role'] ?? 'user',
      privacyPin: data['privacyPin'],
      dailyBudgetLimit: (data['dailyBudgetLimit'] as num?)?.toDouble(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'name': name,
      'email': email,
      'governorate': governorate,
      'role': role,
      if (privacyPin != null) 'privacyPin': privacyPin,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    };
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      uid: json['uid'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      governorate: json['governorate'] ?? '',
      role: json['role'] ?? 'user',
      privacyPin: json['privacyPin'],
    );
  }
}

class Wallet {
  String? id;
  final String name;
  final String icon;
  final String assetType;
  double balance;
  final String currency;
  final String? accountNumber;
  final bool isSynced;
  final DateTime? lastSynced;
  final String? encryptedApiKey;
  final String? encryptedSecretKey;
  final Map<String, double>? multiAssets;
  final String? logoUrl;
  final String? userId; // For multi-user isolation

  Wallet({
    this.id,
    required this.name,
    required this.icon,
    this.assetType = 'Bank',
    required this.balance,
    required this.currency,
    this.accountNumber,
    this.isSynced = false,
    this.lastSynced,
    this.encryptedApiKey,
    this.encryptedSecretKey,
    this.multiAssets,
    this.logoUrl,
    this.userId,
  });

  factory Wallet.fromFirestore(Map<String, dynamic> data, String documentId) {
    Map<String, double>? assets;
    if (data['multiAssets'] != null) {
      assets = (data['multiAssets'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      );
    }

    DateTime? syncedAt;
    final lastSync = data['lastSynced'];
    if (lastSync is Timestamp) {
      syncedAt = lastSync.toDate();
    } else if (lastSync is String) {
      syncedAt = DateTime.tryParse(lastSync);
    }

    return Wallet(
      id: documentId,
      name: data['name'] ?? '',
      icon: data['icon'] ?? '',
      assetType: data['assetType'] ?? 'Bank',
      balance: (data['balance'] ?? 0.0).toDouble(),
      currency: data['currency'] ?? 'EGP',
      accountNumber: data['accountNumber'],
      isSynced: data['isSynced'] ?? false,
      lastSynced: syncedAt,
      encryptedApiKey: data['encryptedApiKey'],
      encryptedSecretKey: data['encryptedSecretKey'],
      multiAssets: assets,
      logoUrl: data['logoUrl'],
      userId: data['userId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'icon': icon,
      'assetType': assetType,
      'balance': balance,
      'currency': currency,
      if (accountNumber != null) 'accountNumber': accountNumber,
      'isSynced': isSynced,
      if (lastSynced != null) 'lastSynced': lastSynced!.toIso8601String(),
      if (encryptedApiKey != null) 'encryptedApiKey': encryptedApiKey,
      if (encryptedSecretKey != null) 'encryptedSecretKey': encryptedSecretKey,
      if (multiAssets != null) 'multiAssets': multiAssets,
      if (logoUrl != null) 'logoUrl': logoUrl,
      if (userId != null) 'userId': userId,
    };
  }
}

class Debt {
  String? id;
  String person; // renamed in place when two names of one person are merged (demo mode)
  final double amount;
  final String dueDate; // 'yyyy-MM-dd' or 'Flexible'
  /// 'HH:mm' when the payment is due at a specific hour (the bot reminds before it); null = sometime that day.
  final String? dueTime;
  bool isPaid;
  /// When the record was settled (set by the app since 2026-12); older paid records fall back to the 'Repay Debt' log.
  DateTime? paidAt;
  final String type; // 'receivable' or 'payable'
  final DateTime createdAt;
  final String? userId;

  Debt({
    this.id,
    required this.person,
    required this.amount,
    required this.dueDate,
    this.dueTime,
    this.isPaid = false,
    this.paidAt,
    required this.type,
    this.note,
    this.userId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String? note;

  factory Debt.fromFirestore(Map<String, dynamic> data, String documentId) {
    DateTime createdAt;
    final raw = data['createdAt'];
    if (raw is String) {
      createdAt = DateTime.tryParse(raw) ?? DateTime.now();
    } else if (raw != null) {
      // Firestore Timestamp
      try {
        createdAt = (raw as dynamic).toDate() as DateTime;
      } catch (_) {
        createdAt = DateTime.now();
      }
    } else {
      createdAt = DateTime.now();
    }

    return Debt(
      id: documentId,
      person: data['person'] ?? '',
      amount: (data['amount'] ?? 0.0).toDouble(),
      dueDate: data['dueDate'] ?? '',
      dueTime: data['dueTime'] as String?,
      isPaid: data['isPaid'] ?? false,
      paidAt: _parseDate(data['paidAt']),
      type: data['type'] ?? 'receivable',
      note: data['note'],
      createdAt: createdAt,
      userId: data['userId'],
    );
  }

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) return DateTime.tryParse(raw);
    try {
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'person': person,
      'amount': amount,
      'dueDate': dueDate,
      // Always written (also as null) so clearing the time in an edit removes it.
      'dueTime': dueDate == 'Flexible' ? null : dueTime,
      'isPaid': isPaid,
      if (paidAt != null) 'paidAt': paidAt!.toIso8601String(),
      'type': type,
      'createdAt': createdAt.toIso8601String(),
      if (note != null && note!.isNotEmpty) 'note': note,
      if (userId != null) 'userId': userId,
    };
  }
}

class TransactionLog {
  final String id;
  final String transactionId;
  final String action;
  final String entityName;   // e.g. "Paid 350 EGP"
  final String personName;   // e.g. "Ahmed" (who is this with?)
  final double amount;
  final String walletSource; // e.g. "CIB Bank"
  final String note;         // e.g. "for rent payment"
  final DateTime timestamp;
  final String? userId;

  TransactionLog({
    required this.id,
    required this.transactionId,
    required this.action,
    required this.entityName,
    required this.personName,
    required this.amount,
    required this.walletSource,
    required this.note,
    required this.timestamp,
    this.userId,
  });

  Map<String, dynamic> toMap() {
    return {
      'transactionId': transactionId,
      'action': action,
      'entityName': entityName,
      'personName': personName,
      'amount': amount,
      'walletSource': walletSource,
      'note': note,
      'timestamp': timestamp.toIso8601String(),
      if (userId != null) 'userId': userId,
    };
  }

  factory TransactionLog.fromMap(String id, Map<String, dynamic> map) {
    DateTime ts;
    try {
      final rawTs = map['timestamp'];
      if (rawTs is Timestamp) {
        ts = rawTs.toDate();
      } else if (rawTs is String) {
        ts = DateTime.tryParse(rawTs) ?? DateTime.now();
      } else {
        ts = DateTime.now();
      }
    } catch (_) {
      ts = DateTime.now();
    }

    return TransactionLog(
      id: id,
      transactionId: map['transactionId'] ?? 'TX-UNKNOWN',
      action: map['action'] ?? '',
      entityName: map['entityName'] ?? '',
      personName: map['personName'] ?? '',
      amount: (map['amount'] ?? 0.0).toDouble(),
      walletSource: map['walletSource'] ?? 'نقدي',
      note: map['note'] ?? '',
      timestamp: ts,
      userId: map['userId'],
    );
  }
}

class GrowthGoal {
  String? id;
  final String title;
  final String type; // 'investment' (Need) or 'desire' (Want)
  final int priorityQuadrant; // 1: Urgent/Important, 2: Not Urgent/Important, 3: Urgent/Not Important, 4: Neither
  final String? roiTag; // 'Health', 'Time', 'Skill', 'Fun'
  final String? note; // Specific type of fun (e.g., Pizza)
  final double targetAmount;
  double currentAmount;
  final int orderIndex;
  final DateTime createdAt;
  final String? userId;

  GrowthGoal({
    this.id,
    required this.title,
    required this.type,
    required this.priorityQuadrant,
    this.roiTag,
    this.note,
    required this.targetAmount,
    this.currentAmount = 0.0,
    this.orderIndex = 0,
    this.userId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory GrowthGoal.fromFirestore(Map<String, dynamic> data, String documentId) {
    return GrowthGoal(
      id: documentId,
      title: data['title'] ?? '',
      type: data['type'] ?? 'desire',
      priorityQuadrant: data['priorityQuadrant'] ?? 4,
      roiTag: data['roiTag'],
      note: data['note'],
      targetAmount: (data['targetAmount'] ?? 0.0).toDouble(),
      currentAmount: (data['currentAmount'] ?? 0.0).toDouble(),
      orderIndex: data['orderIndex'] ?? 0,
      createdAt: DateTime.tryParse(data['createdAt'] ?? '') ?? DateTime.now(),
      userId: data['userId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'type': type,
      'priorityQuadrant': priorityQuadrant,
      'roiTag': roiTag,
      if (note != null && note!.isNotEmpty) 'note': note,
      'targetAmount': targetAmount,
      'currentAmount': currentAmount,
      'orderIndex': orderIndex,
      'createdAt': createdAt.toIso8601String(),
      if (userId != null) 'userId': userId,
    };
  }

  double get progress => targetAmount > 0 ? (currentAmount / targetAmount) : 0.0;
  bool get isCompleted => currentAmount >= targetAmount && targetAmount > 0;
}

class Expense {
  String? id;
  final String description;
  final double amount;
  final String walletId;
  final String walletName;
  final String category;
  final DateTime timestamp;
  final double? originalAmount;
  final String? originalCurrency;
  final bool isRefunded;
  final String? sourceIcon;
  final String? userId;
  final String type; // 'daily' (personal — the only type counted in the daily limit), 'work', 'loan', 'investment', 'fee', 'obligation'
  final String? note; // Required when category is 'Other'
  final String? obligationId; // set when this is a payment toward a monthly commitment

  Expense({
    this.id,
    required this.description,
    required this.amount,
    required this.walletId,
    required this.walletName,
    required this.category,
    required this.timestamp,
    this.originalAmount,
    this.originalCurrency,
    this.isRefunded = false,
    this.sourceIcon,
    this.userId,
    this.type = 'daily',
    this.note,
    this.obligationId,
  });

  factory Expense.fromFirestore(Map<String, dynamic> data, String documentId) {
    return Expense(
      id: documentId,
      description: data['description'] ?? '',
      amount: (data['amount'] ?? 0.0).toDouble(),
      walletId: data['walletId'] ?? '',
      walletName: data['walletName'] ?? 'Unknown',
      category: data['category'] ?? 'Other',
      timestamp: data['timestamp'] != null ? (data['timestamp'] as Timestamp).toDate() : DateTime.now(),
      originalAmount: (data['originalAmount'] ?? 0.0).toDouble(),
      originalCurrency: data['originalCurrency'] ?? 'EGP',
      isRefunded: data['isRefunded'] ?? false,
      sourceIcon: data['sourceIcon'],
      userId: data['userId'],
      type: data['type'] ?? 'daily',
      note: data['note'],
      obligationId: data['obligationId'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'description': description,
      'amount': amount,
      'walletId': walletId,
      'walletName': walletName,
      'category': category,
      'originalAmount': originalAmount ?? amount,
      'originalCurrency': originalCurrency ?? 'EGP',
      'isRefunded': isRefunded,
      if (sourceIcon != null) 'sourceIcon': sourceIcon,
      'timestamp': FieldValue.serverTimestamp(),
      if (userId != null) 'userId': userId,
      'type': type,
      if (note != null && note!.isNotEmpty) 'note': note,
      if (obligationId != null) 'obligationId': obligationId,
    };
  }
}

/// A monthly commitment. kind 'bill' = paid once a month around [dueDate]'s day (internet, electricity);
/// kind 'budget' = money spent from little by little during the month (fuel, a brother's allowance).
/// [amount] is per [frequency]: 'monthly', 'weekly' or 'daily'.
class Obligation {
  String? id;
  final String title;
  final double amount;
  final String category;
  final bool isPaid;
  final DateTime dueDate;
  final DateTime? lastPaidAt;
  final String? userId;
  final String? note; // Required when category is 'Other'
  final String kind; // 'bill' | 'budget'
  final String frequency; // 'monthly' | 'weekly' | 'daily'
  final String currency; // what the amount is in, e.g. a subscription billed in USD
  /// Per-month overrides keyed 'YYYY-MM': 'paid' (settled outside the app, nothing deducted) or 'skip' (not due that month).
  final Map<String, String> monthMarks;

  Obligation({
    this.id,
    required this.title,
    required this.amount,
    required this.category,
    this.isPaid = false,
    required this.dueDate,
    this.lastPaidAt,
    this.userId,
    this.note,
    this.kind = 'bill',
    this.frequency = 'monthly',
    this.currency = 'EGP',
    this.monthMarks = const {},
  });

  bool get isBudget => kind == 'budget';

  static String monthKey(DateTime month) => '${month.year}-${month.month.toString().padLeft(2, '0')}';
  String? markIn(DateTime month) => monthMarks[monthKey(month)];
  bool isSkippedIn(DateTime month) => markIn(month) == 'skip';

  /// A copy with [mark] set for [month] (null clears it).
  Obligation withMark(DateTime month, String? mark) {
    final marks = Map<String, String>.from(monthMarks);
    if (mark == null) {
      marks.remove(monthKey(month));
    } else {
      marks[monthKey(month)] = mark;
    }
    return copyWith(monthMarks: marks);
  }

  /// What this commitment costs over the given month.
  double monthlyAmount(DateTime month) {
    final days = DateTime(month.year, month.month + 1, 0).day;
    return switch (frequency) {
      'daily' => amount * days,
      'weekly' => amount * days / 7,
      _ => amount,
    };
  }

  /// The bill's due day inside the given month (a 31st falls back to the month's last day).
  int dueDayIn(DateTime month) => dueDate.day.clamp(1, DateTime(month.year, month.month + 1, 0).day);

  Obligation copyWith({
    String? title,
    double? amount,
    String? category,
    bool? isPaid,
    DateTime? dueDate,
    DateTime? lastPaidAt,
    String? userId,
    String? note,
    String? kind,
    String? frequency,
    String? currency,
    Map<String, String>? monthMarks,
  }) {
    return Obligation(
      id: id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      isPaid: isPaid ?? this.isPaid,
      dueDate: dueDate ?? this.dueDate,
      lastPaidAt: lastPaidAt ?? this.lastPaidAt,
      userId: userId ?? this.userId,
      note: note ?? this.note,
      kind: kind ?? this.kind,
      frequency: frequency ?? this.frequency,
      currency: currency ?? this.currency,
      monthMarks: monthMarks ?? this.monthMarks,
    );
  }

  factory Obligation.fromFirestore(Map<String, dynamic> data, String documentId) {
    return Obligation(
      id: documentId,
      title: data['title'] ?? '',
      amount: (data['amount'] ?? 0.0).toDouble(),
      category: data['category'] ?? 'Other',
      isPaid: data['isPaid'] ?? false,
      dueDate: data['dueDate'] != null ? (data['dueDate'] as Timestamp).toDate() : DateTime.now(),
      lastPaidAt: data['lastPaidAt'] != null ? (data['lastPaidAt'] as Timestamp).toDate() : null,
      userId: data['userId'],
      note: data['note'],
      kind: data['kind'] ?? 'bill',
      frequency: data['frequency'] ?? 'monthly',
      currency: data['currency'] ?? 'EGP',
      monthMarks: (data['monthMarks'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? const {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'amount': amount,
      'category': category,
      'kind': kind,
      'frequency': frequency,
      'currency': currency,
      'monthMarks': monthMarks,
      'isPaid': isPaid,
      'dueDate': Timestamp.fromDate(dueDate),
      if (lastPaidAt != null) 'lastPaidAt': Timestamp.fromDate(lastPaidAt!),
      if (userId != null) 'userId': userId,
      if (note != null && note!.isNotEmpty) 'note': note,
    };
  }
}

/// One checklist line inside a task (like the sub-steps in Google Tasks).
class TaskStep {
  final String text;
  final bool done;
  const TaskStep(this.text, {this.done = false});

  factory TaskStep.fromMap(Map<String, dynamic> m) => TaskStep((m['text'] ?? '').toString(), done: m['done'] == true);
  Map<String, dynamic> toMap() => {'text': text, 'done': done};
}

class TimeTask {
  String? id;
  final String title;
  final String note; // the task's details text
  final int quadrant; // 1-4
  final bool isDone;
  final String? userId;
  final DateTime createdAt;
  final int? order; // position in the hand-arranged list; null (new or from the bot) sits on top
  final DateTime? dueAt;
  final bool dueHasTime; // false = due on that day, no specific hour
  final List<TaskStep> steps;

  TimeTask({
    this.id,
    required this.title,
    required this.note,
    required this.quadrant,
    this.isDone = false,
    this.userId,
    DateTime? createdAt,
    this.order,
    this.dueAt,
    this.dueHasTime = false,
    this.steps = const [],
  }) : createdAt = createdAt ?? DateTime.now();

  factory TimeTask.fromFirestore(Map<String, dynamic> data, String documentId) {
    return TimeTask(
      id: documentId,
      title: data['title'] ?? '',
      note: data['note'] ?? '',
      quadrant: data['quadrant'] ?? 1,
      isDone: data['isDone'] ?? false,
      userId: data['userId'],
      createdAt: data['createdAt'] != null ? (data['createdAt'] as Timestamp).toDate() : DateTime.now(),
      order: (data['order'] as num?)?.toInt(),
      dueAt: data['dueAt'] is Timestamp ? (data['dueAt'] as Timestamp).toDate() : null,
      dueHasTime: data['dueHasTime'] == true,
      steps: data['steps'] is List
          ? (data['steps'] as List).whereType<Map>().map((m) => TaskStep.fromMap(Map<String, dynamic>.from(m))).toList()
          : const [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'note': note,
      'quadrant': quadrant,
      'isDone': isDone,
      if (userId != null) 'userId': userId,
      'createdAt': Timestamp.fromDate(createdAt),
      'order': order,
      'dueAt': dueAt == null ? null : Timestamp.fromDate(dueAt!),
      'dueHasTime': dueHasTime,
      'steps': steps.map((s) => s.toMap()).toList(),
    };
  }

  TimeTask copyWith({
    String? title,
    String? note,
    int? quadrant,
    bool? isDone,
    String? userId,
    int? order,
    DateTime? dueAt,
    bool clearDue = false,
    bool? dueHasTime,
    List<TaskStep>? steps,
  }) {
    return TimeTask(
      id: id,
      title: title ?? this.title,
      note: note ?? this.note,
      quadrant: quadrant ?? this.quadrant,
      isDone: isDone ?? this.isDone,
      userId: userId ?? this.userId,
      createdAt: createdAt,
      order: order ?? this.order,
      dueAt: clearDue ? null : dueAt ?? this.dueAt,
      dueHasTime: clearDue ? false : dueHasTime ?? this.dueHasTime,
      steps: steps ?? this.steps,
    );
  }
}

/// Someone the user deals with who goes by more than one name — a client and their company ("محمود هيكل" / "الاندلس").
/// Debts, payments and the Telegram bot treat every alias as [name].
class Contact {
  String? id;
  final String name;
  final List<String> aliases;
  final String? userId;

  Contact({this.id, required this.name, this.aliases = const [], this.userId});

  factory Contact.fromFirestore(Map<String, dynamic> data, String id) => Contact(
        id: id,
        name: (data['name'] ?? '').toString(),
        aliases: ((data['aliases'] as List?) ?? []).map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList(),
        userId: data['userId'],
      );

  Map<String, dynamic> toMap() => {'name': name, 'aliases': aliases, if (userId != null) 'userId': userId};
}

/// A meeting on the user's calendar ("مواعيدي" under Tasks). The Telegram bot
/// sends a reminder [remindMinutes] before [startAt] (0 = at the time itself).
class Appointment {
  final String? id;
  final String title; // who / what the meeting is
  final String place;
  final String reason;
  final DateTime startAt;
  final List<int> remindMinutes;
  final bool isDone;
  final String? userId;

  const Appointment({
    this.id,
    required this.title,
    this.place = '',
    this.reason = '',
    required this.startAt,
    this.remindMinutes = const [60],
    this.isDone = false,
    this.userId,
  });

  factory Appointment.fromFirestore(Map<String, dynamic> data, String id) => Appointment(
        id: id,
        title: data['title'] ?? '',
        place: data['place'] ?? '',
        reason: data['reason'] ?? '',
        startAt: (data['startAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        remindMinutes: ((data['remindMinutes'] as List?) ?? const [60]).map((e) => (e as num).toInt()).toList(),
        isDone: data['isDone'] ?? false,
        userId: data['userId'],
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'place': place,
        'reason': reason,
        'startAt': Timestamp.fromDate(startAt),
        'remindMinutes': remindMinutes,
        'isDone': isDone,
        if (userId != null) 'userId': userId,
      };
}
