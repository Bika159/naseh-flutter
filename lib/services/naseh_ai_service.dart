import 'dart:convert';
import 'package:http/http.dart' as http;
import '../providers/budget_provider.dart';

class NasehTurn {
  final String text;
  final bool isUser;
  const NasehTurn(this.text, this.isUser);
}

class NasehAiService {
  // Passed at build time: --dart-define-from-file=secrets.json (secrets.json is git-ignored).
  static const _apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _model = 'gemini-2.5-flash';

  static const _rules = '''
أنت "ناصح"، مستشار مالي شخصي داخل تطبيق لإدارة الفلوس. بتتكلم مصري، بأسلوب محترم وودود ومباشر.

قواعد الرد (مهمة جداً):
1. الافتراضي: رد قصير ومركّز. ابدأ بالإجابة المباشرة أو الرقم الإجمالي في أول سطر، وبعدها 2–4 نقاط بالكتير.
2. اجمع ولخّص: اعرض الإجماليات والأهم بس، مش كل سجل. ماتعيدش سرد البيانات اللي عندك.
3. ممنوع الجداول، إلا لو المستخدم طلب صراحةً تفاصيل أو قائمة أو "بالتفصيل" أو "اعرضلي كل". ساعتها جدول واحد صغير (3–4 أعمدة، 10 صفوف بالكتير).
4. لو المستخدم طلب شرح أو تحليل أو استفاضة، وسّع الرد، لكن برضه منظم بعناوين قصيرة ونقاط.
5. التنسيق: استخدم **خط عريض** للأرقام المهمة، و"- " للنقاط. الأرقام بفواصل الآلاف (12,500 ج.م).
6. "حلّل وضعي المالي": سطر حكم عام، ثم نقاط: صافي الثروة، الأصول، الفلوس اللي ليك، الفلوس اللي عليك، مصروف الشهر — ثم نصيحة أو اتنين عملية.
7. ماتذكرش الديون أو الفواتير المدفوعة إلا لو اتسألت عنها.
8. لو المعلومة مش موجودة في البيانات قول كده بوضوح في جملة واحدة، وماتألفش أرقام.
9. ممنوع أي إيموجي أو رموز تزيين. اكتب زي ما بني آدم بيكتب.
10. أي سؤال عن مبلغ صرفته: استخدم الإجماليات المحسوبة الجاهزة بالظبط ومتجمعش أرقام بنفسك، واذكر الفترة صراحةً في الرد (مثلاً "من 1 أكتوبر لحد النهارده").
    - "الشهر ده" = من أول الشهر. لو إجمالي "آخر 30 يوم" مختلف عنه، اذكره في سطر صغير عشان مايحصلش لبس.
''';

  static final _emoji = RegExp(r'[\p{Extended_Pictographic}\p{Emoji_Modifier}\u{1F1E6}-\u{1F1FF}][️‍⃣]* ?|[️‍]', unicode: true);

