import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/language_provider.dart';

/// Professional transaction loading dialog with:
///  - 2-second progress bar phase
///  - Success checkmark animation phase (1.5s then auto-close)
///  - Error handling: closes immediately on failure
///  - Fully localized via context.t() — no mixed languages
class TransactionLoadingDialog extends StatefulWidget {
  final bool isSuccess;
  final String loadingMessage;
  final String successMessage;
  final String subMessage;

  const TransactionLoadingDialog({
    super.key,
    required this.isSuccess,
    required this.loadingMessage,
    required this.successMessage,
    required this.subMessage,
  });

  /// Show a professional loading dialog while awaiting [future].
  /// - Shows progress bar for 2 seconds.
  /// - On success: transitions to Success checkmark, auto-closes after 1.5s.
  /// - On failure: closes immediately and returns the error string.
  static Future<T?> show<T>(
    BuildContext context,
    Future<T?> future, {
    String? subMessage,
    int minDurationMs = 2000,
  }) async {
    final loadingMsg = context.t('tx_loading');
    final successMsg = context.t('tx_success');
    final subMsg = subMessage ?? context.t('tx_loading_sub');

    // Capture the navigator to ensure we can pop the dialog safely
    // even if the original context is unmounted during the async operation.
    final navigator = Navigator.of(context, rootNavigator: true);

    // Show the loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (_) => TransactionLoadingDialog(
        isSuccess: false,
        loadingMessage: loadingMsg,
        successMessage: successMsg,
        subMessage: subMsg,
      ),
    );

    T? result;
    try {
      // Run actual future and minimum delay in parallel
      final results = await Future.wait([
        future,
        Future.delayed(Duration(milliseconds: minDurationMs)),
      ]);
      result = results[0] as T?;
    } catch (e) {
      // If the future throws an error (e.g. Firestore issue, network error)
      debugPrint('Transaction error: $e');
      result = 'Error occurred during transaction' as T?; 
    } finally {
      // Always close the loading dialog, whether success or error
      navigator.pop();
    }

    // If error, return immediately
    if (result != null) {
      return result;
    }

    // Success: replace dialog with success state
    showDialog(
      context: navigator.context, // Use navigator's context which is always mounted
      barrierDismissible: false,
      barrierColor: Colors.black54,
      builder: (_) => TransactionLoadingDialog(
        isSuccess: true,
        loadingMessage: loadingMsg,
        successMessage: successMsg,
        subMessage: subMsg,
      ),
    );

    // Auto-close after 1.5 seconds
    await Future.delayed(const Duration(milliseconds: 1500));
    navigator.pop();

    return null; // success
  }

  @override
  State<TransactionLoadingDialog> createState() =>
      _TransactionLoadingDialogState();
}

class _TransactionLoadingDialogState extends State<TransactionLoadingDialog>
    with TickerProviderStateMixin {
  late final AnimationController _progressController;
  late final AnimationController _rotateController;
  late final AnimationController _checkController;
  late final Animation<double> _progressAnim;
  late final Animation<double> _checkScale;

  @override
  void initState() {
    super.initState();

    // Progress bar: 2 seconds, forward only (no repeat!)
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _progressAnim = CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeInOut,
    );

    // Spinning ring: repeats during loading, stops on success
    _rotateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    // Checkmark scale-up
    _checkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _checkScale = CurvedAnimation(
      parent: _checkController,
      curve: Curves.elasticOut,
    );

    if (widget.isSuccess) {
      _checkController.forward();
    } else {
      _progressController.forward();
      _rotateController.repeat();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    _rotateController.dispose();
    _checkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Center(
        child: Container(
          width: 320,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
          decoration: BoxDecoration(
            color: kSurfaceColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: widget.isSuccess
                  ? Colors.greenAccent.withOpacity(0.5)
                  : kPrimaryColor.withOpacity(0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: (widget.isSuccess
                        ? Colors.greenAccent
                        : kPrimaryColor)
                    .withOpacity(0.15),
                blurRadius: 40,
                spreadRadius: 2,
              ),
            ],
          ),
          child: widget.isSuccess ? _buildSuccessState() : _buildLoadingState(),
        ),
      ),
    );
  }

  Widget _buildSuccessState() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _checkScale,
          builder: (_, __) => Transform.scale(
            scale: _checkScale.value,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.greenAccent.withOpacity(0.15),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Colors.greenAccent,
                size: 64,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          widget.successMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.greenAccent,
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
          child: Text(
            Provider.of<LanguageProvider>(context, listen: false).locale == 'ar' ? 'إغلاق' : 'Close',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Animated icon with spinning outer ring
        SizedBox(
          width: 90,
          height: 90,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer spinning arc
              AnimatedBuilder(
                animation: _rotateController,
                builder: (_, __) => Transform.rotate(
                  angle: _rotateController.value * 2 * pi,
                  child: CustomPaint(
                    size: const Size(90, 90),
                    painter: _ArcPainter(),
                  ),
                ),
              ),
              // Inner icon
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: kPrimaryColor.withOpacity(0.15),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: kPrimaryColor,
                  size: 28,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Main message
        Text(
          widget.loadingMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.subMessage,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: kSubtextColor),
        ),
        const SizedBox(height: 28),

        // Animated gradient progress bar (fills once, no loop)
        AnimatedBuilder(
          animation: _progressAnim,
          builder: (_, __) {
            final progress = _progressAnim.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: Container(
                    height: 8,
                    width: double.infinity,
                    color: Colors.white10,
                    child: FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: progress,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          gradient: LinearGradient(
                            colors: [
                              kPrimaryColor.withOpacity(0.7),
                              kPrimaryColor,
                              Colors.greenAccent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.subMessage,
                      style: TextStyle(
                        color: kSubtextColor.withOpacity(0.7),
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      '${(progress * 100).toInt()}%',
                      style: const TextStyle(
                        color: kPrimaryColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Custom painter for the spinning arc
class _ArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white10
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    final paint = Paint()
      ..shader = SweepGradient(
        colors: [kPrimaryColor.withOpacity(0.0), kPrimaryColor],
        stops: const [0.0, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      1.6 * pi,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}
