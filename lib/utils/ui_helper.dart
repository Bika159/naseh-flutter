import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/animated_check.dart';
import 'dart:ui';

class UIHelper {
  /// Standardized premium processing flow:
  /// 1. Show processing overlay (Blurred background)
  /// 2. Forced delay (3.5s) for "Secure Banking" feel
  /// 3. Execute logic (action)
  /// 4. If success: show Animated Checkmark for 1.5s
  /// 5. Auto-pop everything
  static Future<void> runProcessingAction(
    BuildContext context, {
    required Future<String?> Function() action,
    required String successKey,
    bool showSuccessMessage = true,
    bool shouldPopParent = true,
  }) async {
    // 0. Capture NavigatorState to avoid "inactive element" errors after wait
    final navigator = Navigator.of(context);
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    
    // Stage controller
    final ValueNotifier<String> stageNotifier = ValueNotifier('processing');

    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Processing',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: FadeTransition(
            opacity: anim1,
            child: Center(
              child: ValueListenableBuilder<String>(
                valueListenable: stageNotifier,
                builder: (context, stage, _) {
                  return Container(
                    width: 200,
                    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                    decoration: BoxDecoration(
                      color: kSurfaceColor,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: kPrimaryColor.withOpacity(0.2)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 20, spreadRadius: 5)
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (stage == 'processing') ...[
                          const SizedBox(
                            width: 60,
                            height: 60,
                            child: CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(kPrimaryColor),
                              strokeWidth: 5,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            context.t('Processing...'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ] else if (stage == 'success') ...[
                          const AnimatedCheckmark(size: 70),
                          const SizedBox(height: 20),
                          Text(
                            context.t(successKey),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF00E676),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ] else if (stage == 'error') ...[
                           const Icon(Icons.error_outline, color: Colors.redAccent, size: 70),
                           const SizedBox(height: 20),
                           Text(
                            context.t('Operation Failed'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                              fontFamily: 'Cairo',
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }
              ),
            ),
          ),
        );
      },
    );

    // 1. Execute logic immediately, then wait minimum 700ms so overlay feels intentional
    final startTime = DateTime.now();

    // 2. Execute Logic
    String? errorKey;
    try {
      errorKey = await action();
    } catch (e) {
      errorKey = 'error_general';
      debugPrint('Action Error: $e');
    }

    // Pad to minimum 700ms — fast enough to feel snappy, long enough to read status
    final elapsed = DateTime.now().difference(startTime).inMilliseconds;
    if (elapsed < 700) {
      await Future.delayed(Duration(milliseconds: 700 - elapsed));
    }

    if (errorKey == null) {
      stageNotifier.value = 'success';
      await Future.delayed(const Duration(milliseconds: 900));
    } else {
      stageNotifier.value = 'error';
      await Future.delayed(const Duration(milliseconds: 1200));
    }

    // Final Auto-pop
    if (context.mounted) {
      try {
        Navigator.of(context, rootNavigator: true).pop(); // Pop overlay
      } catch (e) {
        debugPrint('Safe pop overlay failed: $e');
      }
      
      if (errorKey == null && shouldPopParent) {
        try {
          Navigator.of(context).pop(); // Pop dialog
        } catch (e) {
          debugPrint('Safe pop parent failed: $e');
        }
      }
    }
    
    stageNotifier.dispose();
  }

  static InputDecoration inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: kSubtextColor, fontSize: 14),
      prefixIcon: Icon(icon, color: kPrimaryColor, size: 20),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: kPrimaryColor, width: 2),
      ),
      filled: true,
      fillColor: kBgColor.withOpacity(0.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    );
  }

  /// Non-blocking, centered professional popup for simple feedback
  static void showSimplePopup(
    BuildContext context, {
    required bool isSuccess,
    String? messageKey,
    String? message,
  }) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Notification',
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, anim1, anim2) {
        // Auto-close after 2 seconds
        Future.delayed(const Duration(seconds: 2), () {
          if (ctx.mounted) {
            try {
              Navigator.of(ctx, rootNavigator: true).pop();
            } catch (e) {
              debugPrint('SimplePopup auto-pop failed: $e');
            }
          }
        });

        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: FadeTransition(
            opacity: anim1,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.75, end: 1.0).animate(
                CurvedAnimation(parent: anim1, curve: Curves.elasticOut),
              ),
              child: Center(
              child: Material( // Wrap with Material to fix potential text styling issues
                color: Colors.transparent,
                child: Container(
                  width: 220,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: kSurfaceColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: (isSuccess ? Colors.green : Colors.redAccent).withOpacity(0.3)),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20)],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSuccess ? Icons.check_circle_outline : Icons.error_outline,
                        color: isSuccess ? Colors.green : Colors.redAccent,
                        size: 60,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        message ?? context.t(messageKey ?? 'error_general'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.none,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        );
      },
    );
  }

  /// Shows a dialog with a smooth scale + fade entrance animation.
  static Future<T?> showAnimatedDialog<T>({
    required BuildContext context,
    required Widget Function(BuildContext) builder,
    bool barrierDismissible = true,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: '',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (ctx, anim1, anim2) => builder(ctx),
      transitionBuilder: (ctx, anim1, anim2, child) {
        return FadeTransition(
          opacity: anim1,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.85, end: 1.0).animate(
              CurvedAnimation(parent: anim1, curve: Curves.easeOutBack),
            ),
            child: child,
          ),
        );
      },
    );
  }
}

class PrivacyValue extends StatelessWidget {
  final String id;
  final String value;
  final TextStyle? style;
  final bool isSensitive;
  final MainAxisAlignment alignment;

  const PrivacyValue({
    super.key,
    required this.id,
    required this.value,
    this.style,
    this.isSensitive = true,
    this.alignment = MainAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<BudgetProvider>(
      builder: (context, budget, _) {
        final hide = isSensitive && budget.shouldHide(id);
        
        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: alignment,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              hide ? '****' : value,
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
            if (isSensitive) ...[
              const SizedBox(width: 6),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => budget.toggleIndividualPrivacy(id),
                child: Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Icon(
                      hide ? Icons.visibility_off : Icons.visibility,
                      size: 14,
                      color: Colors.white.withOpacity(0.3),
                    ),
                  ),
                ),
              ),
            ]
          ],
        );
      },
    );
  }
}
