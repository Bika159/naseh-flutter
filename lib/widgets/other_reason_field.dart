import 'package:flutter/material.dart';
import '../providers/language_provider.dart';

/// Required "reason" input shown whenever the user picks the "Other" category,
/// so every entry is explained and Naseh can answer questions about it later.
class OtherReasonField extends StatelessWidget {
  final bool visible;
  final TextEditingController controller;

  const OtherReasonField({super.key, required this.visible, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: !visible
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextField(
                controller: controller,
                autofocus: true,
                maxLines: 2,
                minLines: 1,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: context.t('Reason (required for Other)'),
                  hintText: context.t('e.g. gift for a friend, car repair...'),
                  hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                  labelStyle: const TextStyle(color: Colors.amber),
                  prefixIcon: const Icon(Icons.edit_note_rounded, color: Colors.amber),
                  filled: true,
                  fillColor: Colors.amber.withOpacity(0.06),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.amber.withOpacity(0.5)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.amber, width: 1.5),
                  ),
                ),
              ),
            ),
    );
  }
}