  static String _fmt(double v) {
    final s = v.round().abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return '${v < 0 ? '-' : ''}$b';
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String buildFinancialSnapshot(BudgetProvider b) {
    final now = DateTime.now();
    final out = StringBuffer()
      ..writeln('تاريخ اليوم: ${_date(now)}')
      ..writeln('صافي الثروة: ${_fmt(b.netWorth)} EGP | إجمالي الأصول: ${_fmt(b.totalAssets)} EGP')
      ..writeln('ليك عند الناس (نشط): ${_fmt(b.activeReceivables)} EGP | عليك للناس (نشط): ${_fmt(b.activePayables)} EGP')
      ..writeln('أسعار: USD/EGP ${b.rates['USD_EGP']?.toStringAsFixed(2)} | BTC/USD ${b.rates['BTC_USDT']?.toStringAsFixed(0)}')
      ..writeln('حد المصروف اليومي: ${_fmt(b.dailyBudgetLimit)} EGP')
      ..writeln()
      ..writeln('المحافظ:');
    for (final w in b.wallets) {
      final egp = b.getWalletEgpValue(w);
      var line = '- ${w.name} (${w.assetType}): ${_fmt(egp)} EGP';
      if (w.multiAssets != null && w.multiAssets!.isNotEmpty) {
        line += ' [${w.multiAssets!.entries.where((e) => e.value > 0).map((e) => '${e.value} ${e.key}').join(', ')}]';
      } else if (w.currency != 'EGP') {
        line += ' [${w.balance} ${w.currency}]';
      }
      out.writeln(line);
    }

    void debts(String title, Iterable debtsList) {
      out.writeln('\n$title:');
      if (debtsList.isEmpty) out.writeln('- لا يوجد');
      for (final d in debtsList) {
        out.writeln('- ${d.person}: ${_fmt(d.amount)} EGP | السبب: ${(d.note ?? '').isEmpty ? 'غير محدد' : d.note} | الموعد: ${d.dueDate}${d.isPaid ? ' | مدفوع' : ''}');
      }
    }

    debts('ديون ليك (نشطة)', b.debtsOwedToMe.where((d) => !d.isPaid));
    debts('ديون عليك (نشطة)', b.debtsIOwe.where((d) => !d.isPaid));
    debts('ديون مسددة (للرجوع فقط)', [...b.debtsOwedToMe, ...b.debtsIOwe].where((d) => d.isPaid).take(30));

    // Totals are computed here so the model never has to add numbers itself.
    final active = b.expenses.where((e) => !e.isRefunded).toList();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfMonth = DateTime(now.year, now.month, 1);
    final startOfLastMonth = DateTime(now.year, now.month - 1, 1);

    void period(String label, DateTime from, DateTime to) {
      final items = active.where((e) => !e.timestamp.isBefore(from) && e.timestamp.isBefore(to)).toList();
      final byCat = <String, double>{};
      for (final e in items) {
        byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
      }
      out.writeln('- $label (${_date(from)} → ${_date(to.subtract(const Duration(seconds: 1)))}): '
          '${_fmt(items.fold(0.0, (s, e) => s + e.amount))} EGP في ${items.length} مصروف'
          '${byCat.isEmpty ? '' : ' — ${byCat.entries.map((e) => '${e.key} ${_fmt(e.value)}').join('، ')}'}');
    }

    final endOfToday = startOfToday.add(const Duration(days: 1));
    out.writeln('\nإجماليات المصروفات (محسوبة جاهزة، استخدمها كما هي):');
    period('النهارده', startOfToday, endOfToday);
    period('آخر 7 أيام', startOfToday.subtract(const Duration(days: 6)), endOfToday);
    period('الشهر ده من أوله', startOfMonth, endOfToday);
    period('آخر 30 يوم', startOfToday.subtract(const Duration(days: 29)), endOfToday);
    period('الشهر اللي فات كامل', startOfLastMonth, startOfMonth);

    final billTx = b.transactions.where((t) => t.action == 'Monthly Obligation' && !t.timestamp.isBefore(startOfMonth));
    out
      ..writeln('- فواتير/التزامات اتدفعت الشهر ده: ${_fmt(billTx.fold(0.0, (s, t) => s + t.amount))} EGP (الدفعات الجديدة متسجلة كمان كمصروفات من نوع obligation، فهي داخلة في الإجماليات اللي فوق)')
      ..writeln('آخر المصروفات (بالتاريخ):');
    for (final e in b.expenses.take(25)) {
      out.writeln('- ${_date(e.timestamp)} ${e.description} (${e.category}) ${_fmt(e.amount)} EGP من ${e.walletName}'
          '${(e.note ?? '').isNotEmpty ? ' | السبب: ${e.note}' : ''}${e.isRefunded ? ' [مسترد]' : ''}');
    }

    out.writeln('\nالالتزامات الشهرية:');
    if (b.obligations.isEmpty) out.writeln('- لا يوجد');
    final obPaid = b.obligationPaidIn(now);
    for (final o in b.obligations) {
      final monthly = o.monthlyAmount(now);
      final kind = o.isBudget
          ? 'ميزانية بتتصرف على مدار الشهر (${_fmt(o.amount)} EGP ${o.frequency == 'daily' ? 'في اليوم' : o.frequency == 'weekly' ? 'في الأسبوع' : 'في الشهر'})'
          : 'فاتورة يوم ${o.dueDayIn(now)}';
      if (o.isSkippedIn(now)) {
        out.writeln('- ${o.title}: متخطّاة الشهر ده (مش مطلوبة)');
        continue;
      }
      out.writeln('- ${o.title}: $kind، المطلوب الشهر ده ${_fmt(monthly)} ${o.currency}، اتدفع منه ${_fmt(obPaid[o.id] ?? 0)} ${o.currency}');
    }

    out.writeln('\nأهداف الشراء:');
    if (b.growthGoals.isEmpty) out.writeln('- لا يوجد');
    for (final g in b.growthGoals) {
      out.writeln('- ${g.title}: محوّش ${_fmt(g.currentAmount)} من ${_fmt(g.targetAmount)} EGP، أولوية ${g.priorityQuadrant}${g.isCompleted ? ' (مكتمل)' : ''}');
    }

    final openTasks = b.timeTasks.where((t) => !t.isDone).toList();
    out.writeln('\nمهام مفتوحة (${openTasks.length}): ${openTasks.take(15).map((t) => t.title).join('، ')}');

    out.writeln('\nآخر المعاملات:');
    for (final tx in b.transactions.take(20)) {
      out.writeln('- ${_date(tx.timestamp)} ${tx.action}: ${_fmt(tx.amount)} EGP ${tx.entityName}'
          '${tx.personName.isNotEmpty ? ' مع ${tx.personName}' : ''}${tx.note.isNotEmpty ? ' (${tx.note})' : ''}');
    }
    return out.toString();
  }

  /// Returns Naseh's answer. Throws on network/API failure.
  static Future<String> ask(BudgetProvider budget, String question, {List<NasehTurn> history = const []}) async {
    final turns = history.toList();
    while (turns.isNotEmpty && !turns.first.isUser) {
      turns.removeAt(0);
    }
    if (turns.isNotEmpty && turns.last.isUser && turns.last.text == question) turns.removeLast();

    final body = {
      'system_instruction': {
        'parts': [
          {'text': '$_rules\n\nبيانات المستخدم المالية الحالية:\n${buildFinancialSnapshot(budget)}'}
        ]
      },
      'contents': [
        for (final t in turns)
          {
            'role': t.isUser ? 'user' : 'model',
            'parts': [
              {'text': t.text}
            ]
          },
        {
          'role': 'user',
          'parts': [
            {'text': question}
          ]
        },
      ],
      'generationConfig': {'temperature': 0.4},
    };

    final res = await http.post(
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$_apiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) {
      throw Exception('Gemini HTTP ${res.statusCode}: ${res.body}');
    }
    final data = json.decode(utf8.decode(res.bodyBytes));
    final parts = data['candidates'][0]['content']['parts'] as List;
    // Gemini can still slip emoji in; the user doesn't want replies to read as AI-written.
    return parts.map((p) => p['text'] ?? '').join().replaceAll(_emoji, '').trim();
  }
}
