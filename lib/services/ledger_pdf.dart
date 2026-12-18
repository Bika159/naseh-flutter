import 'dart:typed_data';
import 'package:arabic_reshaper/arabic_reshaper.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One line of the account statement (كشف حساب) PDF.
class LedgerPdfRow {
  final String date;
  final String movement;
  final String note;
  final String wallet;
  final double delta; // + raises what the person owes me, − lowers it
  final double balance;

  const LedgerPdfRow({
    required this.date,
    required this.movement,
    required this.note,
    required this.wallet,
    required this.delta,
    required this.balance,
  });
}

/// Builds the statement PDF. Kept free of Flutter/printing so it can be tested with local fonts.
///
/// The page is laid out left-to-right; for Arabic the columns are reversed by hand and each
/// Arabic string is reshaped + reordered (same visual-bidi approach as ExportService).
Future<Uint8List> buildLedgerPdf({
  required pw.Font font,
  required pw.Font boldFont,
  required String personName,
  required String periodLabel,
  required double opening,
  required double increases,
  required double decreases,
  required double closing,
  required List<LedgerPdfRow> rows,
  required bool isAr,
  DateTime? generatedAt,
}) {
  final money = NumberFormat('#,##0.00', 'en');
  String m(double v) => money.format(v.abs());

  String balanceText(double b) {
    if (b.abs() < 0.005) return isAr ? 'خالصين' : 'Settled up';
    return b > 0
        ? (isAr ? 'ليك عنده ${m(b)} ج' : 'Owes you ${m(b)} EGP')
        : (isAr ? 'عليك له ${m(b)} ج' : 'You owe ${m(b)} EGP');
  }

  PdfColor balanceColor(double b) =>
      b.abs() < 0.005 ? PdfColors.grey700 : (b > 0 ? PdfColors.green800 : PdfColors.deepOrange800);

  // Logical column order (as read in the UI language); reversed for Arabic.
  final headers = isAr
      ? ['التاريخ', 'الحركة', 'الملاحظة', 'المحفظة', 'ليا (+)', 'عليا / استلمت (−)', 'الرصيد']
      : ['Date', 'Movement', 'Note', 'Wallet', '+', '−', 'Balance'];
  final widths = <pw.TableColumnWidth>[
    const pw.FixedColumnWidth(56),
    const pw.FixedColumnWidth(80),
    const pw.FlexColumnWidth(1),
    const pw.FixedColumnWidth(66),
    const pw.FixedColumnWidth(52),
    const pw.FixedColumnWidth(58),
    const pw.FixedColumnWidth(94),
  ];
  List<T> ordered<T>(List<T> l) => isAr ? l.reversed.toList() : l;
  final orderedWidths = ordered(widths);

  // Usable text width (pt) of each logical column (column width − padding − a small margin).
  // Arabic is wrapped here, measured with the real font: the LTR engine would otherwise break
  // the visually-reordered lines in the wrong order.
  const pageText = 595.28 - 56; // A4 width minus margins
  const fixedSum = 56.0 + 80 + 66 + 52 + 58 + 94;
  final colText = [56.0, 80.0, pageText - fixedSum, 66.0, 52.0, 58.0, 94.0].map((w) => w - 12).toList();
  final measureDoc = PdfDocument();
  // ignore: invalid_use_of_protected_member
  final regularMetrics = font.buildFont(measureDoc); // measuring only, outside any page context
  // ignore: invalid_use_of_protected_member
  final boldMetrics = boldFont.buildFont(measureDoc);
  bool hasGlyph(int c) => regularMetrics.isRuneSupported(c) && boldMetrics.isRuneSupported(c);
  String ar(String s) => isAr ? fixArabicForPdf(s, hasGlyph: hasGlyph) : s;
  double widthOf(String s, double size, bool bold) =>
      (bold ? boldMetrics : regularMetrics).stringMetrics(ArabicReshaper().reshape(s)).advanceWidth * size;

  pw.Widget cell(String text, {bool bold = false, PdfColor? color, double size = 8.5, bool isHeader = false, bool numeric = false, int col = 2}) {
    final hasAr = RegExp(r'[؀-ۿ]').hasMatch(text);
    final shown = hasAr && isAr
        ? wrapToWidth(text, colText[col], (s) => widthOf(s, size, bold || isHeader)).map(ar).join('\n')
        : (hasAr ? ar(text) : text);
    final align = numeric || isHeader
        ? pw.Alignment.center
        : (isAr ? pw.Alignment.centerRight : pw.Alignment.centerLeft);
    return pw.Container(
      alignment: align,
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        shown,
        textDirection: pw.TextDirection.ltr,
        textAlign: isHeader || numeric ? pw.TextAlign.center : (isAr ? pw.TextAlign.right : pw.TextAlign.left),
        style: pw.TextStyle(
          fontSize: size,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? (isHeader ? PdfColors.white : PdfColors.black),
        ),
      ),
    );
  }

  pw.Widget summaryBox(String label, String value, PdfColor color, {bool strong = false}) => pw.Expanded(
        child: pw.Container(
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: strong ? color : PdfColors.grey400, width: strong ? 1.6 : 0.6),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          ),
          child: pw.Column(
            crossAxisAlignment: isAr ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
            children: [
              pw.Text(ar(label), textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
              pw.SizedBox(height: 3),
              pw.Text(ar(value), textDirection: pw.TextDirection.ltr,
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: color)),
            ],
          ),
        ),
      );

  final tableRows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
      children: ordered([for (var i = 0; i < headers.length; i++) cell(headers[i], bold: true, isHeader: true, size: 8.5, col: i)]),
    ),
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: PdfColors.grey200),
      children: ordered([
        cell(''),
        cell(isAr ? 'رصيد أول المدة' : 'Opening balance', bold: true, col: 1),
        cell(''),
        cell(''),
        cell(''),
        cell(''),
        cell(balanceText(opening), bold: true, color: balanceColor(opening), numeric: true, col: 6),
      ]),
    ),
    for (var i = 0; i < rows.length; i++)
      pw.TableRow(
        decoration: pw.BoxDecoration(color: i.isOdd ? PdfColors.grey50 : PdfColors.white),
        children: ordered([
          cell(rows[i].date, numeric: true, col: 0),
          cell(rows[i].movement, col: 1),
          cell(rows[i].note, col: 2),
          cell(rows[i].wallet, col: 3),
          cell(rows[i].delta > 0 ? m(rows[i].delta) : '', numeric: true, color: PdfColors.green800),
          cell(rows[i].delta < 0 ? m(rows[i].delta) : '', numeric: true, color: PdfColors.deepOrange800),
          cell(balanceText(rows[i].balance), numeric: true, color: balanceColor(rows[i].balance), col: 6),
        ]),
      ),
  ];

  final doc = pw.Document();
  final gen = DateFormat('yyyy-MM-dd  HH:mm').format(generatedAt ?? DateTime.now());
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.ltr,
      theme: pw.ThemeData.withFont(base: font, bold: boldFont),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              alignment: isAr ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
              margin: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(ar(isAr ? 'كشف حساب: $personName' : 'Statement: $personName'),
                  textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
            ),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Naseh · $gen', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey500)),
          pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey500)),
        ],
      ),
      build: (ctx) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: ordered([
            pw.Column(
              crossAxisAlignment: isAr ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
              children: [
                pw.Text(ar(isAr ? 'كشف حساب' : 'Account Statement'), textDirection: pw.TextDirection.ltr,
                    style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.green800)),
                pw.Text(ar(personName), textDirection: pw.TextDirection.ltr,
                    style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
                pw.Text(ar(periodLabel), textDirection: pw.TextDirection.ltr, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              ],
            ),
            pw.Text('Naseh', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.green700)),
          ]),
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          children: ordered([
            summaryBox(isAr ? 'رصيد أول المدة' : 'Opening', balanceText(opening), balanceColor(opening)),
            summaryBox(isAr ? 'زيادة (ليا / دفعتله)' : 'Increases', '+${m(increases)}', PdfColors.green800),
            summaryBox(isAr ? 'نقص (عليا / استلمت)' : 'Decreases', '-${m(decreases)}', PdfColors.deepOrange800),
            summaryBox(isAr ? 'رصيد آخر المدة' : 'Closing', balanceText(closing), balanceColor(closing), strong: true),
          ]),
        ),
        pw.SizedBox(height: 14),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.4),
          columnWidths: {for (var i = 0; i < orderedWidths.length; i++) i: orderedWidths[i]},
          children: tableRows,
        ),
      ],
    ),
  );
  return doc.save();
}

