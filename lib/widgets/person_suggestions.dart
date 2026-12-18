import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';

/// Names the user already deals with that match what's being typed, so the same person isn't saved under two
/// spellings. Typing one of a person's other names (a company, a nickname) suggests their main name.
class PersonSuggestions extends StatelessWidget {
  final String query;
  final ValueChanged<String> onPick;
  const PersonSuggestions({super.key, required this.query, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final q = BudgetProvider.normName(query);
    final matches = provider.suggestPeople(query).where((n) => BudgetProvider.normName(n) != q).toList();
    final main = provider.contactFor(query)?.name;
    if (matches.isEmpty && main == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (main != null && BudgetProvider.normName(main) != q)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              const Icon(Icons.link_rounded, size: 14, color: kPrimaryColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(context.t('people_same_as').replaceAll('{0}', main),
                    style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        if (matches.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in matches)
              ActionChip(
                avatar: const Icon(Icons.person_rounded, size: 14, color: kPrimaryColor),
                label: Text(n),
                onPressed: () => onPick(n),
                backgroundColor: kPrimaryColor.withOpacity(0.06),
                side: BorderSide(color: kPrimaryColor.withOpacity(0.3)),
                labelStyle: const TextStyle(color: kTextColor, fontSize: 12),
                visualDensity: VisualDensity.compact,
              ),
          ]),
      ]),
    );
  }
}
