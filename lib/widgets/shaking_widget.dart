import 'package:flutter/material.dart';

class ShakingWidget extends StatefulWidget {
  final Widget child;
  final int shakeCount; // Change this to trigger shake
  final double shakeOffset;
  final Duration duration;

  const ShakingWidget({
    super.key,
    required this.child,
    this.shakeCount = 0,
    this.shakeOffset = 6.0,
    this.duration = const Duration(milliseconds: 400),
  });

  @override
  State<ShakingWidget> createState() => _ShakingWidgetState();
}

class _ShakingWidgetState extends State<ShakingWidget> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
  }

  @override
  void didUpdateWidget(ShakingWidget oldWidget) {
    if (widget.shakeCount != oldWidget.shakeCount) {
      _controller.forward(from: 0.0);
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Animation<double> get _shakeAnimation => TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: widget.shakeOffset), weight: 1),
    TweenSequenceItem(tween: Tween(begin: widget.shakeOffset, end: -widget.shakeOffset), weight: 2),
    TweenSequenceItem(tween: Tween(begin: -widget.shakeOffset, end: widget.shakeOffset), weight: 2),
    TweenSequenceItem(tween: Tween(begin: widget.shakeOffset, end: 0.0), weight: 1),
  ]).animate(_controller);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shakeAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_shakeAnimation.value, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
