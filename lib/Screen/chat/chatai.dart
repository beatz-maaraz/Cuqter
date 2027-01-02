import 'dart:math' as math;

import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Redesigned Cuqter AI "Coming Soon" screen featuring an animated monochrome
/// AI sparkle orb inspired by the Home screen's waving mascot aesthetic.
class AIChatScreen extends StatefulWidget {
  final bool isDesktop;
  const AIChatScreen({super.key, this.isDesktop = false});

  @override
  State<AIChatScreen> createState() => _AIChatScreenState();
}

class _AIChatScreenState extends State<AIChatScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Widget _buildFeatureRow({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required Color fg,
    required Color muted,
    required Color divider,
    required Color elevated,
  }) {
    return Row(
      children: [
        Container(
          width: context.dp(36),
          height: context.dp(36),
          decoration: BoxDecoration(
            color: elevated,
            borderRadius: BorderRadius.circular(context.dp(11)),
            border: Border.all(color: divider),
          ),
          child: Center(
            child: huge.HugeIcon(
              icon: icon,
              size: context.dp(17),
              color: fg,
              strokeWidth: 1.9,
            ),
          ),
        ),
        SizedBox(width: context.dp(12)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: context.sp(14),
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              SizedBox(height: context.dp(1.5)),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: context.sp(12),
                  color: muted,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevated = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: widget.isDesktop
            ? null
            : IconButton(
                tooltip: 'Back',
                icon: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                  color: fg,
                  size: context.dp(22),
                ),
                onPressed: () => Navigator.of(context).pop(),
              ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Cuqter AI',
              style: TextStyle(
                fontSize: context.sp(18),
                fontWeight: FontWeight.w700,
                color: fg,
                letterSpacing: -0.2,
              ),
            ),
            SizedBox(width: context.dp(8)),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(8),
                vertical: context.dp(2.5),
              ),
              decoration: BoxDecoration(
                color: isDark ? Colors.white : Colors.black,
                borderRadius: BorderRadius.circular(context.dp(20)),
              ),
              child: Text(
                'SOON',
                style: TextStyle(
                  fontSize: context.sp(9.5),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(22),
                vertical: context.dp(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(height: context.dp(12)),
                  // Animated monochrome AI mascot orb (Home screen look)
                  RepaintBoundary(
                    child: SizedBox(
                      width: context.dp(190),
                      height: context.dp(190),
                      child: AnimatedBuilder(
                        animation: _animController,
                        builder: (context, _) {
                          final t = _animController.value;
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: Size(context.dp(190), context.dp(190)),
                                painter: _CuqterAiOrbitPainter(
                                  progress: t,
                                  isDark: isDark,
                                  primary: fg,
                                  muted: muted,
                                ),
                              ),
                              Container(
                                width: context.dp(84),
                                height: context.dp(84),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: isDark
                                        ? const [
                                            Color(0xFF232328),
                                            Color(0xFF131316),
                                          ]
                                        : const [
                                            Color(0xFFFFFFFF),
                                            Color(0xFFF0F0F3),
                                          ],
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: fg.withValues(
                                      alpha: isDark ? 0.24 : 0.16,
                                    ),
                                    width: 1.4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.45 : 0.1,
                                      ),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: huge.HugeIcon(
                                    icon: huge.HugeIcons.strokeRoundedSparkles,
                                    color: fg,
                                    size: context.dp(36),
                                    strokeWidth: 1.75,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  SizedBox(height: context.dp(16)),
                  Text(
                    'Cuqter AI is Coming Soon',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: context.sp(22),
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: fg,
                    ),
                  ),
                  SizedBox(height: context.dp(8)),
                  Text(
                    'Smart replies, quick summaries, and instant answers — crafted privately for your chats.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: context.sp(13.5),
                      color: muted,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: context.dp(24)),
                  // Monochrome feature preview card
                  Container(
                    padding: EdgeInsets.all(context.dp(16)),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(context.dp(20)),
                      border: Border.all(color: divider, width: 1.1),
                    ),
                    child: Column(
                      children: [
                        _buildFeatureRow(
                          icon: huge.HugeIcons.strokeRoundedBubbleChat,
                          title: 'Smart Replies',
                          subtitle:
                              'Context-aware suggestions that match your tone.',
                          fg: fg,
                          muted: muted,
                          divider: divider,
                          elevated: elevated,
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(12),
                          ),
                          child: Divider(height: 1, color: divider),
                        ),
                        _buildFeatureRow(
                          icon: huge.HugeIcons.strokeRoundedFile01,
                          title: 'Chat Summaries',
                          subtitle:
                              'Catch up on long group conversations in seconds.',
                          fg: fg,
                          muted: muted,
                          divider: divider,
                          elevated: elevated,
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(12),
                          ),
                          child: Divider(height: 1, color: divider),
                        ),
                        _buildFeatureRow(
                          icon: huge.HugeIcons.strokeRoundedShieldEnergy,
                          title: 'Private by Design',
                          subtitle:
                              'Built around Cuqter’s privacy-first messaging.',
                          fg: fg,
                          muted: muted,
                          divider: divider,
                          elevated: elevated,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: context.dp(20)),
                  // Bottom status pill
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(16),
                      vertical: context.dp(10),
                    ),
                    decoration: BoxDecoration(
                      color: elevated,
                      borderRadius: BorderRadius.circular(context.dp(24)),
                      border: Border.all(color: divider, width: 1.1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedSparkles,
                          color: fg,
                          size: context.dp(15),
                          strokeWidth: 2,
                        ),
                        SizedBox(width: context.dp(8)),
                        Text(
                          'Arriving in an upcoming update',
                          style: TextStyle(
                            fontSize: context.sp(12.5),
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: context.dp(16)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws subtle animated concentric orbit rings and twinkling four-point
/// sparkles matching the Cuqter monochrome Home mascot aesthetic.
class _CuqterAiOrbitPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final Color primary;
  final Color muted;

  const _CuqterAiOrbitPainter({
    required this.progress,
    required this.isDark,
    required this.primary,
    required this.muted,
  });

  void _drawStar(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final angle = progress * math.pi * 2;

    // Soft breathing ambient glow ring
    final pulse = (math.sin(angle) + 1) / 2;
    final haloPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = primary.withValues(
        alpha: (isDark ? 0.04 : 0.03) + (0.03 * pulse),
      );
    canvas.drawCircle(center, size.width * (0.31 + (0.025 * pulse)), haloPaint);

    // Outer dashed/subtle ring
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = muted.withValues(alpha: isDark ? 0.28 : 0.22);
    canvas.drawCircle(center, size.width * 0.36, ringPaint);

    final innerRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = muted.withValues(alpha: isDark ? 0.16 : 0.14);
    canvas.drawCircle(center, size.width * 0.44, innerRingPaint);

    // Orbiting mini dots on outer ring
    final dotRadius = size.width * 0.36;
    for (var i = 0; i < 3; i++) {
      final a = angle + (i * (math.pi * 2 / 3));
      final pos = Offset(
        center.dx + math.cos(a) * dotRadius,
        center.dy + math.sin(a) * dotRadius,
      );
      final dotPaint = Paint()
        ..color = primary.withValues(alpha: 0.45 + (0.35 * ((i == 0) ? 1 : 0)));
      canvas.drawCircle(pos, i == 0 ? 3.5 : 2.3, dotPaint);
    }

    // Twinkling four-point sparkles
    final starDefs = [
      (Offset(size.width * 0.20, size.height * 0.26), 6.5, 0.0),
      (Offset(size.width * 0.80, size.height * 0.24), 5.0, 2.1),
      (Offset(size.width * 0.78, size.height * 0.74), 6.0, 4.2),
    ];
    for (final (offset, baseR, phase) in starDefs) {
      final twinkle = 0.55 + 0.45 * math.sin(angle * 2 + phase);
      final paint = Paint()
        ..color = primary.withValues(alpha: 0.25 + (0.55 * twinkle));
      _drawStar(canvas, offset, baseR * twinkle, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CuqterAiOrbitPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.isDark != isDark;
  }
}
