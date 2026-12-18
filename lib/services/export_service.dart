import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:universal_html/html.dart' as html;
import 'package:arabic_reshaper/arabic_reshaper.dart';
import '../models/models.dart';
import 'package:intl/intl.dart';

class ExportService {
  /// Advanced Visual Bidi Reordering for LTR Engines (like PDF)
  static String _fixAr(String text) {
    if (text.isEmpty) return text;
    
    // Split into lines to preserve top-to-bottom order
    final lines = text.split('\n');
    final processedLines = lines.map((line) {
      if (line.trim().isEmpty) return line;
      
      // 1. Reshape to join letters correctly
      final reshaped = ArabicReshaper().reshape(line);
      
      // 2. Fragment into segments of Arabic vs Non-Arabic content
      // Groups Arabic blocks together and Non-Arabic (numbers, spaces, English) together.
      final segments = <String>[];
      final regex = RegExp(r'([\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]+)|([^\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]+)');
      final matches = regex.allMatches(reshaped);
      
      for (final m in matches) {
        String segment = m.group(0)!;
        // 3. For Arabic segments, reverse the characters (for LTR render engine)
        if (RegExp(r'[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]').hasMatch(segment)) {
          segment = segment.split('').reversed.join('');
        }
        segments.add(segment);
      }
      
      // 4. Reverse the order of segments to achieve visual RTL order in the LTR engine
      // This ensures mixed content like "سداد 100 USD" renders correctly.
      return segments.reversed.join('');
    }).toList();
    
    return processedLines.join('\n');
  }

  static bool _startsWithArabic(String text) {
    if (text.trim().isEmpty) return false;
    final firstMatch = RegExp(r'[a-zA-Z\u0600-\u06FF]').firstMatch(text);
    if (firstMatch != null) {
      final char = firstMatch.group(0)!;
      return RegExp(r'[\u0600-\u06FF]').hasMatch(char);
    }
    return false;
  }

