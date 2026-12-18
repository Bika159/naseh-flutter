import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;

/// Exports data as a UTF-8 CSV file and triggers a browser download.
class CsvExportService {
  /// [headers] — column names row
  /// [rows]    — list of row data (each row is a list of values)
  /// [fileName] — downloaded file name (without extension)
  static void exportCsv({
    required List<String> headers,
    required List<List<dynamic>> rows,
    required String fileName,
  }) {
    final buffer = StringBuffer();

    // BOM for Excel Arabic support
    buffer.write('\uFEFF');

    // Header row
    buffer.writeln(_encodeRow(headers));

    // Data rows
    for (final row in rows) {
      buffer.writeln(_encodeRow(row.map((e) => e.toString()).toList()));
    }

    final bytes = utf8.encode(buffer.toString());
    final blob = html.Blob([bytes], 'text/csv;charset=utf-8;');
    final url = html.Url.createObjectUrlFromBlob(blob);

    final anchor = html.AnchorElement(href: url)
      ..setAttribute('download', '$fileName.csv')
      ..click();

    html.Url.revokeObjectUrl(url);
  }

  static String _encodeRow(List<String> values) {
    return values.map((v) {
      // Wrap in quotes if contains comma, newline or quote
      final escaped = v.replaceAll('"', '""');
      return '"$escaped"';
    }).join(',');
  }
}

/// A quick helper to show a snackbar when export is triggered
void showExportSnackbar(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: const Row(
        children: [
          Icon(Icons.file_download_done, color: Colors.black),
          SizedBox(width: 10),
          Text('تم تصدير الملف بنجاح', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        ],
      ),
      backgroundColor: const Color(0xFFB5FF6D),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      duration: const Duration(seconds: 3),
    ),
  );
}
