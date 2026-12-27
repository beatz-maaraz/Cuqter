import 'dart:math' as math;

import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';

/// Sleek animated humanoid robot boy sticker/mascot displayed in an empty chat.
///
/// Sequence on load:
/// 1. Neutral friendly stance with subtle breathing & antenna glow.
/// 2. Smoothly raises his right hand to wave "Hi!" with a floating greeting pill.
/// 3. Settles into a gentle alive idle loop with soft blinks and antenna pulse.
///
/// Reactive states:
/// - [isTyping]: smoothly lowers the wave into an attentive stance gazing down
///   toward the message composer, swapping the CTA text subtly.
/// - [isSending]: plays a brief cheerful send animation (hop + fade/scale out)
///   as the first message enters the conversation.
class RobotBoyEmptyChatState extends StatefulWidget {
  /// Whether the user currently has draft text in the message composer.
  final bool isTyping;

  /// Whether the first message is actively being sent.
  final bool isSending;

  /// Optional callback when the user taps the encouraging prompt pill.
  final VoidCallback? onPromptTap;

  /// Encouraging call-to-action prompt displayed beneath the mascot.
  final String promptText;

  /// Subtle prompt displayed while the user is composing their first message.
  final String typingPromptText;

  const RobotBoyEmptyChatState({
    super.key,
    this.isTyping = false,
    this.isSending = false,
    this.onPromptTap,
    this.promptText = 'Say hello to connect!',
    this.typingPromptText = 'Go ahead, send it!',
  });

  @override
  State<RobotBoyEmptyChatState> createState() => _RobotBoyEmptyChatStateState();
}

