import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/date_helper.dart';
import '../utils/csv_export_service.dart';
import '../utils/transaction_text.dart';
import '../widgets/date_filter_bar.dart';
import '../widgets/animated_widgets.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _searchQuery = '';
  DateFilterState _filter = const DateFilterState();
  int _maxCount = 15;

  @override
  Widget build(BuildContext context) {
    final transactions = Provider.of<BudgetProvider>(context).transactions;

    final filteredTransactions = transactions.where((t) {
      final matchesDate   = _filter.matches(t.timestamp);
      final q = _searchQuery.toLowerCase();
      final matchesSearch = q.isEmpty ||
          t.action.toLowerCase().contains(q) ||
          t.entityName.toLowerCase().contains(q) ||
          t.note.toLowerCase().contains(q) ||
          t.transactionId.toLowerCase().contains(q);
      return matchesDate && matchesSearch;
    }).toList();

    final displayedTransactions = filteredTransactions.take(_maxCount).toList();

    final isMobile = MediaQuery.of(context).size.width < 800;
    return Padding(
      padding: EdgeInsets.all(isMobile ? 16.0 : 32.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Text(context.t('Transaction History'),
                    style: TextStyle(fontSize: isMobile ? 20 : 28, fontWeight: FontWeight.bold)),
              ),
              // Export button
              TextButton.icon(
                onPressed: () => _exportCsv(filteredTransactions),
                icon: const Icon(Icons.download_rounded, size: 18, color: kPrimaryColor),
                label: isMobile ? const SizedBox.shrink() : Text(context.t('Export Excel'),
                    style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                style: TextButton.styleFrom(
                  backgroundColor: kPrimaryColor.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // ── Date Filter Bar ─────────────────────────────────────────────
          DateFilterBar(
            filter: _filter,
            onChanged: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 12),

          // ── Search ──────────────────────────────────────────────────────
          TextField(
            decoration: InputDecoration(
              hintText: context.t('Search transactions...'),
              prefixIcon: const Icon(Icons.search, color: kSubtextColor),
              filled: true,
              fillColor: kSurfaceColor,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
          const SizedBox(height: 6),

          // ── Result count ────────────────────────────────────────────────
          Text(
            '${filteredTransactions.length} ${context.t('records')}',
            style: const TextStyle(color: kSubtextColor, fontSize: 12),
          ),
          const SizedBox(height: 12),

          // ── List ────────────────────────────────────────────────────────
          Expanded(
            child: filteredTransactions.isEmpty
                ? EmptyStateWidget(
                    icon: Icons.receipt_long_outlined,
                    title: context.t('No transactions found.'),
                    subtitle: context.t('Your activity will appear here.'),
                  )
                : ListView.builder(
                    itemCount: displayedTransactions.length + (filteredTransactions.length > _maxCount ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == displayedTransactions.length) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: TextButton(
                              onPressed: () => setState(() => _maxCount += 30),
                              child: Text(context.t('Read More'), style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        );
                      }

                      final tx = displayedTransactions[index];
                      final d = tx.timestamp;
                      final ampm = d.hour >= 12 ? 'PM' : 'AM';
                      final hr = d.hour > 12
                          ? d.hour - 12
                          : (d.hour == 0 ? 12 : d.hour);
                      final dateStr =
                          '${formatDate(d)} $hr:${d.minute.toString().padLeft(2, '0')} $ampm';

                      IconData icon;
                      Color color;
                      if (tx.action.contains('Add')) {
                        icon = Icons.add_circle;
                        color = Colors.greenAccent;
                      } else if (tx.action.contains('Delete')) {
                        icon = Icons.remove_circle;
                        color = Colors.redAccent;
                      } else if (tx.action.contains('Update')) {
                        icon = Icons.edit;
                        color = Colors.blueAccent;
                      } else {
                        icon = Icons.monetization_on;
                        color = Colors.purpleAccent;
                      }

                      return AnimatedEntry(
                        delay: Duration(milliseconds: 30 + (index % 15) * 40),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                              color: kSurfaceColor,
                              borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.2),
                                child: Icon(icon, color: color)),
                            title: Text(
                              '${context.t(tx.action)}: ${transactionText(context, tx)}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${tx.transactionId} • $dateStr',
                                    style: const TextStyle(
                                        color: kSubtextColor, fontSize: 11)),
                                if (tx.note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4.0),
                                    child: Text(
                                      tx.note,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.amberAccent,
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                            trailing: Text(
                              '${tx.amount.toStringAsFixed(0)} EGP',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            onTap: () => _showDetail(context, tx, icon, color, dateStr),
                          ),
                        ),
                      );
                    },
                  ),
          )
        ],
      ),
    );
  }

  void _exportCsv(List<dynamic> txs) {
    CsvExportService.exportCsv(
      fileName: 'transaction_history_${DateTime.now().millisecondsSinceEpoch}',
      headers: ['ID', 'Date', 'Action', 'Entity', 'Person', 'Wallet', 'Amount (EGP)', 'Note'],
      rows: txs.map((tx) => [
        tx.transactionId,
        tx.timestamp.toLocal().toString().substring(0, 16),
        tx.action,
        tx.entityName,
        tx.personName,
        tx.walletSource,
        tx.amount.toStringAsFixed(2),
        tx.note,
      ]).toList(),
    );
    showExportSnackbar(context);
  }

  void _showDetail(BuildContext context, dynamic tx, IconData icon, Color color, String dateStr) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 10),
            Text(context.t('Transaction Details'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row(context.t('ID'), tx.transactionId, isHighlight: true),
              const SizedBox(height: 12),
              _row(context.t('Date'), dateStr),
              const SizedBox(height: 12),
              _row(context.t('Action'), context.t(tx.action)),
              if (tx.personName.isNotEmpty) ...[
                const SizedBox(height: 12),
                _row(context.t('Person / Entity'), tx.personName,
                    highlightColor: Colors.cyanAccent),
              ],
              const SizedBox(height: 12),
              _row(context.t('Target'), tx.entityName),
              if (tx.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                _row(context.t('Reason / Note'), tx.note,
                    highlightColor: Colors.amberAccent),
              ],
              const SizedBox(height: 12),
              _row(context.t('Source / Wallet'), tx.walletSource,
                  highlightColor: Colors.blueAccent),
              const SizedBox(height: 12),
              _row(context.t('Amount'), '${tx.amount.toStringAsFixed(2)} EGP',
                  highlightColor: kPrimaryColor),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.t('Close'),
                  style: const TextStyle(color: Colors.white70))),
        ],
      ),
    );
  }

  Widget _row(String label, String value,
      {bool isHighlight = false, Color? highlightColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
            width: 100,
            child: Text(label,
                style: const TextStyle(
                    color: kSubtextColor, fontWeight: FontWeight.bold))),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: highlightColor ??
                  (isHighlight ? Colors.amberAccent : Colors.white),
              fontWeight: isHighlight || highlightColor != null
                  ? FontWeight.bold
                  : FontWeight.normal,
              fontSize: 16,
            ),
          ),
        ),
      ],
    );
  }
}