  static Future<void> exportToPDF({
    required String personName,
    required List<Debt> debts,
    required double total,
    required String type, // Owed to Me or Money I Owe
    required bool isAr,
  }) async {
    final pdf = pw.Document();
    
    // Fetch fonts for Arabic support
    final font = await PdfGoogleFonts.cairoRegular();
    final boldFont = await PdfGoogleFonts.cairoBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        build: (context) => [
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('BudgetAI', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.green800)),
                  pw.Text(isAr ? _fixAr('كشف حساب الديون') : 'Debt Statement', style: pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                ],
              ),
              pw.Text(DateFormat('dd/MM/yyyy').format(DateTime.now()), style: const pw.TextStyle(fontSize: 12)),
            ],
          ),
          pw.SizedBox(height: 30),

          // Person Details
          pw.Container(
            padding: const pw.EdgeInsets.all(15),
            decoration: const pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(isAr ? _fixAr('الاسم:') : 'Name:', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600)),
                    pw.Text(_fixAr(personName), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(isAr ? _fixAr('النوع:') : 'Type:', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600)),
                    pw.Text(_fixAr(type), style: pw.TextStyle(fontSize: 14)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 25),

          // Table
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
            columnWidths: {
              0: const pw.FixedColumnWidth(30),
              1: const pw.FixedColumnWidth(90),
              2: const pw.FixedColumnWidth(95),
              3: const pw.FixedColumnWidth(90),
              4: const pw.FlexColumnWidth(1),
            },
            children: [
              // Header Row
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
                children: (isAr 
                  ? ['#', 'التاريخ', 'المبلغ', 'تاريخ السداد', 'السبب']
                  : ['#', 'Date', 'Amount', 'Due Date', 'Reason']
                ).map((h) => pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Center(child: pw.Text(isAr ? _fixAr(h) : h, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10))),
                )).toList(),
              ),
              // Data Rows
              ...debts.asMap().entries.map((entry) {
                final index = entry.key;
                final d = entry.value;
                final rowColor = index.isOdd ? PdfColors.grey50 : PdfColors.white;
                
                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: rowColor),
                  children: [
                    _buildCell('${index + 1}', isAr: false),
                    _buildCell(DateFormat('dd/MM/yyyy').format(d.createdAt), isAr: false),
                    _buildCell('${d.amount.toStringAsFixed(2)} EGP', isAr: false),
                    _buildCell(isAr ? _fixAr(d.dueDate) : d.dueDate, isAr: isAr),
                    _buildCell(d.note != null ? _fixAr(d.note!) : '-', isAr: isAr),
                  ],
                );
              }),
            ],
          ),
          
          pw.SizedBox(height: 30),

          // Footer Total
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pw.Container(
                width: 200,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.blueGrey900, width: 2),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(isAr ? _fixAr('الإجمالي الكلي') : 'Grand Total', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                    pw.Divider(color: PdfColors.grey300),
                    pw.Text('${total.toStringAsFixed(2)} EGP', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) => pdf.save(),
      name: '${personName}_Statement.pdf',
    );
  }

  static pw.Widget _buildCell(String text, {required bool isAr, pw.Alignment? align}) {
    // Smart Directionality for Visual Engine
    final bool startsWithArabic = isAr && _startsWithArabic(text);
    
    // For our Visual Bidi engine, we use LTR direction (because we pre-reordered it)
    // but right-align it for the professional look.
    final alignment = align ?? (startsWithArabic ? pw.Alignment.centerRight : pw.Alignment.centerLeft);
    final textAlign = startsWithArabic ? pw.TextAlign.right : pw.TextAlign.left;

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: pw.Container(
        alignment: alignment,
        child: pw.Text(
          text,
          style: const pw.TextStyle(fontSize: 9),
          textDirection: pw.TextDirection.ltr, // Visual order is already handled
          textAlign: textAlign,
        ),
      ),
    );
  }

  static Future<void> exportToExcel({
    required String personName,
    required List<Debt> debts,
    required bool isAr,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = isAr ? 'AccountStatement' : 'DebtStatement';
    
    // Fix: Rename the default first sheet instead of creating a second one
    final defaultSheetName = excel.sheets.keys.first;
    excel.rename(defaultSheetName, sheetName);
    final sheet = excel[sheetName];

    // Headers
    final headers = isAr 
        ? ['#', 'تاريخ الإنشاء', 'المبلغ (جنيه)', 'تاريخ السداد', 'السبب/الملاحظات']
        : ['#', 'Created Date', 'Amount (EGP)', 'Due Date', 'Reason/Note'];

    for (var i = 0; i < headers.length; i++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = headers[i];
    }

    // Data
    for (int i = 0; i < debts.length; i++) {
        final d = debts[i];
        final rowIndex = i + 1;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = i + 1;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = DateFormat('yyyy-MM-dd HH:mm').format(d.createdAt);
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = d.amount;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = d.dueDate;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rowIndex)).value = d.note ?? '';
    }

    final bytes = excel.save();
    if (bytes == null) return;

    final fileName = '${personName}_statement.xlsx';
    await _saveFile(bytes, fileName);
  }

  static Future<void> exportAggregateSummaryPDF({
    required String title,
    required Map<String, List<Debt>> groupedData,
    required double totalOutstanding,
    required bool isAr,
  }) async {
    final pdf = pw.Document();
    final font = await PdfGoogleFonts.cairoRegular();
    final boldFont = await PdfGoogleFonts.cairoBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        build: (context) => [
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('BudgetAI', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.green800)),
                  pw.Text(_fixAr(title), style: pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                ],
              ),
              pw.Text(DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()), style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
          pw.SizedBox(height: 30),

          // High Level Summary
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              color: PdfColors.blueGrey50,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
              border: pw.Border.all(color: PdfColors.blueGrey100),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(isAr ? _fixAr('عدد المدينين/الدائنين') : 'Total People', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600)),
                    pw.Text('${groupedData.length}', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(isAr ? _fixAr('إجمالي المبلغ المستحق') : 'Total Outstanding', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600)),
                    pw.Text('${totalOutstanding.toStringAsFixed(2)} EGP', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 30),

          // Summary Table
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FixedColumnWidth(40),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(1.5),
            },
            children: [
              // Header
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
                children: (isAr 
                  ? ['#', 'الاسم', 'السجلات', 'الإجمالي']
                  : ['#', 'Name', 'Records', 'Total Amount']
                ).map((h) => pw.Padding(
                  padding: const pw.EdgeInsets.all(10),
                  child: pw.Center(child: pw.Text(isAr ? _fixAr(h) : h, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 11))),
                )).toList(),
              ),
              // Data
              ...groupedData.entries.toList().asMap().entries.map((entry) {
                final idx = entry.key;
                final personName = entry.value.key;
                final records = entry.value.value;
                final total = records.fold(0.0, (s, d) => s + d.amount);
                
                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: idx.isOdd ? PdfColors.grey50 : PdfColors.white),
                  children: [
                    _buildCell('${idx + 1}', isAr: false, align: pw.Alignment.center),
                    _buildCell(_fixAr(personName), isAr: isAr),
                    _buildCell('${records.length}', isAr: false, align: pw.Alignment.center),
                    _buildCell('${total.toStringAsFixed(2)} EGP', isAr: false, align: pw.Alignment.centerRight),
                  ],
                );
              }),
            ],
          ),
          
          pw.SizedBox(height: 40),
          pw.Divider(color: PdfColors.grey300),
          pw.Footer(
            margin: const pw.EdgeInsets.only(top: 10),
            padding: const pw.EdgeInsets.all(5),
            leading: pw.Text('BudgetAI Financial Report', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500)),
            trailing: pw.Text('Generated by Naseh Smart Advisor', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500)),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) => pdf.save(),
      name: '${title.replaceAll(' ', '_')}_Summary.pdf',
    );
  }

  static Future<void> exportAggregateSummaryExcel({
    required String title,
    required Map<String, List<Debt>> groupedData,
    required bool isAr,
  }) async {
    final excel = Excel.createExcel();
    final sheetName = isAr ? 'Summary' : 'Summary';
    
    final defaultSheetName = excel.sheets.keys.first;
    excel.rename(defaultSheetName, sheetName);
    final sheet = excel[sheetName];

    // Headers
    final headers = isAr 
        ? ['#', 'الاسم', 'عدد السجلات', 'إجمالي المبلغ (جنيه)']
        : ['#', 'Person Name', 'Record Count', 'Total Amount (EGP)'];

    for (var i = 0; i < headers.length; i++) {
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0)).value = headers[i];
    }

    // Data
    int rowIndex = 1;
    groupedData.forEach((name, records) {
        final total = records.fold(0.0, (s, d) => s + d.amount);
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex)).value = rowIndex;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rowIndex)).value = name;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rowIndex)).value = records.length;
        sheet.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rowIndex)).value = total;
        rowIndex++;
    });

    final bytes = excel.save();
    if (bytes == null) return;

    await _saveFile(bytes, '${title.replaceAll(' ', '_')}_summary.xlsx');
  }

  static Future<void> _saveFile(List<int> bytes, String fileName) async {
    if (kIsWeb) {
      final blob = html.Blob([bytes]);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute("download", fileName)
        ..click();
      html.Url.revokeObjectUrl(url);
    } else {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/$fileName');
      await file.writeAsBytes(bytes);
    }
  }
}
