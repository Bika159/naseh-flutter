import 'package:flutter/material.dart';
import 'dart:math';

class AnimatedCheckmark extends StatefulWidget {
  final double size;
  final Color color;
  final Duration duration;

  const AnimatedCheckmark({
    super.key,
    this.size = 80,
    this.color = const Color(0xFF00E676), // Vibrant Green
    this.duration = const Duration(milliseconds: 1000),
  });

  @override
  State<AnimatedCheckmark> createState() => _AnimatedCheckmarkState();
}

class _AnimatedCheckmarkState extends State<AnimatedCheckmark> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _checkAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.2).chain(CurveTween(curve: Curves.easeOut)), weight: 70),
      TweenSequenceItem(tween: Tween(begin: 1.2, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 30),
    ]).animate(_controller);

    _checkAnimation = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.4, 1.0, curve: Curves.easeInOut),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withOpacity(0.15),
              border: Border.all(color: widget.color.withOpacity(0.3), width: 2),
            ),
          ),
          AnimatedBuilder(
            animation: _checkAnimation,
            builder: (_, __) => CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _CheckPainter(
                progress: _checkAnimation.value,
                color: widget.color,
                strokeWidth: widget.size * 0.08,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  _CheckPainter({required this.progress, required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    final path = Path();
    
    // Starting point (bottom left of the check area)
    final startX = size.width * 0.28;
    final startY = size.height * 0.5;
    
    // Middle point (bottom center of the check area)
    final midX = size.width * 0.45;
    final midY = size.height * 0.68;
    
    // End point (top right of the check area)
    final endX = size.width * 0.72;
    final endY = size.height * 0.35;

    if (progress > 0) {
      final firstSegmentEnd = 0.4;
      if (progress <= firstSegmentEnd) {
        final localProgress = progress / firstSegmentEnd;
        path.moveTo(startX, startY);
        path.lineTo(
          startX + (midX - startX) * localProgress,
          startY + (midY - startY) * localProgress,
        );
      } else {
        path.moveTo(startX, startY);
        path.lineTo(midX, midY);
        
        final localProgress = (progress - firstSegmentEnd) / (1.0 - firstSegmentEnd);
        path.lineTo(
          midX + (endX - midX) * localProgress,
          midY + (endY - midY) * localProgress,
        );
      }
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) => oldDelegate.progress != progress;
}
