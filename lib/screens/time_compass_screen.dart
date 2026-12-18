import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../models/models.dart';
import '../utils/ui_helper.dart';
import '../widgets/animated_widgets.dart';

class TimeCompassScreen extends StatefulWidget {
  const TimeCompassScreen({super.key});

  @override
  State<TimeCompassScreen> createState() => _TimeCompassScreenState();
}

class _TimeCompassScreenState extends State<TimeCompassScreen> {
  int? _hoveringQuadrant;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Consumer<BudgetProvider>(
        builder: (context, provider, _) {
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.t('Time Compass'),
                      style: GoogleFonts.manrope(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    _buildGlobalSummary(provider),
                  ],
                ),
                Text(
                  context.t('Eisenhower Productivity Matrix'),
                  style: const TextStyle(color: kSubtextColor, fontSize: 14),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      bool isSmall = constraints.maxWidth < 700;
                      if (isSmall) {
                        return ListView(
                          children: [
                            _buildQuadrant(1, 'Do First', 'Urgent & Important', kPrimaryColor, provider),
                            const SizedBox(height: 16),
                            _buildQuadrant(2, 'Schedule', 'Important, Not Urgent', Colors.amber, provider),
                            const SizedBox(height: 16),
                            _buildQuadrant(3, 'Delegate', 'Urgent, Not Important', Colors.orangeAccent, provider),
                            const SizedBox(height: 16),
                            _buildQuadrant(4, 'Eliminate', 'Neither', Colors.redAccent, provider),
                          ],
                        );
                      }
                      
                      return GridView.count(
                        crossAxisCount: 2,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: (constraints.maxWidth / 2) / (constraints.maxHeight / 2),
                        children: [
                          _buildQuadrant(1, 'Do First', 'Urgent & Important', kPrimaryColor, provider),
                          _buildQuadrant(2, 'Schedule', 'Important, Not Urgent', Colors.amber, provider),
                          _buildQuadrant(3, 'Delegate', 'Urgent, Not Important', Colors.orangeAccent, provider),
                          _buildQuadrant(4, 'Eliminate', 'Neither', Colors.redAccent, provider),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildGlobalSummary(BudgetProvider provider) {
    int total = provider.timeTasks.length;
    int done = provider.timeTasks.where((t) => t.isDone).length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: kPrimaryColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kPrimaryColor.withOpacity(0.3)),
      ),
      child: Text(
        '${context.t('Productivity')}: $done/$total',
        style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Widget _buildQuadrant(int index, String title, String subtitle, Color accentColor, BudgetProvider provider) {
    final tasks = provider.tasksByQuadrant(index);
    final doneCount = tasks.where((t) => t.isDone).length;
    final totalCount = tasks.length;
    final isHovering = _hoveringQuadrant == index;

    return DragTarget<TimeTask>(
      onWillAcceptWithDetails: (details) => details.data.quadrant != index,
      onAcceptWithDetails: (details) {
        provider.moveTimeTaskQuadrant(details.data, index);
        setState(() => _hoveringQuadrant = null);
      },
      onMove: (_) {
        if (_hoveringQuadrant != index) {
          setState(() => _hoveringQuadrant = index);
        }
      },
      onLeave: (_) {
        setState(() => _hoveringQuadrant = null);
      },
      builder: (context, candidateData, rejectedData) {
        return AnimatedEntry(
          delay: Duration(milliseconds: index * 100),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isHovering ? kPrimaryColor : accentColor.withOpacity(0.2),
                width: isHovering ? 2 : 1,
              ),
              boxShadow: [
                if (isHovering)
                  BoxShadow(
                    color: kPrimaryColor.withOpacity(0.4),
                    blurRadius: 15,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Column(
                children: [
                  _buildQuadrantHeader(index, title, subtitle, accentColor, doneCount, totalCount, provider),
                  Expanded(
                    child: tasks.isEmpty
                        ? _buildEmptyState(context.t('No tasks here'))
                        : ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: tasks.length,
                            itemBuilder: (context, i) => AnimatedEntry(
                              delay: Duration(milliseconds: i * 50),
                              child: _buildTaskCard(tasks[i], accentColor, provider),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuadrantHeader(int index, String title, String subtitle, Color accentColor, int done, int total, BudgetProvider provider) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: accentColor.withOpacity(0.05),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Q$index',
              style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t(title),
                  style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                ),
                Text(
                  context.t(subtitle),
                  style: const TextStyle(color: kSubtextColor, fontSize: 10),
                ),
              ],
            ),
          ),
          Text(
            '$done/$total',
            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(Icons.add_circle_outline, color: accentColor, size: 20),
            onPressed: () => _showAddTaskDialog(index, provider),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(TimeTask task, Color accentColor, BudgetProvider provider) {
    return LongPressDraggable<TimeTask>(
      data: task,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          width: 250,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: kSurfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kPrimaryColor),
          ),
          child: Text(task.title, style: const TextStyle(color: Colors.white)),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: _taskListTile(task, accentColor, provider),
      ),
      child: _taskListTile(task, accentColor, provider),
    );
  }

  Widget _taskListTile(TimeTask task, Color accentColor, BudgetProvider provider) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: kBgColor.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: Checkbox(
          value: task.isDone,
          activeColor: accentColor,
          side: BorderSide(color: accentColor.withOpacity(0.5)),
          onChanged: (_) => provider.toggleTimeTaskDone(task),
        ),
        title: PrivacyValue(
          id: 'task_${task.id}',
          value: task.title,
          style: TextStyle(
            color: task.isDone ? kSubtextColor : Colors.white,
            decoration: task.isDone ? TextDecoration.lineThrough : null,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: task.note.isNotEmpty
            ? PrivacyValue(
                id: 'task_note_${task.id}',
                value: task.note,
                style: const TextStyle(color: kSubtextColor, fontSize: 11),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (task.quadrant == 3)
              IconButton(
                icon: const Icon(Icons.share, color: Colors.greenAccent, size: 16),
                onPressed: () => _shareToWhatsApp(task),
                tooltip: 'Delegate via WhatsApp',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 16),
              onPressed: () => provider.deleteTimeTask(task.id!),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Text(
        message,
        style: const TextStyle(color: kSubtextColor, fontSize: 11, fontStyle: FontStyle.italic),
      ),
    );
  }

  Future<void> _shareToWhatsApp(TimeTask task) async {
    final text = 'Boss, delegating this task to you:\n\n*${task.title}*\n${task.note}\n\nPlease update me when done.';
    final url = 'https://wa.me/?text=${Uri.encodeComponent(text)}';
    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  void _showAddTaskDialog(int quadrant, BudgetProvider provider) {
    final titleController = TextEditingController();
    final noteController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(context.t('Add Task to Q{0}').replaceAll('{0}', quadrant.toString()), style: const TextStyle(color: kPrimaryColor)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              style: const TextStyle(color: Colors.white),
              decoration: UIHelper.inputDecoration(context.t('Task Title'), Icons.title),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: noteController,
              style: const TextStyle(color: Colors.white),
              decoration: UIHelper.inputDecoration(context.t('Brief Note'), Icons.note),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
            onPressed: () {
              if (titleController.text.trim().isNotEmpty) {
                Navigator.pop(context);
                provider.addTimeTask(titleController.text.trim(), noteController.text.trim(), quadrant);
              }
            },
            child: Text(context.t('Save Task'), style: const TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }
}
