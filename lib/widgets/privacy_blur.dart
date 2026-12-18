import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/privacy_provider.dart';

class PrivacyBlur extends StatefulWidget {
  final Widget child;
  final double blurAmount;
  final bool isNumber;

  const PrivacyBlur({
    super.key,
    required this.child,
    this.blurAmount = 8.0,
    this.isNumber = true,
  });

  @override
  State<PrivacyBlur> createState() => _PrivacyBlurState();
}

class _PrivacyBlurState extends State<PrivacyBlur> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<PrivacyProvider>(
      builder: (context, privacy, child) {
        if (!privacy.isPrivacyEnabled || !widget.isNumber) {
          return widget.child;
        }

        return MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // The original child
              widget.child,
              
              // The blur layer (only if not hovered)
              if (!_isHovered)
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: widget.blurAmount, sigmaY: widget.blurAmount),
                      child: Container(
                        color: Colors.white.withOpacity(0.05),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
