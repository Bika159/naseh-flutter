import 'package:flutter/material.dart';
import '../theme.dart';

bool nasehIsArabic(String text) => RegExp(r'[\u0600-\u06FF]').hasMatch(text);

/// Renders the small Markdown subset Naseh uses: headings, bullets, numbered items,
/// **bold**, and pipe tables. Text stays selectable.
class NasehMessage extends StatelessWidget {
  final String text;
  final Color color;
  final double fontSize;

  const NasehMessage({super.key, required this.text, this.color = Colors.white, this.fontSize = 14});

  @override
  Widget build(BuildContext context) {
    final dir = nasehIsArabic(text) ? TextDirection.rtl : TextDirection.ltr;
    final blocks = <Widget>[];
    final lines = text.replaceAll('\r', '').split('\n');

    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        if (blocks.isNotEmpty) blocks.add(SizedBox(height: fontSize * 0.5));
        i++;
        continue;
      }
      if (line.startsWith('|')) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final row = lines[i].trim();
          if (!RegExp(r'^\|[\s:\-|]+\|?$').hasMatch(row)) {
            final cells = row.split('|');
            rows.add(cells.sublist(1, row.endsWith('|') ? cells.length - 1 : cells.length).map((c) => c.trim()).toList());
          }
          i++;
        }
        if (rows.isNotEmpty) blocks.add(_table(rows, dir));
        continue;
      }
      if (RegExp(r'^-{3,}$').hasMatch(line)) {
        blocks.add(Divider(color: Colors.white.withOpacity(0.1), height: fontSize));
        i++;
        continue;
      }
      final heading = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(line);
      if (heading != null) {
        blocks.add(Padding(
          padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : 6, bottom: 4),
          child: _rich(heading.group(1)!, fontSize + 1.5, FontWeight.w800, dir, color: kPrimaryColor),
        ));
        i++;
        continue;
      }
      final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(line);
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(line);
      if (bullet != null || numbered != null) {
        final marker = numbered != null ? '${numbered.group(1)}.' : null;
        final body = numbered != null ? numbered.group(2)! : bullet!.group(1)!;
        blocks.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            textDirection: dir,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: fontSize * 1.4,
                child: marker != null
                    ? Text(marker, textDirection: dir, style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w800, fontSize: fontSize))
                    : Padding(
                        padding: EdgeInsets.only(top: fontSize * 0.55),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: kPrimaryColor, shape: BoxShape.circle)),
                        ),
                      ),
              ),
              Expanded(child: _rich(body, fontSize, FontWeight.w400, dir)),
            ],
          ),
        ));
        i++;
        continue;
      }
      blocks.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _rich(line, fontSize, FontWeight.w400, dir),
      ));
      i++;
    }

    return SelectionArea(
      child: Directionality(
        textDirection: dir,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: blocks,
        ),
      ),
    );
  }

  Widget _rich(String s, double size, FontWeight weight, TextDirection dir, {Color? color, bool wrap = true}) {
    final spans = <TextSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*');
    var last = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > last) spans.add(TextSpan(text: s.substring(last, m.start)));
      spans.add(TextSpan(text: m.group(1), style: TextStyle(fontWeight: FontWeight.w800, color: color ?? Colors.white)));
      last = m.end;
    }
    if (last < s.length) spans.add(TextSpan(text: s.substring(last)));
    return Text.rich(
      TextSpan(
        children: spans.map((sp) => TextSpan(text: sp.text?.replaceAll(RegExp(r'(?<!\*)\*(?!\*)'), ''), style: sp.style)).toList(),
      ),
      textDirection: dir,
      textAlign: TextAlign.start,
      softWrap: wrap,
      style: TextStyle(color: color ?? this.color, fontSize: size, fontWeight: weight, height: 1.6),
    );
  }

  Widget _table(List<List<String>> rows, TextDirection dir) {
    final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Directionality(
            textDirection: dir,
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                for (var r = 0; r < rows.length; r++)
                  TableRow(
                    decoration: BoxDecoration(
                      color: r == 0
                          ? kPrimaryColor.withOpacity(0.12)
                          : (r.isEven ? Colors.white.withOpacity(0.025) : Colors.transparent),
                      border: r == 0 ? null : Border(top: BorderSide(color: Colors.white.withOpacity(0.05))),
                    ),
                    children: [
                      for (var c = 0; c < cols; c++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          child: _rich(
                            c < rows[r].length ? rows[r][c] : '',
                            fontSize - 1,
                            r == 0 ? FontWeight.w800 : FontWeight.w400,
                            dir,
                            color: r == 0 ? kPrimaryColor : null,
                            wrap: false,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
