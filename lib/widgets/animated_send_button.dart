import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

class AnimatedSendButton extends StatefulWidget {
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color iconColor;
  final Color? pressedColor;
  final double iconSize;
  final double radius;

  const AnimatedSendButton({
    super.key,
    required this.onTap,
    required this.backgroundColor,
    required this.iconColor,
    this.pressedColor,
    this.iconSize = 22.0,
    this.radius = 24.0,
  });

  @override
  State<AnimatedSendButton> createState() => _AnimatedSendButtonState();
}

class _AnimatedSendButtonState extends State<AnimatedSendButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotationAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.82,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 30.0,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.82,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 70.0,
      ),
    ]).animate(_controller);

    _rotationAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: -0.14,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 30.0,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.14,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 70.0,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    widget.onTap();
    // Play the animation
    _controller.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: _handleTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.90 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          width: widget.radius * 2,
          height: widget.radius * 2,
          decoration: BoxDecoration(
            color: _isPressed
                ? (widget.pressedColor ??
                      widget.iconColor.withValues(alpha: 0.14))
                : widget.backgroundColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Transform.scale(
                scale: _scaleAnimation.value,
                child: Transform.rotate(
                  angle: _rotationAnimation.value,
                  child: child,
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.only(left: 1.5),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedSent,
                color: widget.iconColor,
                size: widget.iconSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