class _RobotBoyEmptyChatStateState extends State<RobotBoyEmptyChatState>
    with TickerProviderStateMixin {
  /// Plays once on load: 0.0–0.22 neutral stance, 0.22–0.38 raise arm,
  /// 0.38–0.84 welcoming wave + "Hi!", 0.84–1.0 settle into friendly idle.
  late final AnimationController _introWaveController;

  /// Continuous gentle idle loop: breathing, antenna beacon pulse, blinking.
  late final AnimationController _idleController;

  /// Smoothly transitions between greeting pose (0.0) and attentive typing (1.0).
  late final AnimationController _typingController;

  /// Smooth cheerful exit reaction when sending the first message.
  late final AnimationController _sendingController;

  late final Animation<double> _entranceFade;
  late final Animation<double> _entranceScale;
  late final Animation<double> _typingCurve;
  late final Animation<double> _sendingCurve;

  bool _reduceMotion = false;
  bool _animationsConfigured = false;

  @override
  void initState() {
    super.initState();

    _introWaveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );

    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );

    _typingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
      value: widget.isTyping ? 1.0 : 0.0,
    );

    _sendingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: widget.isSending ? 1.0 : 0.0,
    );

    _entranceFade = Tween<double>(begin: 0.15, end: 1.0).animate(
      CurvedAnimation(
        parent: _introWaveController,
        curve: const Interval(0.0, 0.16, curve: Curves.easeOut),
      ),
    );

    _entranceScale = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(
        parent: _introWaveController,
        curve: const Interval(0.0, 0.20, curve: Curves.easeOutBack),
      ),
    );

    _typingCurve = CurvedAnimation(
      parent: _typingController,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic,
    );

    _sendingCurve = CurvedAnimation(
      parent: _sendingController,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    if (!_animationsConfigured || disableAnimations != _reduceMotion) {
      _animationsConfigured = true;
      _reduceMotion = disableAnimations;
      if (_reduceMotion) {
        // Show the welcoming wave pose statically when motion is reduced.
        _introWaveController.stop();
        _introWaveController.value = 0.56;
        _idleController.stop();
        _idleController.value = 0.0;
        _typingController.value = widget.isTyping ? 1.0 : 0.0;
        _sendingController.value = widget.isSending ? 1.0 : 0.0;
      } else {
        if (!_introWaveController.isCompleted &&
            !_introWaveController.isAnimating) {
          _introWaveController.forward(from: _introWaveController.value);
        }
        if (!_idleController.isAnimating) {
          _idleController.repeat();
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant RobotBoyEmptyChatState oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isTyping != oldWidget.isTyping) {
      if (_reduceMotion) {
        _typingController.value = widget.isTyping ? 1.0 : 0.0;
      } else if (widget.isTyping) {
        _typingController.forward();
      } else {
        _typingController.reverse();
      }
    }

    if (widget.isSending != oldWidget.isSending) {
      if (_reduceMotion) {
        _sendingController.value = widget.isSending ? 1.0 : 0.0;
      } else if (widget.isSending) {
        _sendingController.forward();
      } else {
        _sendingController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _introWaveController.dispose();
    _idleController.dispose();
    _typingController.dispose();
    _sendingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final merged = Listenable.merge([
      _introWaveController,
      _idleController,
      _typingController,
      _sendingController,
    ]);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: AnimatedBuilder(
          animation: merged,
          builder: (context, child) {
            final sendT = _sendingCurve.value;
            final typeT = _typingCurve.value;
            final exitOpacity = (1.0 - sendT).clamp(0.0, 1.0);
            final scale = (1.0 - 0.04 * typeT) * (1.0 - 0.14 * sendT);
            final dy = 4.0 * typeT - 26.0 * sendT;

            return Opacity(
              opacity: _entranceFade.value * exitOpacity,
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: _entranceScale.value * scale,
                  child: child,
                ),
              ),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Animated humanoid robot boy sticker
              Semantics(
                label: 'Friendly robot boy mascot waving hello',
                image: true,
                child: SizedBox(
                  width: 216,
                  height: 210,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: AnimatedBuilder(
                      animation: merged,
                      builder: (context, _) {
                        return CustomPaint(
                          size: const Size(216, 210),
                          painter: _RobotBoyPainter(
                            introProgress: _introWaveController.value,
                            idleProgress: _idleController.value,
                            typingProgress: _typingCurve.value,
                            sendingProgress: _sendingCurve.value,
                            isDark: isDark,
                            accentColor: colorScheme.primary,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Subtle encouraging call-to-action pill
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onPromptTap,
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeInOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.persistentBar.withValues(alpha: 0.62)
                          : Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: widget.isTyping
                            ? (isDark
                                  ? AppColors.accentHighlight.withValues(
                                      alpha: 0.55,
                                    )
                                  : colorScheme.primary.withValues(alpha: 0.45))
                            : (isDark
                                  ? AppColors.interactiveContainer.withValues(
                                      alpha: 0.4,
                                    )
                                  : const Color(0xFFE5E7EB)),
                        width: 1,
                      ),
                    ),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeInOutCubic,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.2),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          widget.isTyping
                              ? widget.typingPromptText
                              : widget.promptText,
                          key: ValueKey(widget.isTyping),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.1,
                            color: isDark
                                ? AppColors.textPrimary.withValues(alpha: 0.9)
                                : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RobotBoyPainter extends CustomPainter {
  final double introProgress;
  final double idleProgress;
  final double typingProgress;
  final double sendingProgress;
  final bool isDark;
  final Color accentColor;

  const _RobotBoyPainter({
    required this.introProgress,
    required this.idleProgress,
    required this.typingProgress,
    required this.sendingProgress,
    required this.isDark,
    required this.accentColor,
  });

  double _smoothStep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.52;
    final idlePhase = idleProgress * 2 * math.pi;

    // Breathing float (gentle vertical motion).
    final breath = math.sin(idlePhase) * 2.6;
    final antennaPulse = 0.68 + 0.32 * math.sin(idlePhase * 1.5);

    // ── Pose choreography from introProgress ────────────────────────────────
    // 0.00–0.22: Neutral friendly stance
    // 0.22–0.38: Smoothly raise arm into welcoming wave pose
    // 0.38–0.82: Wave forearm back and forth + show "Hi!" badge
    // 0.82–1.00: Lower gently into a warm relaxed greeting stance
    final raiseFactor = _smoothStep(0.20, 0.38, introProgress);
    final settleFactor = _smoothStep(0.82, 1.00, introProgress);
    final activeWaveEnvelope =
        _smoothStep(0.32, 0.42, introProgress) *
        (1.0 - _smoothStep(0.76, 0.88, introProgress));

    // Wave motion dampens smoothly when typing or sending.
    final greetWeight = (1.0 - typingProgress) * (1.0 - sendingProgress * 0.6);
    final effectiveRaise =
        raiseFactor * (1.0 - 0.55 * settleFactor) * greetWeight;
    final effectiveWave = activeWaveEnvelope * greetWeight;

    // Subtle wave wiggle.
    final waveOsc = effectiveWave * math.sin(introProgress * math.pi * 12);

    // Gentle friendly head tilt during wave; slight attentive nod while typing.
    final headTilt =
        0.065 *
            effectiveRaise *
            (0.7 + 0.3 * math.sin(introProgress * math.pi * 6)) +
        typingProgress * -0.025;
    final headDropY = typingProgress * 3.0 - sendingProgress * 5.0;

    // Eye gaze shifts slightly downward toward the message composer when typing.
    final gazeX = effectiveWave * 1.0;
    final gazeY = typingProgress * 2.4 - sendingProgress * 1.5;

    // Natural blink near the end of each idle cycle.
    double blink = 1.0;
    if (idleProgress > 0.78 && idleProgress < 0.86) {
      final b = (idleProgress - 0.78) / 0.08;
      blink = 1.0 - 0.9 * math.sin(b * math.pi);
    }

    // "Hi!" badge visibility (appears during the welcoming wave).
    final hiBadgeOpacity = (effectiveWave * 1.25).clamp(0.0, 1.0);

    // ── Reference-Matched Color Palette ─────────────────────────────────────
    final haloCore = isDark
        ? const Color(0xFF35D6FF).withValues(alpha: 0.22)
        : const Color(0xFF38BDF8).withValues(alpha: 0.16);
    final ringColor = isDark
        ? const Color(0xFF35D6FF).withValues(alpha: 0.22)
        : const Color(0xFF38BDF8).withValues(alpha: 0.24);
    const skinTop = Color(0xFFFDE4CE);
    const skinBottom = Color(0xFFE7B892);
    final skinOutline = const Color(0xFF8A5A3C).withValues(alpha: 0.42);
    const hairTop = Color(0xFF4D3224);
    const hairBottom = Color(0xFF21140E);
    final hairHighlight = const Color(0xFF35D6FF).withValues(alpha: 0.72);
    const suitTop = Color(0xFF2E4968);
    const suitBottom = Color(0xFF192A40);
    const metalLight = Color(0xFF9EB4C8);
    const metalDark = Color(0xFF394B5E);
    final glowColor = typingProgress > 0.3 || sendingProgress > 0.1
        ? const Color(0xFF66E8FF)
        : const Color(0xFF35D6FF);
    const glassFrame = Color(0xFF4A5969);
    final blushColor = const Color(
      0xFFF497A9,
    ).withValues(alpha: isDark ? 0.52 : 0.44);
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.34)
        : const Color(0xFF0A4174).withValues(alpha: 0.14);

    // 1. Soft sticker halo & outer tech ring
    final haloCenter = Offset(cx, cy - 4);
    canvas.drawCircle(
      haloCenter,
      82,
      Paint()
        ..shader = RadialGradient(
          colors: [haloCore, haloCore.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: haloCenter, radius: 82)),
    );
    canvas.drawCircle(
      haloCenter,
      70,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Floating warm accent sparkles around the sticker
    final sparkleGold = const Color(
      0xFFF7C97E,
    ).withValues(alpha: 0.85 * (0.65 + 0.35 * antennaPulse));
    _drawSparkle(
      canvas,
      Offset(cx - 64, cy - 44 + math.sin(idlePhase + 1.0) * 2.2),
      radius: 5.5,
      color: sparkleGold,
    );
    _drawSparkle(
      canvas,
      Offset(cx + 68, cy - 52 + math.sin(idlePhase + 2.3) * 2.0),
      radius: 4.5,
      color: glowColor.withValues(alpha: 0.78),
    );

    // 2. Ground shadow
    final shadowScale = 1.0 - (breath / 60.0) - sendingProgress * 0.25;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, size.height - 14),
        width: 92 * shadowScale,
        height: 12 * shadowScale,
      ),
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // ── Character Root ──────────────────────────────────────────────────────
    canvas.save();
    canvas.translate(cx, cy + 4 + breath);

    // 3. Torso / Sleek Humanoid Jacket
    _drawTorso(
      canvas,
      suitTop: suitTop,
      suitBottom: suitBottom,
      metalLight: metalLight,
      metalDark: metalDark,
      glowColor: glowColor,
      skinTop: skinTop,
      skinBottom: skinBottom,
      antennaPulse: antennaPulse,
    );

    // 4. Left arm (resting gently in friendly neutral stance)
    _drawLeftArm(
      canvas,
      suitTop: suitTop,
      suitBottom: suitBottom,
      skinTop: skinTop,
      skinBottom: skinBottom,
      skinOutline: skinOutline,
      metalLight: metalLight,
      breathOffset: math.sin(idlePhase) * 0.025,
    );

    // 5. Right arm (neutral -> smoothly raises into welcoming "Hi!" wave)
    _drawRightWavingArm(
      canvas,
      raise: effectiveRaise,
      waveOsc: waveOsc,
      waveArcAlpha: effectiveWave,
      suitTop: suitTop,
      suitBottom: suitBottom,
      skinTop: skinTop,
      skinBottom: skinBottom,
      skinOutline: skinOutline,
      metalLight: metalLight,
      glowColor: glowColor,
      sendingProgress: sendingProgress,
    );

    // 6. Neck + sleek neck stabilizer antennas
    _drawNeckAndAntennas(
      canvas,
      metalLight: metalLight,
      metalDark: metalDark,
      glowColor: glowColor,
      antennaPulse: antennaPulse,
      typingBoost: typingProgress,
    );

    // 7. Head group (rotates gently with wave tilt / attentive typing nod)
    canvas.save();
    canvas.translate(0, 6 + headDropY);
    canvas.rotate(headTilt);

    // Ear pods + tall ear antennas (drawn slightly behind head sides)
    _drawEarAntennas(
      canvas,
      metalLight: metalLight,
      metalDark: metalDark,
      glowColor: glowColor,
      antennaPulse: antennaPulse + typingProgress * 0.3,
    );

    // Rounded humanoid face
    _drawHead(
      canvas,
      skinTop: skinTop,
      skinBottom: skinBottom,
      skinOutline: skinOutline,
      metalLight: metalLight,
    );

    // Stylish layered hair
    _drawStylishHair(
      canvas,
      hairTop: hairTop,
      hairBottom: hairBottom,
      hairHighlight: hairHighlight,
    );

    // Expressive eyes, blush, warm smile, and stylish glasses
    _drawFaceAndGlasses(
      canvas,
      blink: blink,
      gazeX: gazeX,
      gazeY: gazeY,
      smileOpenness: (effectiveRaise * 0.8 + sendingProgress * 0.9).clamp(
        0.0,
        1.0,
      ),
      blushColor: blushColor,
      glassFrame: glassFrame,
      glowColor: glowColor,
    );

    canvas.restore(); // end head group

    // 8. Floating "Hi!" greeting bubble during the welcoming wave
    if (hiBadgeOpacity > 0.02) {
      _drawHiBadge(
        canvas,
        Offset(70, -62 - effectiveWave * 4.0),
        opacity: hiBadgeOpacity,
        isDark: isDark,
        accentColor: accentColor,
      );
    }

    canvas.restore(); // end character root
  }

  void _drawTorso(
    Canvas canvas, {
    required Color suitTop,
    required Color suitBottom,
    required Color metalLight,
    required Color metalDark,
    required Color glowColor,
    required Color skinTop,
    required Color skinBottom,
    required double antennaPulse,
  }) {
    // Sleek tapered hoodie/armor torso
    final torsoPath = Path()
      ..moveTo(-22, 24)
      ..quadraticBezierTo(-34, 28, -36, 46)
      ..lineTo(-30, 82)
      ..quadraticBezierTo(-28, 90, -18, 90)
      ..lineTo(18, 90)
      ..quadraticBezierTo(28, 90, 30, 82)
      ..lineTo(36, 46)
      ..quadraticBezierTo(34, 28, 22, 24)
      ..close();

    const torsoBounds = Rect.fromLTWH(-36, 24, 72, 66);
    canvas.drawPath(
      torsoPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [suitTop, suitBottom],
        ).createShader(torsoBounds),
    );
    canvas.drawPath(
      torsoPath,
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.16 : 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Sleek center chest armor V-panel
    final panelPath = Path()
      ..moveTo(-14, 26)
      ..lineTo(14, 26)
      ..lineTo(20, 56)
      ..lineTo(0, 70)
      ..lineTo(-20, 56)
      ..close();
    canvas.drawPath(
      panelPath,
      Paint()..color = skinTop.withValues(alpha: 0.18),
    );
    canvas.drawPath(
      panelPath,
      Paint()
        ..color = glowColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Glowing robotic chest core emblem
    const coreCenter = Offset(0, 48);
    canvas.drawCircle(
      coreCenter,
      9,
      Paint()
        ..color = glowColor.withValues(alpha: 0.28 * antennaPulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(coreCenter, 6.2, Paint()..color = metalDark);
    canvas.drawCircle(
      coreCenter,
      3.8,
      Paint()..color = glowColor.withValues(alpha: 0.78 + 0.22 * antennaPulse),
    );

    // Orange center jacket zipper line (matching reference)
    canvas.drawLine(
      const Offset(0, 28),
      const Offset(0, 74),
      Paint()
        ..color = const Color(0xFFF57E20)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );

    // Orange inner collar lining framing the neck
    final collarRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 26), width: 34, height: 11),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      collarRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFE06410), Color(0xFFFF9636), Color(0xFFE06410)],
        ).createShader(collarRect.outerRect),
    );

    // Small left-chest Cuqter "C" shield badge
    const badgeCenter = Offset(13.5, 45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: badgeCenter, width: 12, height: 13),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF1D324A),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: badgeCenter, width: 12, height: 13),
        const Radius.circular(4),
      ),
      Paint()
        ..color = glowColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawArc(
      Rect.fromCenter(center: badgeCenter, width: 6.2, height: 6.2),
      0.55,
      math.pi * 1.65,
      false,
      Paint()
        ..color = const Color(0xFFF57E20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round,
    );

    // Diagonal orange pocket accents on lower jacket (matching reference)
    final pocketPaint = Paint()
      ..color = const Color(0xFFF57E20)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-23, 60), const Offset(-13, 72), pocketPaint);
    canvas.drawLine(const Offset(23, 60), const Offset(13, 72), pocketPaint);

    // Shoulder trim accents + glowing cyan chest piping
    final trimPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-14, 34), const Offset(-11, 70), trimPaint);
    canvas.drawLine(const Offset(14, 34), const Offset(11, 70), trimPaint);
    canvas.drawArc(
      const Rect.fromLTWH(-36, 28, 22, 22),
      math.pi * 1.05,
      math.pi * 0.42,
      false,
      trimPaint,
    );
    canvas.drawArc(
      const Rect.fromLTWH(14, 28, 22, 22),
      math.pi * 1.53,
      math.pi * 0.42,
      false,
      trimPaint,
    );
  }

  void _drawNeckAndAntennas(
    Canvas canvas, {
    required Color metalLight,
    required Color metalDark,
    required Color glowColor,
    required double antennaPulse,
    required double typingBoost,
  }) {
    // Sleek articulated neck cylinder
    final neckRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 14), width: 16, height: 18),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      neckRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [metalDark, metalLight, metalDark],
        ).createShader(neckRect.outerRect),
    );
    // Horizontal neck ring lines
    final ringPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;
    canvas.drawLine(const Offset(-7, 11), const Offset(7, 11), ringPaint);
    canvas.drawLine(const Offset(-7, 16), const Offset(7, 16), ringPaint);

    // Compact neck stabilizer antennas on both sides
    for (final side in const [-1.0, 1.0]) {
      final base = Offset(side * 12, 22);
      final tip = Offset(side * 26, 8);
      canvas.drawLine(
        base,
        tip,
        Paint()
          ..color = metalLight
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        tip,
        4.2,
        Paint()
          ..color = glowColor.withValues(
            alpha: (0.28 + 0.25 * typingBoost) * antennaPulse,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(tip, 2.6, Paint()..color = glowColor);
    }
  }

  void _drawEarAntennas(
    Canvas canvas, {
    required Color metalLight,
    required Color metalDark,
    required Color glowColor,
    required double antennaPulse,
  }) {
    for (final side in const [-1.0, 1.0]) {
      // Sleek cyber-ear antenna mast rising from the ear pod
      final mastBase = Offset(side * 38, -26);
      final mastTip = Offset(side * 45, -56);
      canvas.drawLine(
        mastBase,
        mastTip,
        Paint()
          ..color = metalLight
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round,
      );

      // Glowing beacon tip: cyan-blue on left, warm amber-gold on right
      final tipColor = side < 0 ? glowColor : const Color(0xFFFFBC3B);
      final glowRadius = 6.5 * (0.85 + 0.2 * antennaPulse);
      canvas.drawCircle(
        mastTip,
        glowRadius,
        Paint()
          ..color = tipColor.withValues(alpha: 0.38 * antennaPulse)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(mastTip, 3.6, Paint()..color = tipColor);
      canvas.drawCircle(
        Offset(mastTip.dx - 1, mastTip.dy - 1),
        1.2,
        Paint()..color = Colors.white.withValues(alpha: 0.90),
      );

      // Sleek ear pod housing
      final podRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(side * 37, -18), width: 12, height: 24),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        podRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [metalLight, metalDark],
          ).createShader(podRect.outerRect),
      );
      canvas.drawRRect(
        podRect,
        Paint()
          ..color = glowColor.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      // Inner LED accent bar on ear pod
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(side * 39, -18), width: 3, height: 11),
          const Radius.circular(2),
        ),
        Paint()..color = glowColor.withValues(alpha: 0.8),
      );
    }
  }

  void _drawHead(
    Canvas canvas, {
    required Color skinTop,
    required Color skinBottom,
    required Color skinOutline,
    required Color metalLight,
  }) {
    // Sleek slightly-tapered humanoid face
    final headPath = Path()
      ..moveTo(0, -56)
      ..cubicTo(24, -56, 36, -42, 36, -18)
      ..cubicTo(36, 0, 22, 10, 0, 10)
      ..cubicTo(-22, 10, -36, 0, -36, -18)
      ..cubicTo(-36, -42, -24, -56, 0, -56)
      ..close();

    const headBounds = Rect.fromLTWH(-36, -56, 72, 66);
    canvas.drawPath(
      headPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [skinTop, skinBottom],
        ).createShader(headBounds),
    );
    canvas.drawPath(
      headPath,
      Paint()
        ..color = skinOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Subtle humanoid robot cheek panel seams
    final seamPaint = Paint()
      ..color = metalLight.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-31, -8), const Offset(-25, -4), seamPaint);
    canvas.drawLine(const Offset(31, -8), const Offset(25, -4), seamPaint);
  }

  void _drawStylishHair(
    Canvas canvas, {
    required Color hairTop,
    required Color hairBottom,
    required Color hairHighlight,
  }) {
    // Main sculpted hairstyle sweeping slightly right with modern layered bangs
    final hairPath = Path()
      ..moveTo(-38, -22)
      // Left side hair tuck
      ..quadraticBezierTo(-42, -46, -24, -60)
      // Swept stylish crown tuft
      ..quadraticBezierTo(-8, -72, 14, -66)
      ..quadraticBezierTo(6, -63, 2, -60)
      ..quadraticBezierTo(26, -66, 39, -46)
      // Right outer hair edge
      ..quadraticBezierTo(43, -34, 38, -21)
      ..lineTo(32, -31)
      // Dynamic layered front bangs above glasses
      ..quadraticBezierTo(26, -26, 20, -34)
      ..quadraticBezierTo(12, -26, 4, -33)
      ..quadraticBezierTo(-6, -24, -15, -35)
      ..quadraticBezierTo(-24, -27, -31, -33)
      ..lineTo(-35, -20)
      ..close();

    const hairBounds = Rect.fromLTWH(-42, -72, 85, 52);
    canvas.drawPath(
      hairPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [hairTop, hairBottom],
        ).createShader(hairBounds),
    );
    canvas.drawPath(
      hairPath,
      Paint()
        ..color = hairHighlight.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Glossy sleek hair sheen highlights
    final sheenPaint = Paint()
      ..color = hairHighlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      const Rect.fromLTWH(-24, -56, 34, 24),
      math.pi * 1.12,
      math.pi * 0.45,
      false,
      sheenPaint,
    );
    canvas.drawArc(
      const Rect.fromLTWH(8, -54, 22, 18),
      math.pi * 1.25,
      math.pi * 0.35,
      false,
      sheenPaint..strokeWidth = 2.0,
    );
  }

  void _drawFaceAndGlasses(
    Canvas canvas, {
    required double blink,
    required double gazeX,
    required double gazeY,
    required double smileOpenness,
    required Color blushColor,
    required Color glassFrame,
    required Color glowColor,
  }) {
    // Rosy warm cheeks
    final blushPaint = Paint()..color = blushColor;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-20, -6), width: 11, height: 6),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(20, -6), width: 11, height: 6),
      blushPaint,
    );

    // Expressive eyes behind the glasses
    final eyeHeight = math.max(1.8, 9.6 * blink);
    final irisPaint = Paint()..color = const Color(0xFF0A2E50);
    final glintPaint = Paint()..color = Colors.white.withValues(alpha: 0.94);

    for (final eyeX in const [-13.5, 13.5]) {
      final center = Offset(eyeX + gazeX, -17.5 + gazeY);
      final eyeRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 7.4, height: eyeHeight),
        const Radius.circular(3.8),
      );
      canvas.drawRRect(eyeRect, irisPaint);

      if (blink > 0.55) {
        // Subtle glowing cyan lower arc for modern humanoid-bot charm
        // Warm amber-brown iris ring + bright catchlight dot
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(center.dx, center.dy + 1.5),
            width: 5.0,
            height: 4.5,
          ),
          0.2,
          math.pi - 0.4,
          false,
          Paint()
            ..color = const Color(0xFFB56E2C).withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
        );
        // Bright catchlight dot
        canvas.drawCircle(
          Offset(center.dx - 1.5, center.dy - 2.3),
          1.55,
          glintPaint,
        );
      }
    }

    // Friendly warm smile (opens gently during the wave / send cheer)
    final smileWidth = 7.5 + smileOpenness * 1.4;
    final smilePath = Path()
      ..moveTo(-smileWidth, -4.5)
      ..quadraticBezierTo(0, 1.5 + smileOpenness * 4.2, smileWidth, -4.5);
    if (smileOpenness > 0.35) {
      canvas.drawPath(
        Path.from(smilePath)..close(),
        Paint()
          ..color = const Color(
            0xFF5A2E1E,
          ).withValues(alpha: (smileOpenness * 0.85).clamp(0.0, 1.0)),
      );
    }
    canvas.drawPath(
      smilePath,
      Paint()
        ..color = const Color(0xFF5A2E1E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    // Translucent amber-orange visor goggles perched on forehead (matching reference)
    final visorRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, -31.5), width: 48, height: 12.5),
      const Radius.circular(6.0),
    );
    canvas.drawRRect(
      visorRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFFFA53B).withValues(alpha: 0.88),
            const Color(0xFFEC6B0E).withValues(alpha: 0.72),
          ],
        ).createShader(visorRect.outerRect),
    );
    canvas.drawRRect(
      visorRect,
      Paint()
        ..color = glassFrame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    // Crisp specular shine across the orange visor
    canvas.drawLine(
      const Offset(-16, -34.5),
      const Offset(-2, -34.5),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    // Still draw subtle lower frames around eyes? No — keep eyes clear like the reference!
    final leftLens = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(-13.5, -17.5),
        width: 0.01,
        height: 0.01,
      ),
      const Radius.circular(0.01),
    );
    final rightLens = leftLens;
    final lensTint = Paint()..color = Colors.transparent;
    final framePaint = Paint()..color = Colors.transparent;

    canvas.drawRRect(leftLens, lensTint);
    canvas.drawRRect(rightLens, lensTint);
    canvas.drawRRect(leftLens, framePaint);
    canvas.drawRRect(rightLens, framePaint);

    // Glass bridge & temples
    canvas.drawLine(const Offset(-3, -18), const Offset(3, -18), framePaint);
    canvas.drawLine(
      const Offset(-24, -19),
      const Offset(-35, -19),
      framePaint..strokeWidth = 2.1,
    );
    canvas.drawLine(const Offset(24, -19), const Offset(35, -19), framePaint);

    // Crisp diagonal glass glare lines
    final glarePaint = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.45 : 0.65)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(-19, -14), const Offset(-14, -22), glarePaint);
    canvas.drawLine(const Offset(8, -14), const Offset(13, -22), glarePaint);
  }

  void _drawLeftArm(
    Canvas canvas, {
    required Color suitTop,
    required Color suitBottom,
    required Color skinTop,
    required Color skinBottom,
    required Color skinOutline,
    required Color metalLight,
    required double breathOffset,
  }) {
    canvas.save();
    canvas.translate(-30, 34);
    canvas.rotate(0.18 + breathOffset);

    // Upper arm + forearm matching the right arm length cleanly
    final armRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-9, -4, 15, 38),
      const Radius.circular(7.5),
    );
    canvas.drawRRect(
      armRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [suitTop, suitBottom],
        ).createShader(armRect.outerRect),
    );
    // Orange cuff trim (matching reference jacket)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-9, 28, 15, 5),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFF57E20),
    );
    // Glowing cyan-rimmed mini tablet held in left hand
    canvas.save();
    canvas.translate(-2.0, 29.0);
    canvas.rotate(-0.34);
    final tabletRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 22, height: 28),
      const Radius.circular(3.5),
    );
    canvas.drawRRect(
      tabletRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF28557A), Color(0xFF0E2A45)],
        ).createShader(tabletRect.outerRect),
    );
    canvas.drawRRect(
      tabletRect,
      Paint()
        ..color = const Color(0xFF35D6FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    // Mini glowing chat bubble icon on tablet screen
    canvas.drawCircle(
      const Offset(0, -2),
      4.2,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
    canvas.restore();
    // Matching rounded robotic hand with subtle thumb
    canvas.save();
    canvas.translate(-1.5, 38);
    final handStroke = Paint()
      ..color = skinOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final palmRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 14, height: 14),
      const Radius.circular(6.5),
    );
    final handPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [skinTop, skinBottom],
      ).createShader(palmRect.outerRect);
    for (final fingerX in const [-3.8, 0.0, 3.8]) {
      final finger = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(fingerX, 6.2), width: 3.6, height: 7.0),
        const Radius.circular(1.8),
      );
      canvas.drawRRect(finger, handPaint);
      canvas.drawRRect(finger, handStroke);
    }
    canvas.save();
    canvas.translate(7.2, 0.8);
    canvas.rotate(0.5);
    final thumb = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 3.8, height: 7.2),
      const Radius.circular(1.9),
    );
    canvas.drawRRect(thumb, handPaint);
    canvas.drawRRect(thumb, handStroke);
    canvas.restore();
    canvas.drawRRect(palmRect, handPaint);
    canvas.drawRRect(palmRect, handStroke);
    canvas.restore();

    canvas.restore();
  }

  void _drawRightWavingArm(
    Canvas canvas, {
    required double raise,
    required double waveOsc,
    required double waveArcAlpha,
    required Color suitTop,
    required Color suitBottom,
    required Color skinTop,
    required Color skinBottom,
    required Color skinOutline,
    required Color metalLight,
    required Color glowColor,
    required double sendingProgress,
  }) {
    // Upper arm rotates smoothly from neutral downward (-0.18) up outward (-1.60).
    final upperAngle = -0.18 - raise * 1.42 - sendingProgress * 0.35;
    // Forearm bends gracefully upward at the elbow and waves back & forth!
    final forearmAngle = -0.02 - raise * 1.50 + waveOsc * 0.34;

    canvas.save();
    canvas.translate(30, 34);
    canvas.rotate(upperAngle);

    // Upper arm segment with sky-blue sleeve highlight
    final upperRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-7, -4, 16, 24),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      upperRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4CAEE3), Color(0xFF213C59)],
        ).createShader(upperRect.outerRect),
    );

    // Elbow pivot -> forearm + articulated orange robotic joint
    canvas.translate(1.5, 18);
    canvas.rotate(forearmAngle);

    final forearmRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-7.5, -3, 15, 22),
      const Radius.circular(7.5),
    );
    canvas.drawRRect(
      forearmRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3E98CC), Color(0xFF192A40)],
        ).createShader(forearmRect.outerRect),
    );

    // Orange & slate metallic elbow joint ring
    canvas.drawCircle(
      const Offset(0, 0),
      6.2,
      Paint()..color = const Color(0xFF2A3642),
    );
    canvas.drawCircle(
      const Offset(0, 0),
      4.4,
      Paint()..color = const Color(0xFFF57E20),
    );
    canvas.drawCircle(
      const Offset(0, 0),
      6.2,
      Paint()
        ..color = metalLight.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Orange wrist cuff matching reference jacket
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-8, 13.5, 16, 5.5),
        const Radius.circular(2.75),
      ),
      Paint()..color = const Color(0xFFF57E20),
    );

    // Articulated slate-grey robotic hand with orange knuckle joints (5 fingers)
    canvas.save();
    canvas.translate(0, 24.5);
    final palmRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 17.5, height: 16.5),
      const Radius.circular(6.5),
    );
    final handPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF4B5D6F), Color(0xFF283440)],
      ).createShader(palmRect.outerRect);
    final handStroke = Paint()
      ..color = const Color(0xFF172028)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final jointPaint = Paint()..color = const Color(0xFFF57E20);

    // 4 fanned articulated fingers with orange joints
    const fingerSpecs = <({double x, double angle, double len})>[
      (x: -6.2, angle: 0.22, len: 10.5),
      (x: -2.1, angle: 0.07, len: 12.2),
      (x: 2.1, angle: -0.05, len: 11.6),
      (x: 6.2, angle: -0.20, len: 9.8),
    ];
    for (final f in fingerSpecs) {
      canvas.save();
      canvas.translate(f.x, 6.2);
      canvas.rotate(f.angle);
      final finger = RRect.fromRectAndRadius(
        Rect.fromLTWH(-1.9, 0, 3.8, f.len),
        const Radius.circular(1.9),
      );
      canvas.drawRRect(finger, handPaint);
      canvas.drawRRect(finger, handStroke);
      // Orange mid-knuckle & base joint accents
      canvas.drawRect(const Rect.fromLTWH(-1.6, 2.2, 3.2, 1.8), jointPaint);
      canvas.drawRect(Rect.fromLTWH(-1.5, f.len * 0.56, 3.0, 1.6), jointPaint);
      canvas.restore();
    }
    // Articulated thumb with orange joint
    canvas.save();
    canvas.translate(-8.8, 1.5);
    canvas.rotate(-0.62);
    final thumb = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 4.2, height: 9.4),
      const Radius.circular(2.1),
    );
    canvas.drawRRect(thumb, handPaint);
    canvas.drawRRect(thumb, handStroke);
    canvas.drawRect(const Rect.fromLTWH(-1.8, -1.0, 3.6, 1.8), jointPaint);
    canvas.restore();

    canvas.drawRRect(palmRect, handPaint);
    canvas.drawRRect(palmRect, handStroke);
    // Subtle dark palm grip pad detail
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(0, 1.0), width: 10.5, height: 7.5),
        const Radius.circular(3.5),
      ),
      Paint()..color = const Color(0xFF202B36),
    );

    // Subtle motion wave arcs around the waving hand
    if (waveArcAlpha > 0.05) {
      final arcPaint = Paint()
        ..color = glowColor.withValues(
          alpha: (0.72 * waveArcAlpha).clamp(0.0, 1.0),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        const Rect.fromLTWH(-18, -4, 14, 18),
        math.pi * 0.65,
        math.pi * 0.65,
        false,
        arcPaint,
      );
      canvas.drawArc(
        const Rect.fromLTWH(5, -4, 14, 18),
        -math.pi * 0.3,
        math.pi * 0.65,
        false,
        arcPaint,
      );
    }

    canvas.restore(); // end hand
    canvas.restore(); // end right arm
  }

  void _drawHiBadge(
    Canvas canvas,
    Offset center, {
    required double opacity,
    required bool isDark,
    required Color accentColor,
  }) {
    final bg = (isDark ? AppColors.accentHighlight : accentColor).withValues(
      alpha: opacity,
    );
    final fg = (isDark ? AppColors.baseScreen : Colors.white).withValues(
      alpha: opacity,
    );

    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 44, height: 25),
      const Radius.circular(12.5),
    );
    final path = Path()
      ..addRRect(badgeRect)
      ..moveTo(center.dx - 10, center.dy + 11)
      ..lineTo(center.dx - 16, center.dy + 17)
      ..lineTo(center.dx - 4, center.dy + 12)
      ..close();

    canvas.drawPath(path, Paint()..color = bg);

    final textPainter = TextPainter(
      text: TextSpan(
        text: 'Hi!',
        style: TextStyle(
          color: fg,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );
  }

  void _drawSparkle(
    Canvas canvas,
    Offset center, {
    required double radius,
    required Color color,
  }) {
    final inner = radius * 0.26;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy - inner,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy + inner,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy + inner,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy - inner,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RobotBoyPainter oldDelegate) {
    return oldDelegate.introProgress != introProgress ||
        oldDelegate.idleProgress != idleProgress ||
        oldDelegate.typingProgress != typingProgress ||
        oldDelegate.sendingProgress != sendingProgress ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accentColor != accentColor;
  }
}