/// Greedy word wrap so each line measures at most [maxWidth] (existing newlines kept).
List<String> wrapToWidth(String text, double maxWidth, double Function(String) width) {
  final out = <String>[];
  for (final para in text.split('\n')) {
    var line = '';
    for (final w in para.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
      final candidate = line.isEmpty ? w : '$line $w';
      if (line.isEmpty || width(candidate) <= maxWidth) {
        line = candidate;
      } else {
        out.add(line);
        line = w;
      }
    }
    out.add(line);
  }
  return out;
}

/// Reshapes Arabic letters and reorders runs so an LTR PDF engine shows RTL text correctly.
String fixArabicForPdf(String text, {bool Function(int)? hasGlyph}) {
  if (text.isEmpty) return text;
  const arabic = r'[؀-ۿﭐ-﷿ﹰ-﻿]';
  return text.split('\n').map((line) {
    if (line.trim().isEmpty) return line;
    var reshaped = ArabicReshaper().reshape(line);
    if (hasGlyph != null) {
      // Some fonts (e.g. Cairo) lack a few presentation forms: fall back to the base letter.
      reshaped = String.fromCharCodes(reshaped.runes.expand((c) =>
          !hasGlyph(c) && _baseLetter.containsKey(c) ? _baseLetter[c]!.runes : [c]));
    }
    final segments = <String>[];
    for (final mt in RegExp('($arabic+)|([^\\u0600-\\u06FF\\uFB50-\\uFDFF\\uFE70-\\uFEFF]+)').allMatches(reshaped)) {
      var seg = mt.group(0)!;
      if (RegExp(arabic).hasMatch(seg)) {
        seg = seg.split('').reversed.join('');
      } else if (!RegExp(r'[A-Za-z0-9]').hasMatch(seg)) {
        // Spaces/punctuation between Arabic words: reverse them too and mirror brackets.
        seg = seg.split('').reversed.map((c) => switch (c) { '(' => ')', ')' => '(', _ => c }).join('');
      } else {
        // Latin/number run: keep its inner order, but its surrounding spaces swap sides.
        final lead = RegExp(r'^\s*').firstMatch(seg)!.group(0)!;
        final trail = RegExp(r'\s*$').firstMatch(seg)!.group(0)!;
        seg = trail + seg.trim() + lead;
      }
      segments.add(seg);
    }
    return segments.reversed.join('');
  }).join('\n');
}

