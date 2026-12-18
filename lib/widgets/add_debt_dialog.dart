import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../utils/ui_helper.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme.dart';
import '../widgets/shaking_widget.dart';
import 'person_suggestions.dart';
import 'time_12h_picker.dart';
import '../utils/date_helper.dart';
import '../utils/ui_helper.dart';

class AddDebtDialog extends StatefulWidget {
  final String debtType; // 'receivable' or 'payable'
  final Debt? existingDebt; // kept for backward compat (edit mode)
  final String? initialPerson;
  const AddDebtDialog({super.key, required this.debtType, this.existingDebt, this.initialPerson});

  @override
  State<AddDebtDialog> createState() => _AddDebtDialogState();
}

class _AddDebtDialogState extends State<AddDebtDialog> {
  // Step: 0 = person selection, 1 = record details
  int _step = 0;

  // Person step
  bool _isNewPerson = false;
  String? _selectedExistingPerson;
  final TextEditingController _newPersonCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // Record details step
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  DateTime? _selectedDueDate;
  TimeOfDay? _dueTime; // optional hour on the due date; the Telegram bot reminds before it
  bool _isFlexible = false;
  int _personShake = 0;
  int _amountShake = 0;
  bool _personErr = false;
  bool _amountErr = false;

  @override
  void initState() {
    super.initState();
    // Edit mode: go straight to details with prefilled data
    if (widget.existingDebt != null) {
      _step = 1;
      _isNewPerson = true;
      _newPersonCtrl.text = widget.existingDebt!.person;
      _amountCtrl.text = widget.existingDebt!.amount.toString();
      _noteCtrl.text = widget.existingDebt!.note ?? '';
      final due = widget.existingDebt!.dueDate;
      if (due == 'Flexible' || due.isEmpty) {
        _isFlexible = true;
      } else {
        _selectedDueDate = DateTime.tryParse(due);
        final t = widget.existingDebt!.dueTime?.split(':');
        if (t != null && t.length == 2) _dueTime = TimeOfDay(hour: int.parse(t[0]), minute: int.parse(t[1]));
      }
    } else if (widget.initialPerson != null) {
      _step = 1;
      // Treat as existing to lock it to this person
      _isNewPerson = false;
      _selectedExistingPerson = widget.initialPerson;
    }
    // Rebuild when the person name field changes (to enable/disable Add Record btn)
    _newPersonCtrl.addListener(() => setState(() {}));
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase());
    });
  }

  @override
  void dispose() {
    _newPersonCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _resolvedPerson {
    if (_isNewPerson) return _newPersonCtrl.text.trim();
    return _selectedExistingPerson ?? '';
  }

  String get _resolvedDueDate {
    if (_isFlexible) return 'Flexible';
    if (_selectedDueDate != null) {
      return '${_selectedDueDate!.year}-${_selectedDueDate!.month.toString().padLeft(2, '0')}-${_selectedDueDate!.day.toString().padLeft(2, '0')}';
    }
    return 'Flexible';
  }

  void _goToDetails(bool isNew, {String? existingName}) {
    setState(() {
      _isNewPerson = isNew;
      _selectedExistingPerson = existingName;
      _step = 1;
    });
  }

  void _submit() {
    final person = _resolvedPerson;
    final amount = double.tryParse(_amountCtrl.text);
    
    setState(() {
      _personErr = person.isEmpty;
      _amountErr = amount == null || amount <= 0;
    });

    if (_personErr) setState(() => _personShake++);
    if (_amountErr) setState(() => _amountShake++);

    if (_personErr || _amountErr) {
      UIHelper.showSimplePopup(context, isSuccess: false, messageKey: 'error_validation');
      return;
    }

    final debt = Debt(
      id: widget.existingDebt?.id,
      person: person,
      amount: amount!,
      dueDate: _resolvedDueDate,
      dueTime: _isFlexible || _selectedDueDate == null || _dueTime == null
          ? null
          : '${_dueTime!.hour.toString().padLeft(2, '0')}:${_dueTime!.minute.toString().padLeft(2, '0')}',
      type: widget.debtType,
      isPaid: widget.existingDebt?.isPaid ?? false,
      note: _noteCtrl.text.isNotEmpty ? _noteCtrl.text : null,
    );

    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final isEditMode = widget.existingDebt != null;
    
    UIHelper.runProcessingAction(
      context, 
      action: () async {
        if (widget.existingDebt == null) {
          await provider.addDebt(debt);
        } else {
          await provider.updateDebt(debt);
        }
        return null;
      }, 
      successKey: isEditMode ? 'Debt Updated' : 'Debt Added'
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDueDate ?? now,
      firstDate: now,
      lastDate: DateTime(now.year + 10),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: kPrimaryColor,
            onPrimary: Colors.black,
            surface: kSurfaceColor,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _selectedDueDate = picked;
        _isFlexible = false;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTime12hPicker(context, initial: _dueTime);
    if (picked != null) setState(() => _dueTime = picked);
  }

  void _confirmDeletePerson(BuildContext context, String name) {
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22),
            const SizedBox(width: 10),
            Text(context.t('Delete Person')),
          ],
        ),
        content: Text(context.t('confirm_delete_person')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () {
              Navigator.pop(dCtx);
              Provider.of<BudgetProvider>(context, listen: false).deletePersonRecords(name, widget.debtType);
              if (_selectedExistingPerson == name) {
                setState(() => _selectedExistingPerson = null);
              }
            },
            child: Text(context.t('Delete')),
          ),
        ],
      ),
    );
  }

  // ─── Step 0: Person Selection ──────────────────────────────────────────────
  Widget _buildPersonStep(BuildContext context, List<String> existingNames) {
    final isAr = Provider.of<LanguageProvider>(context, listen: false).locale == 'ar';
    final filtered = existingNames
        .where((n) => n.toLowerCase().contains(_searchQuery))
        .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Two Option Cards
        Row(
          children: [
            Expanded(
              child: _OptionCard(
                icon: Icons.person_search_rounded,
                label: context.t('Existing Person'),
                color: kPrimaryColor,
                onTap: existingNames.isEmpty ? null : () => setState(() => _isNewPerson = false),
                selected: !_isNewPerson && existingNames.isNotEmpty,
                disabled: existingNames.isEmpty,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _OptionCard(
                icon: Icons.person_add_alt_1_rounded,
                label: context.t('New Person'),
                color: Colors.blueAccent,
                onTap: () => setState(() => _isNewPerson = true),
                selected: _isNewPerson,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Existing person search list
        if (!_isNewPerson && existingNames.isNotEmpty) ...[
          TextField(
            controller: _searchCtrl,
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            decoration: InputDecoration(
              labelText: context.t('Search people...'),
              prefixIcon: const Icon(Icons.search, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(context.t('No people found'),
                          style: const TextStyle(color: kSubtextColor)),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final name = filtered[i];
                      final isSelected = _selectedExistingPerson == name;
                      return ListTile(
                        dense: true,
                        selected: isSelected,
                        selectedTileColor: kPrimaryColor.withOpacity(0.12),
                        leading: CircleAvatar(
                          backgroundColor: kPrimaryColor.withOpacity(0.2),
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : '?',
                            style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(name,
                            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isSelected) const Icon(Icons.check_circle, color: kPrimaryColor, size: 20),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                              onPressed: () => _confirmDeletePerson(context, name),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        ),
                        onTap: () => setState(() => _selectedExistingPerson = name),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(context.t('Add Record')),
              style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _selectedExistingPerson != null
                  ? () => _goToDetails(false, existingName: _selectedExistingPerson)
                  : null,
            ),
          ),
        ],

        // New person text field
        if (_isNewPerson) ...[
          ShakingWidget(
            shakeCount: _personShake,
            child: TextField(
              controller: _newPersonCtrl,
              autofocus: true,
              textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
              decoration: InputDecoration(
                labelText: context.t('Person Name'),
                prefixIcon: const Icon(Icons.person_outline, size: 20),
                enabledBorder: _personErr ? const OutlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)) : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          PersonSuggestions(query: _newPersonCtrl.text, onPick: (n) => _newPersonCtrl.text = n),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(context.t('Add Record')),
              style: ElevatedButton.styleFrom(
                  backgroundColor: _newPersonCtrl.text.trim().isEmpty
                      ? Colors.blueAccent.withOpacity(0.35)
                      : Colors.blueAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _newPersonCtrl.text.trim().isEmpty
                  ? null
                  : () => _goToDetails(true),
            ),
          ),
        ],
      ],
    );
  }

  // ─── Step 1: Record Details ────────────────────────────────────────────────
  Widget _buildDetailsStep(BuildContext context) {
    final isAr = Provider.of<LanguageProvider>(context, listen: false).locale == 'ar';
    final person = _resolvedPerson;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Person chip
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: kPrimaryColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: kPrimaryColor.withOpacity(0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_rounded, size: 18, color: kPrimaryColor),
              const SizedBox(width: 8),
              Text(person,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, color: kPrimaryColor)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Amount
        ShakingWidget(
          shakeCount: _amountShake,
          child: TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: context.t('Amount (EGP)'),
              prefixIcon: const Icon(Icons.monetization_on_outlined, size: 20),
              enabledBorder: _amountErr ? const OutlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)) : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 18),
            onChanged: (v) => setState(() {}),
          ),
        ),
        if (_amountCtrl.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8.0, left: 4),
            child: Consumer<BudgetProvider>(
              builder: (context, provider, _) => Text(
                '≈ ${provider.formatValue(double.tryParse(_amountCtrl.text) ?? 0, forceEgp: false)}',
                style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
        const SizedBox(height: 12),
        // Due Date row
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white24),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.calendar_today_outlined, size: 20, color: kPrimaryColor),
                title: Text(
                  _isFlexible
                      ? context.t('Flexible')
                      : (_selectedDueDate != null
                          ? formatDate(_selectedDueDate!)
                          : context.t('Select due date')),
                  style: TextStyle(
                      color: _selectedDueDate != null || _isFlexible
                          ? kTextColor
                          : kSubtextColor),
                ),
                trailing: const Icon(Icons.chevron_right, color: kSubtextColor),
                onTap: _pickDate,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              if (_selectedDueDate != null && !_isFlexible) ...[
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(Icons.schedule_rounded, size: 20, color: kPrimaryColor),
                  title: Text(
                    _dueTime == null ? context.t('debt_time_optional') : formatTime12h(context, _dueTime!),
                    style: TextStyle(color: _dueTime == null ? kSubtextColor : kTextColor),
                  ),
                  subtitle: Text(
                    context.t(_dueTime == null ? 'debt_time_hint_none' : 'debt_time_hint_set'),
                    style: const TextStyle(fontSize: 11, color: kSubtextColor),
                  ),
                  trailing: _dueTime == null
                      ? const Icon(Icons.chevron_right, color: kSubtextColor)
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18, color: kSubtextColor),
                          onPressed: () => setState(() => _dueTime = null),
                        ),
                  onTap: _pickTime,
                ),
              ],
              const Divider(height: 1, color: Colors.white12),
              SwitchListTile(
                value: _isFlexible,
                activeColor: kPrimaryColor,
                title: Text(context.t('Flexible'),
                    style: const TextStyle(fontSize: 14, color: kSubtextColor)),
                onChanged: (val) {
                  setState(() {
                    _isFlexible = val;
                    if (val) _selectedDueDate = null;
                  });
                },
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Note
        TextField(
          controller: _noteCtrl,
          maxLines: 2,
          textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
          decoration: InputDecoration(
            labelText: context.t('Reason / Note (Optional)'),
            prefixIcon: const Icon(Icons.notes_outlined, size: 20),
            hintText: context.t('e.g. for rent, school fees...'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditMode = widget.existingDebt != null;
    final existingNames = Provider.of<BudgetProvider>(context, listen: false)
        .existingPersonNames(widget.debtType);

    final isAr = Provider.of<LanguageProvider>(context, listen: false).locale == 'ar';

    String title;
    if (isEditMode) {
      title = context.t('Edit Debt');
    } else if (_step == 0) {
      title = widget.debtType == 'receivable'
          ? context.t('Add Debt Owed To You')
          : context.t('Add Debt You Owe');
    } else {
      title = context.t('Add Record');
    }

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Row(
          children: [
            if (_step == 1 && !isEditMode && widget.initialPerson == null)
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                onPressed: () => setState(() {
                  _step = 0;
                  _selectedExistingPerson = null;
                }),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            if (_step == 1 && !isEditMode && widget.initialPerson == null) const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 18))),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: _step == 0
                ? _buildPersonStep(context, existingNames)
                : _buildDetailsStep(context),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.t('Cancel'),
                style: const TextStyle(color: Colors.white)),
          ),
          if (_step == 1)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
              onPressed: _submit,
              child: Text(isEditMode ? context.t('Save') : context.t('Add Debt')),
            ),
        ],
      ),
    );
  }
}

// ─── Helper Widget: Option Card ─────────────────────────────────────────────
class _OptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool selected;
  final bool disabled;

  const _OptionCard({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
    this.selected = false,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: disabled ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          decoration: BoxDecoration(
            color: selected
                ? color.withOpacity(0.15)
                : (disabled ? Colors.white.withOpacity(0.03) : Colors.white.withOpacity(0.05)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : (disabled ? Colors.white12 : Colors.white24),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon,
                  color: disabled ? Colors.white24 : (selected ? color : Colors.white54),
                  size: 32),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: disabled ? Colors.white24 : (selected ? color : Colors.white70),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
