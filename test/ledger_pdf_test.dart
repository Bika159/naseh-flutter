import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:budget_ai/services/ledger_pdf.dart';

void main() {
  test('statement PDF renders Arabic rows', () async {
    final font = pw.Font.ttf(File(Platform.environment['LEDGER_FONT'] ?? 'C:/Windows/Fonts/arial.ttf').readAsBytesSync().buffer.asByteData());
    final bold = pw.Font.ttf(File(Platform.environment['LEDGER_FONT_BOLD'] ?? 'C:/Windows/Fonts/arialbd.ttf').readAsBytesSync().buffer.asByteData());
    final rows = [
      const LedgerPdfRow(date: '2026-10-30', movement: 'ليا عنده (دين جديد)', note: 'تصوير مطبخ المنشيه يوم 29/10', wallet: '', delta: 700, balance: 700),
      const LedgerPdfRow(date: '2026-11-02', movement: 'استلمت منه (سداد)', note: 'تصوير مطبخ المنشيه يوم 29/10', wallet: 'Cash/Physical', delta: -700, balance: 0),
      const LedgerPdfRow(date: '2026-11-13', movement: 'استلمت منه (سداد) — جزئي', note: 'تصوير مطبخ تقسيم ٢ (السجل الأصلي اتحذف)', wallet: 'Cash/Physical', delta: -300, balance: -100),
      const LedgerPdfRow(date: '2026-11-25', movement: 'استلمت منه (سداد)', note: 'فلوس إعلانات أنا صرفتها من جيبي', wallet: 'InstaPay', delta: -1500, balance: -1600),
      const LedgerPdfRow(date: '2026-11-17', movement: 'ليا عنده (دين جديد)', note: 'باقي الألف الأولى للتمويل لمحمود هيكل حولتها لفوري بعدين شحنتها للحساب الإعلاني يوم 17 الساعة 2', wallet: 'Vodafone Cash', delta: 200, balance: -1400),
      const LedgerPdfRow(date: '2026-11-23', movement: 'ليا عنده (دين جديد)', note: 'مرتب اول شهر نوفمبر ديسمبر', wallet: '', delta: 6000, balance: 4400),
    ];
    final bytes = await buildLedgerPdf(
      font: font,
      boldFont: bold,
      personName: 'محمود هيكل',
      periodLabel: 'الفترة: من أول تعامل',
      opening: 0,
      increases: 6700,
      decreases: 2500,
      closing: 4400,
      rows: rows,
      isAr: true,
    );
    final out = Platform.environment['LEDGER_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });
}