/// Arabic presentation form (U+FE70–U+FEFC) → base letter(s), from Unicode decompositions.
const _baseLetter = <int, String>{
  0xFE70: '\u0020\u064B',
  0xFE71: '\u0640\u064B',
  0xFE72: '\u0020\u064C',
  0xFE74: '\u0020\u064D',
  0xFE76: '\u0020\u064E',
  0xFE77: '\u0640\u064E',
  0xFE78: '\u0020\u064F',
  0xFE79: '\u0640\u064F',
  0xFE7A: '\u0020\u0650',
  0xFE7B: '\u0640\u0650',
  0xFE7C: '\u0020\u0651',
  0xFE7D: '\u0640\u0651',
  0xFE7E: '\u0020\u0652',
  0xFE7F: '\u0640\u0652',
  0xFE80: '\u0621',
  0xFE81: '\u0622',
  0xFE82: '\u0622',
  0xFE83: '\u0623',
  0xFE84: '\u0623',
  0xFE85: '\u0624',
  0xFE86: '\u0624',
  0xFE87: '\u0625',
  0xFE88: '\u0625',
  0xFE89: '\u0626',
  0xFE8A: '\u0626',
  0xFE8B: '\u0626',
  0xFE8C: '\u0626',
  0xFE8D: '\u0627',
  0xFE8E: '\u0627',
  0xFE8F: '\u0628',
  0xFE90: '\u0628',
  0xFE91: '\u0628',
  0xFE92: '\u0628',
  0xFE93: '\u0629',
  0xFE94: '\u0629',
  0xFE95: '\u062A',
  0xFE96: '\u062A',
  0xFE97: '\u062A',
  0xFE98: '\u062A',
  0xFE99: '\u062B',
  0xFE9A: '\u062B',
  0xFE9B: '\u062B',
  0xFE9C: '\u062B',
  0xFE9D: '\u062C',
  0xFE9E: '\u062C',
  0xFE9F: '\u062C',
  0xFEA0: '\u062C',
  0xFEA1: '\u062D',
  0xFEA2: '\u062D',
  0xFEA3: '\u062D',
  0xFEA4: '\u062D',
  0xFEA5: '\u062E',
  0xFEA6: '\u062E',
  0xFEA7: '\u062E',
  0xFEA8: '\u062E',
  0xFEA9: '\u062F',
  0xFEAA: '\u062F',
  0xFEAB: '\u0630',
  0xFEAC: '\u0630',
  0xFEAD: '\u0631',
  0xFEAE: '\u0631',
  0xFEAF: '\u0632',
  0xFEB0: '\u0632',
  0xFEB1: '\u0633',
  0xFEB2: '\u0633',
  0xFEB3: '\u0633',
  0xFEB4: '\u0633',
  0xFEB5: '\u0634',
  0xFEB6: '\u0634',
  0xFEB7: '\u0634',
  0xFEB8: '\u0634',
  0xFEB9: '\u0635',
  0xFEBA: '\u0635',
  0xFEBB: '\u0635',
  0xFEBC: '\u0635',
  0xFEBD: '\u0636',
  0xFEBE: '\u0636',
  0xFEBF: '\u0636',
  0xFEC0: '\u0636',
  0xFEC1: '\u0637',
  0xFEC2: '\u0637',
  0xFEC3: '\u0637',
  0xFEC4: '\u0637',
  0xFEC5: '\u0638',
  0xFEC6: '\u0638',
  0xFEC7: '\u0638',
  0xFEC8: '\u0638',
  0xFEC9: '\u0639',
  0xFECA: '\u0639',
  0xFECB: '\u0639',
  0xFECC: '\u0639',
  0xFECD: '\u063A',
  0xFECE: '\u063A',
  0xFECF: '\u063A',
  0xFED0: '\u063A',
  0xFED1: '\u0641',
  0xFED2: '\u0641',
  0xFED3: '\u0641',
  0xFED4: '\u0641',
  0xFED5: '\u0642',
  0xFED6: '\u0642',
  0xFED7: '\u0642',
  0xFED8: '\u0642',
  0xFED9: '\u0643',
  0xFEDA: '\u0643',
  0xFEDB: '\u0643',
  0xFEDC: '\u0643',
  0xFEDD: '\u0644',
  0xFEDE: '\u0644',
  0xFEDF: '\u0644',
  0xFEE0: '\u0644',
  0xFEE1: '\u0645',
  0xFEE2: '\u0645',
  0xFEE3: '\u0645',
  0xFEE4: '\u0645',
  0xFEE5: '\u0646',
  0xFEE6: '\u0646',
  0xFEE7: '\u0646',
  0xFEE8: '\u0646',
  0xFEE9: '\u0647',
  0xFEEA: '\u0647',
  0xFEEB: '\u0647',
  0xFEEC: '\u0647',
  0xFEED: '\u0648',
  0xFEEE: '\u0648',
  0xFEEF: '\u0649',
  0xFEF0: '\u0649',
  0xFEF1: '\u064A',
  0xFEF2: '\u064A',
  0xFEF3: '\u064A',
  0xFEF4: '\u064A',
  0xFEF5: '\u0644\u0622',
  0xFEF6: '\u0644\u0622',
  0xFEF7: '\u0644\u0623',
  0xFEF8: '\u0644\u0623',
  0xFEF9: '\u0644\u0625',
  0xFEFA: '\u0644\u0625',
  0xFEFB: '\u0644\u0627',
  0xFEFC: '\u0644\u0627',
};
