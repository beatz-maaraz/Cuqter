import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

/// Expression mood for the [EmptyChatListState] mascot.
enum MascotMood {
  /// Default friendly waving mascot for the All tab.
  waving,

  /// Curious, alert expression ready to read new messages (Unread tab).
  curious,

  /// Warm, welcoming, lively expression inviting conversations (Groups tab).
  lively,
}

/// Warm, engaging empty state displayed in the chat list when no conversations
/// exist yet. Places the animated waving mascot at the top, followed by a
/// horizontal layered row of overlapping circular user avatars, and the
/// primary "Start Chat" button underneath.
class EmptyChatListState extends StatefulWidget {
  /// Called when the user taps the "Start Chat" button.
  final VoidCallback onStartChat;

  /// Optional profile image URLs (or asset paths) displayed in the overlapping
  /// circular avatar row beneath the mascot. Remaining slots fall back to
  /// stylized placeholder user avatars so the layered row stays balanced.
  final List<String> avatarUrls;

  /// Visual expression mood of the mascot.
  final MascotMood mood;

  /// Whether to show the primary "Start Chat" button below the avatars.
  final bool showStartChatButton;

  /// Optional callback to show a "Create Group" button with a "Soon" badge
  /// beneath the "Start Chat" button (used on the Groups tab).
  final VoidCallback? onCreateGroup;

  /// Optional subtle status text displayed below the avatars (e.g., on Unread).
  final String? subtitleText;

  /// Whether to show the horizontal layered row of circular avatars.
  final bool showAvatarRow;

  const EmptyChatListState({
    super.key,
    required this.onStartChat,
    this.avatarUrls = const [],
    this.mood = MascotMood.waving,
    this.showStartChatButton = true,
    this.onCreateGroup,
    this.subtitleText,
    this.showAvatarRow = true,
  });

  @override
  State<EmptyChatListState> createState() => _EmptyChatListStateState();
}

class _EmptyChatListStateState extends State<EmptyChatListState>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _ambientController;
  late final AnimationController _tapPulseController;

  late final Animation<double> _mascotFade;
  late final Animation<double> _mascotScale;
  late final Animation<double> _contentFade;
  late final Animation<Offset> _contentSlide;

  bool _reduceMotion = false;
  bool _animationsConfigured = false;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    );

    _tapPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );

    _mascotFade = Tween<double>(begin: 0.15, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
      ),
    );

    _mascotScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.78, curve: Curves.easeOutBack),
      ),
    );

    _contentFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.28, 1.0, curve: Curves.easeOut),
    );

    _contentSlide =
        Tween<Offset>(begin: const Offset(0.0, 0.14), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.28, 1.0, curve: Curves.easeOutCubic),
          ),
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
        _entranceController.stop();
        _entranceController.value = 1.0;
        _ambientController.stop();
        _ambientController.value = 0.18;
      } else {
        if (!_entranceController.isCompleted &&
            !_entranceController.isAnimating) {
          _entranceController.forward(from: _entranceController.value);
        }
        if (!_ambientController.isAnimating) {
          _ambientController.repeat();
        }
      }
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _ambientController.dispose();
    _tapPulseController.dispose();
    super.dispose();
  }

  void _onMascotTap() {
    if (_reduceMotion) return;
    HapticFeedback.selectionClick();
    _tapPulseController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final buttonBackground = isDark
        ? AppColors.accentHighlight
        : colorScheme.primary;
    final buttonForeground = isDark
        ? AppColors.baseScreen
        : colorScheme.onPrimary;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Animated mascot at the top (interactive composite for Groups)
              FadeTransition(
                opacity: _mascotFade,
                child: ScaleTransition(
                  scale: _mascotScale,
                  child: Semantics(
                    label: switch (widget.mood) {
                      MascotMood.waving => 'Friendly waving chat mascot',
                      MascotMood.curious =>
                        'Curious alert chat mascot ready for unread messages',
                      MascotMood.lively =>
                        'Interactive composite group chat mascot',
                    },
                    button: widget.mood == MascotMood.lively,
                    image: true,
                    child: GestureDetector(
                      onTap: widget.mood == MascotMood.lively
                          ? _onMascotTap
                          : null,
                      child: SizedBox(
                        width: 172,
                        height: 152,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _ambientController,
                              _tapPulseController,
                            ]),
                            builder: (context, _) {
                              if (widget.mood == MascotMood.lively) {
                                return CustomPaint(
                                  size: const Size(172, 152),
                                  painter: _GroupsCompositeMascotPainter(
                                    progress: _ambientController.value,
                                    tapPulse: _tapPulseController.value,
                                    isDark: isDark,
                                    accentColor: colorScheme.primary,
                                  ),
                                );
                              }
                              return CustomPaint(
                                size: const Size(172, 152),
                                painter: _WavingMascotPainter(
                                  progress: _ambientController.value,
                                  isDark: isDark,
                                  accentColor: colorScheme.primary,
                                  mood: widget.mood,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Layered overlapping avatar row + primary Start Chat button
              FadeTransition(
                opacity: _contentFade,
                child: SlideTransition(
                  position: _contentSlide,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.showAvatarRow)
                        _LayeredAvatarRow(
                          avatarUrls: widget.avatarUrls,
                          isDark: isDark,
                        ),
                      if (widget.subtitleText != null) ...[
                        if (widget.showAvatarRow) const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceCard(isDark),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.dividerColor(isDark),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            widget.subtitleText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted(isDark),
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                      if (widget.showStartChatButton) ...[
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: widget.onStartChat,
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('Start Chat'),
                          style: FilledButton.styleFrom(
                            backgroundColor: buttonBackground,
                            foregroundColor: buttonForeground,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 13,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 0,
                          ),
                        ),
                      ],
                      if (widget.onCreateGroup != null) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: widget.onCreateGroup,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textMain(isDark),
                            backgroundColor: AppColors.surfaceCard(isDark),
                            side: BorderSide(
                              color: AppColors.dividerColor(isDark),
                              width: 1.2,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 11,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.group_add_rounded, size: 18),
                              const SizedBox(width: 8),
                              const Text(
                                'Create Group',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.textMain(
                                    isDark,
                                  ).withValues(alpha: isDark ? 0.14 : 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Soon',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textMuted(isDark),
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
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

/// Horizontal, layered row of 5 slightly overlapping circular user avatars
/// with the center avatar rendered prominently on top.
class _LayeredAvatarRow extends StatelessWidget {
  final List<String> avatarUrls;
  final bool isDark;

  const _LayeredAvatarRow({required this.avatarUrls, required this.isDark});

  static const _slotSpecs = <({double left, double size})>[
    (left: 0, size: 36),
    (left: 30, size: 42),
    (left: 61, size: 48),
    (left: 98, size: 42),
    (left: 134, size: 36),
  ];

  // Paint outer avatars first, then inner, then the center avatar on top.
  static const _paintOrder = <int>[0, 4, 1, 3, 2];

  ImageProvider? _resolveImage(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http')) {
      return ResizeImage(
        CachedNetworkImageProvider(trimmed),
        width: 128,
        height: 128,
      );
    }
    return AssetImage(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final ringColor = AppColors.primaryBg(isDark);
    final borderColor = AppColors.dividerColor(isDark);

    const placeholderFillsDark = <Color>[
      Color(0xFF1F1F23),
      Color(0xFF2B2B31),
      Color(0xFF3A3A42),
      Color(0xFF2B2B31),
      Color(0xFF1F1F23),
    ];
    const placeholderFillsLight = <Color>[
      Color(0xFFE4E4E7),
      Color(0xFFD4D4D8),
      Color(0xFFC4C4CC),
      Color(0xFFD4D4D8),
      Color(0xFFE4E4E7),
    ];
    final placeholderFills = isDark
        ? placeholderFillsDark
        : placeholderFillsLight;
    final iconColor = isDark
        ? AppColors.darkTextPrimary.withValues(alpha: 0.78)
        : AppColors.lightTextPrimary.withValues(alpha: 0.68);

    // Map provided avatar URLs center-outward so the frontmost avatars get
    // real user photos first.
    final urlBySlot = List<String>.filled(_slotSpecs.length, '');
    const fillPriority = <int>[2, 1, 3, 0, 4];
    for (var i = 0; i < avatarUrls.length && i < fillPriority.length; i++) {
      urlBySlot[fillPriority[i]] = avatarUrls[i];
    }

    return Semantics(
      label: 'User profile avatars',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: 170,
        height: 54,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final index in _paintOrder)
              Positioned(
                left: _slotSpecs[index].left,
                top: (54 - _slotSpecs[index].size) / 2,
                child: Container(
                  width: _slotSpecs[index].size,
                  height: _slotSpecs[index].size,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: ringColor,
                    shape: BoxShape.circle,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: placeholderFills[index],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: borderColor,
                        width: index == 2 ? 1.2 : 0.9,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _buildAvatarContent(
                      url: urlBySlot[index],
                      iconColor: iconColor,
                      iconSize: _slotSpecs[index].size * 0.46,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarContent({
    required String url,
    required Color iconColor,
    required double iconSize,
  }) {
    final provider = _resolveImage(url);
    if (provider == null) {
      return Center(
        child: Icon(Icons.person_rounded, size: iconSize, color: iconColor),
      );
    }

    return Image(
      image: provider,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Center(
        child: Icon(Icons.person_rounded, size: iconSize, color: iconColor),
      ),
    );
  }
}

class _WavingMascotPainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final Color accentColor;
  final MascotMood mood;

  const _WavingMascotPainter({
    required this.progress,
    required this.isDark,
    required this.accentColor,
    this.mood = MascotMood.waving,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final phase = progress * 2 * math.pi;

    // Gentle vertical bobbing (slightly livelier for Groups).
    final double bobAmp = mood == MascotMood.lively ? 5.8 : 4.5;
    final floatOffset = math.sin(phase) * bobAmp;

    // Arm wave & head tilt tuned per mood.
    final double waveAngle;
    final double leftArmAngle;
    final double headTilt;
    if (mood == MascotMood.curious) {
      // Observant peering tilt — arms stay tucked/waiting rather than waving.
      waveAngle = 2.15 + 0.06 * math.sin(phase);
      leftArmAngle = 0.38 - 0.04 * math.sin(phase);
      headTilt = -0.095 + 0.03 * math.sin(phase);
    } else if (mood == MascotMood.lively) {
      // Warm, upbeat double welcome gesture.
      final env = math.sin(progress * math.pi * 2);
      waveAngle = 0.56 + 0.24 * env;
      leftArmAngle = -0.52 - 0.20 * env;
      headTilt = 0.05 * math.sin(phase);
    } else if (progress < 0.56) {
      final t = progress / 0.56;
      final envelope = math.sin(t * math.pi);
      waveAngle = 0.48 + envelope * (0.18 + 0.34 * math.sin(t * math.pi * 5));
      leftArmAngle = 0.45;
      headTilt = 0.045 * envelope * math.sin(t * math.pi * 2.5);
    } else {
      final t = (progress - 0.56) / 0.44;
      waveAngle = 0.48 - 0.08 * math.sin(t * math.pi);
      leftArmAngle = 0.45;
      headTilt = 0.0;
    }

    // Soft natural blink near the end of the cycle.
    double blinkFactor = 1.0;
    if (progress > 0.78 && progress < 0.87) {
      final b = (progress - 0.78) / 0.09;
      blinkFactor = 1.0 - 0.88 * math.sin(b * math.pi);
    }

    // Colors tuned for both Cuqter dark navy palette and light mode.
    final haloColor = isDark
        ? AppColors.interactiveFocus.withValues(alpha: 0.24)
        : accentColor.withValues(alpha: 0.16);
    final ringColor = isDark
        ? AppColors.accentHighlight.withValues(alpha: 0.18)
        : accentColor.withValues(alpha: 0.18);
    final bodyTopColor = isDark
        ? AppColors.textPrimary
        : const Color(0xFFEAF4FB);
    final bodyBottomColor = isDark
        ? const Color(0xFFD4D4D8)
        : const Color(0xFFBBDDF2);
    final bodyOutlineColor = isDark
        ? const Color(0xFFA1A1AA).withValues(alpha: 0.45)
        : accentColor.withValues(alpha: 0.35);
    final faceColor = isDark
        ? const Color(0xFF06294A)
        : AppColors.persistentBar;
    final blushColor = const Color(
      0xFFF497A9,
    ).withValues(alpha: isDark ? 0.56 : 0.46);
    final sparkleGold = const Color(
      0xFFF7C97E,
    ).withValues(alpha: isDark ? 0.9 : 0.95);
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.28)
        : AppColors.persistentBar.withValues(alpha: 0.14);

    // 1. Soft circular backdrop glow + delicate ring
    final haloCenter = Offset(cx, cy + 2);
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [haloColor, haloColor.withValues(alpha: 0.0)],
      ).createShader(Rect.fromCircle(center: haloCenter, radius: 66));
    canvas.drawCircle(haloCenter, 66, haloPaint);

    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(haloCenter, 56, ringPaint);

    // 2. Grounded shadow scaling inversely with bob height
    final shadowScale = 1.0 - (floatOffset / 45.0);
    final shadowRect = Rect.fromCenter(
      center: Offset(cx - 2, size.height - 14),
      width: 66 * shadowScale,
      height: 10 * shadowScale,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. Floating mini speech bubble accent (top-left, clear of head)
    final bubbleFloat = math.sin(phase + 1.2) * 3.0;
    _drawMiniBubble(
      canvas,
      Offset(cx - 56, cy - 38 + bubbleFloat),
      isDark: isDark,
      accentColor: accentColor,
    );

    // 4. Warm four-point sparkles
    final sparklePulse1 = 0.72 + 0.28 * math.sin(phase + 0.6);
    final sparklePulse2 = 0.65 + 0.35 * math.sin(phase + 2.4);
    _drawSparkle(
      canvas,
      Offset(cx + 55, cy - 32 + math.sin(phase + 0.8) * 2.0),
      radius: 7.5 * sparklePulse1,
      color: sparkleGold.withValues(
        alpha: (sparkleGold.a * sparklePulse1).clamp(0.0, 1.0),
      ),
    );
    _drawSparkle(
      canvas,
      Offset(cx + 62, cy + 28 + math.sin(phase + 2.1) * 1.8),
      radius: 4.8 * sparklePulse2,
      color: (isDark ? AppColors.accentHighlight : accentColor).withValues(
        alpha: (0.75 * sparklePulse2).clamp(0.0, 1.0),
      ),
    );

    // 5. Mascot character group
    canvas.save();
    canvas.translate(cx - 4, cy + 4 + floatOffset);
    canvas.rotate(headTilt);

    final bodyGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [bodyTopColor, bodyBottomColor],
    );

    // Left arm (resting mitt for waving/curious, lifted welcoming arm for lively)
    canvas.save();
    canvas.translate(-40, mood == MascotMood.lively ? 6 : 11);
    canvas.rotate(leftArmAngle);
    final leftArmRect = RRect.fromRectAndRadius(
      mood == MascotMood.lively
          ? const Rect.fromLTWH(-9, -22, 14, 27)
          : const Rect.fromLTWH(-10, -7, 18, 14),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      leftArmRect,
      Paint()..shader = bodyGradient.createShader(leftArmRect.outerRect),
    );
    canvas.drawRRect(
      leftArmRect,
      Paint()
        ..color = bodyOutlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.restore();

    // Right waving arm (pivots smoothly outward from the shoulder)
    canvas.save();
    canvas.translate(39, 9);
    canvas.rotate(waveAngle);
    final rightArmPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-6, -24, 15, 29),
          const Radius.circular(7.5),
        ),
      );
    const armRect = Rect.fromLTWH(-6, -24, 15, 29);
    canvas.drawPath(
      rightArmPath,
      Paint()..shader = bodyGradient.createShader(armRect),
    );
    canvas.drawPath(
      rightArmPath,
      Paint()
        ..color = bodyOutlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Cute tiny wave motion arcs curving alongside the waving hand (only when waving)
    if (mood == MascotMood.waving && progress < 0.56) {
      final waveAlpha = (math.sin((progress / 0.56) * math.pi) * 0.6).clamp(
        0.0,
        1.0,
      );
      final motionArcPaint = Paint()
        ..color = (isDark ? AppColors.textPrimary : accentColor).withValues(
          alpha: waveAlpha,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        const Rect.fromLTWH(10, -28, 12, 16),
        -1.05,
        1.15,
        false,
        motionArcPaint,
      );
      canvas.drawArc(
        const Rect.fromLTWH(15, -32, 14, 22),
        -0.95,
        1.0,
        false,
        motionArcPaint,
      );
    }
    canvas.restore();

    // Chat-bubble mascot body with a cozy bottom-left tail
    final bodyPath = _buildMascotBodyPath();
    const bodyBounds = Rect.fromLTWH(-44, -38, 88, 84);
    canvas.drawPath(
      bodyPath,
      Paint()..shader = bodyGradient.createShader(bodyBounds),
    );
    canvas.drawPath(
      bodyPath,
      Paint()
        ..color = bodyOutlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Glossy forehead highlight for tactile warmth
    canvas.save();
    canvas.translate(-22, -20);
    canvas.rotate(-0.42);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 18, height: 7),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.white.withValues(alpha: isDark ? 0.5 : 0.72),
    );
    canvas.restore();

    // Subtle rosy cheeks
    final blushPaint = Paint()..color = blushColor;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-22, 8), width: 13, height: 7.5),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(22, 8), width: 13, height: 7.5),
      blushPaint,
    );

    // Expressive eyes & mouth tuned per mood
    final eyePaint = Paint()..color = faceColor;
    final catchlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92);
    final strokeFacePaint = Paint()
      ..color = faceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    if (mood == MascotMood.curious) {
      // Slow observant glance left <-> right, checking for new messages
      final double gazeX = math.sin(phase) * 2.8;
      final double browLift = 1.2 * math.sin(phase * 1.2).abs();

      // Alert asymmetric raised eyebrows (left slightly higher for curious peer)
      final leftBrow = Path()
        ..moveTo(-21.5, -14.8 - browLift)
        ..quadraticBezierTo(-14.5, -20.5 - browLift, -8.2, -15.8 - browLift);
      final rightBrow = Path()
        ..moveTo(8.2, -13.6 - browLift * 0.6)
        ..quadraticBezierTo(
          14.5,
          -17.8 - browLift * 0.6,
          21.5,
          -12.8 - browLift * 0.6,
        );
      canvas.drawPath(leftBrow, strokeFacePaint..strokeWidth = 2.2);
      canvas.drawPath(rightBrow, strokeFacePaint..strokeWidth = 2.2);

      // Slightly wider attentive eyes peering slightly forward & scanning
      final eyeHeight = math.max(2.4, 12.8 * blinkFactor);
      for (final eyeX in const [-14.5, 14.5]) {
        final eyeCenter = Offset(eyeX + gazeX, -2.5);
        final eyeRect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: eyeCenter, width: 8.6, height: eyeHeight),
          const Radius.circular(4.4),
        );
        canvas.drawRRect(eyeRect, eyePaint);
        if (blinkFactor > 0.55) {
          canvas.drawCircle(
            eyeCenter + const Offset(-1.6, -2.7),
            1.9,
            catchlightPaint,
          );
          canvas.drawCircle(
            eyeCenter + const Offset(1.8, 2.0),
            1.0,
            catchlightPaint,
          );
        }
      }

      // Quiet, expectant curious mouth (subtle small curve — waiting, not grinning)
      final curiousMouth = Path()
        ..moveTo(-4.8, 10.6)
        ..quadraticBezierTo(0.8, 12.8, 5.2, 9.6);
      canvas.drawPath(curiousMouth, strokeFacePaint..strokeWidth = 2.3);
    } else if (mood == MascotMood.lively) {
      // Warm happy arched eyes (^ ^) inviting group conversations
      for (final eyeX in const [-14.5, 14.5]) {
        final archPath = Path()
          ..moveTo(eyeX - 5.5, -0.5)
          ..quadraticBezierTo(eyeX, -8.5, eyeX + 5.5, -0.5);
        canvas.drawPath(archPath, strokeFacePaint..strokeWidth = 2.8);
      }

      // Wide, joyful warm smile
      final happySmile = Path()
        ..moveTo(-11.5, 7.8)
        ..quadraticBezierTo(0, 19.5, 11.5, 7.8);
      canvas.drawPath(happySmile, strokeFacePaint..strokeWidth = 2.8);
    } else {
      // Default friendly waving eyes + smile
      final eyeHeight = math.max(2.2, 10.5 * blinkFactor);
      for (final eyeX in const [-14.5, 14.5]) {
        final eyeRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(eyeX, -2),
            width: 7.6,
            height: eyeHeight,
          ),
          const Radius.circular(4),
        );
        canvas.drawRRect(eyeRect, eyePaint);
        if (blinkFactor > 0.55) {
          canvas.drawCircle(Offset(eyeX - 1.5, -4.2), 1.6, catchlightPaint);
        }
      }

      final smilePath = Path()
        ..moveTo(-8.5, 8.5)
        ..quadraticBezierTo(0, 16.5, 8.5, 8.5);
      canvas.drawPath(smilePath, strokeFacePaint..strokeWidth = 2.6);
    }

    canvas.restore();
  }

  Path _buildMascotBodyPath() {
    // Rounded speech-bubble body centered near (0, 0) with a gentle tail.
    final path = Path()
      ..moveTo(-12, -36)
      ..lineTo(12, -36)
      ..cubicTo(32, -36, 43, -24, 43, -4)
      ..lineTo(43, 6)
      ..cubicTo(43, 25, 31, 36, 12, 36)
      ..lineTo(-10, 36)
      // Cozy rounded speech-bubble tail at bottom-left
      ..quadraticBezierTo(-16, 44, -25, 45)
      ..quadraticBezierTo(-27, 45, -26, 41)
      ..quadraticBezierTo(-24, 37, -23, 34)
      ..cubicTo(-37, 30, -43, 19, -43, 6)
      ..lineTo(-43, -4)
      ..cubicTo(-43, -24, -32, -36, -12, -36)
      ..close();
    return path;
  }

  void _drawMiniBubble(
    Canvas canvas,
    Offset center, {
    required bool isDark,
    required Color accentColor,
  }) {
    final fillColor = isDark ? AppColors.persistentBar : Colors.white;
    final strokeColor = isDark
        ? AppColors.accentHighlight.withValues(alpha: 0.45)
        : accentColor.withValues(alpha: 0.4);
    final dotColor = isDark ? AppColors.accentHighlight : accentColor;

    final bubbleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 32, height: 22),
      const Radius.circular(11),
    );
    final bubblePath = Path()
      ..addRRect(bubbleRect)
      ..moveTo(center.dx + 4, center.dy + 9)
      ..quadraticBezierTo(
        center.dx + 10,
        center.dy + 15,
        center.dx + 13,
        center.dy + 14,
      )
      ..quadraticBezierTo(
        center.dx + 12,
        center.dy + 10,
        center.dx + 10,
        center.dy + 8,
      );

    canvas.drawPath(bubblePath, Paint()..color = fillColor);
    canvas.drawPath(
      bubblePath,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    final dotPaint = Paint()..color = dotColor;
    for (final dx in const [-7.0, 0.0, 7.0]) {
      canvas.drawCircle(Offset(center.dx + dx, center.dy), 2.1, dotPaint);
    }
  }

  void _drawSparkle(
    Canvas canvas,
    Offset center, {
    required double radius,
    required Color color,
  }) {
    final inner = radius * 0.28;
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
  bool shouldRepaint(covariant _WavingMascotPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.mood != mood;
  }
}

/// Interactive composite mascot for the Groups tab where smaller avatar-like
/// speech bubbles orbit, connect, and merge together to form the central
/// character — representing multiple participants in a lively group chat.
class _GroupsCompositeMascotPainter extends CustomPainter {
  final double progress;
  final double tapPulse;
  final bool isDark;
  final Color accentColor;

  const _GroupsCompositeMascotPainter({
    required this.progress,
    required this.tapPulse,
    required this.isDark,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final phase = progress * 2 * math.pi;

    // Interactive merge burst when tapped: satellites pull inward then spring out.
    final double pulseWave = math.sin(tapPulse * math.pi);
    final double mergePull = 0.10 * math.sin(phase * 2) + (0.34 * pulseWave);
    final double bodyScale = 1.0 + (0.06 * pulseWave);
    final double floatOffset = math.sin(phase) * 4.5;

    final haloColor = isDark
        ? AppColors.accentHighlight.withValues(alpha: 0.16 + 0.08 * pulseWave)
        : accentColor.withValues(alpha: 0.15 + 0.07 * pulseWave);
    final ringColor = isDark
        ? AppColors.textMuted(true).withValues(alpha: 0.24)
        : accentColor.withValues(alpha: 0.20);
    final bodyTop = isDark ? AppColors.textPrimary : const Color(0xFFEAF4FB);
    final bodyBottom = isDark
        ? const Color(0xFFD4D4D8)
        : const Color(0xFFCCE2F2);
    final lobeFill = isDark
        ? AppColors.darkSurfaceContainerHighest
        : const Color(0xFFE4E4E7);
    final outlineColor = isDark
        ? AppColors.darkModalBorder
        : accentColor.withValues(alpha: 0.32);
    final faceColor = isDark
        ? AppColors.darkBackground
        : AppColors.persistentBar;
    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.34)
        : AppColors.persistentBar.withValues(alpha: 0.14);

    // 1. Soft radial glow & subtle orbital ring
    final center = Offset(cx, cy + 2);
    canvas.drawCircle(
      center,
      68 + 6 * pulseWave,
      Paint()
        ..shader = RadialGradient(
          colors: [haloColor, haloColor.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: center, radius: 74)),
    );
    canvas.drawCircle(
      center,
      58 + 3 * pulseWave,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // 2. Ground shadow
    final shadowScale = 1.0 - (floatOffset / 45.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, size.height - 13),
        width: 72 * shadowScale,
        height: 10 * shadowScale,
      ),
      Paint()
        ..color = shadowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. Satellite mini avatar-bubbles that merge into the central character
    final bodyCenter = Offset(cx, cy + 4 + floatOffset);
    final satellites =
        <({Offset offset, double radius, bool isBubble, double p})>[
          (
            offset: Offset(-52, -26 + math.sin(phase + 0.5) * 4.0),
            radius: 15,
            isBubble: true,
            p: 0.0,
          ),
          (
            offset: Offset(53, -24 + math.sin(phase + 2.1) * 4.0),
            radius: 14,
            isBubble: false,
            p: 1.4,
          ),
          (
            offset: Offset(47, 25 + math.sin(phase + 3.6) * 3.5),
            radius: 13,
            isBubble: true,
            p: 2.8,
          ),
        ];

    final linkPaint = Paint()
      ..color = (isDark ? AppColors.textPrimary : accentColor).withValues(
        alpha: (0.18 + 0.24 * pulseWave).clamp(0.0, 1.0),
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final satelliteCenters = <Offset>[];
    for (final sat in satellites) {
      final adjusted = Offset(
        sat.offset.dx * (1.0 - mergePull),
        sat.offset.dy * (1.0 - mergePull),
      );
      final satCenter = bodyCenter + adjusted;
      satelliteCenters.add(satCenter);
      canvas.drawLine(bodyCenter, satCenter, linkPaint);
    }

    // 4. Merged composite central mascot body (main bubble + overlapping side lobes)
    canvas.save();
    canvas.translate(bodyCenter.dx, bodyCenter.dy);
    canvas.scale(bodyScale);

    // Back overlapping peer-bubble lobes visually fused behind the core
    final leftLobe = Offset(-28, -6 + math.sin(phase + 1.0) * 1.5);
    final rightLobe = Offset(28, -6 + math.sin(phase + 2.6) * 1.5);
    for (final lobe in [leftLobe, rightLobe]) {
      canvas.drawCircle(lobe, 22, Paint()..color = lobeFill);
      canvas.drawCircle(
        lobe,
        22,
        Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    // Main central speech-bubble body
    final coreRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(0, 2), width: 72, height: 62),
      const Radius.circular(28),
    );
    canvas.drawRRect(
      coreRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bodyTop, bodyBottom],
        ).createShader(coreRect.outerRect),
    );
    canvas.drawRRect(
      coreRect,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Tiny glossy forehead pill highlight
    canvas.save();
    canvas.translate(-16, -15);
    canvas.rotate(-0.38);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 15, height: 5.5),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.white.withValues(alpha: isDark ? 0.55 : 0.72),
    );
    canvas.restore();

    // Soft blush cheeks
    final blushPaint = Paint()
      ..color = const Color(0xFFF497A9).withValues(alpha: isDark ? 0.50 : 0.42);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-19, 9), width: 11, height: 6.5),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(19, 9), width: 11, height: 6.5),
      blushPaint,
    );

    // Warm, welcoming arched eyes (^ ^)
    final faceStroke = Paint()
      ..color = faceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (final eyeX in const [-12.5, 12.5]) {
      final arch = Path()
        ..moveTo(eyeX - 5.2, -0.5)
        ..quadraticBezierTo(eyeX, -8.2, eyeX + 5.2, -0.5);
      canvas.drawPath(arch, faceStroke);
    }

    // Wide joyful smile inviting group conversation
    final smile = Path()
      ..moveTo(-10.5, 8.2)
      ..quadraticBezierTo(0, 18.8, 10.5, 8.2);
    canvas.drawPath(smile, faceStroke);

    canvas.restore();

    // 5. Draw orbiting mini avatar & speech-bubble nodes on top
    for (int i = 0; i < satellites.length; i++) {
      final sat = satellites[i];
      final satCenter = satelliteCenters[i];
      final fillColor = isDark
          ? (i == 1
                ? AppColors.darkSurfaceContainerHigh
                : AppColors.accentHighlight.withValues(alpha: 0.94))
          : (i == 1
                ? const Color(0xFFF4F4F5)
                : accentColor.withValues(alpha: 0.92));
      final iconFg = isDark
          ? (i == 1 ? AppColors.textPrimary : AppColors.darkBackground)
          : (i == 1 ? AppColors.lightTextPrimary : Colors.white);

      canvas.drawCircle(satCenter, sat.radius, Paint()..color = fillColor);
      canvas.drawCircle(
        satCenter,
        sat.radius,
        Paint()
          ..color = outlineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );

      if (sat.isBubble && i == 0) {
        // Three animated typing dots representing active group chat
        for (int d = -1; d <= 1; d++) {
          final dy = math.sin(phase * 2.2 + d * 0.9) * 1.4;
          canvas.drawCircle(
            satCenter + Offset(d * 4.6, dy),
            1.7,
            Paint()..color = iconFg,
          );
        }
      } else {
        // Minimal stylized mini user avatar silhouette
        canvas.drawCircle(
          satCenter + const Offset(0, -3.2),
          3.4,
          Paint()..color = iconFg,
        );
        canvas.drawArc(
          Rect.fromCenter(
            center: satCenter + const Offset(0, 6.8),
            width: 11.5,
            height: 9.0,
          ),
          math.pi,
          math.pi,
          true,
          Paint()..color = iconFg,
        );
      }
    }

    // 6. Sparkle accents when lively / tapped
    final sparkleAlpha = (0.72 + 0.28 * pulseWave).clamp(0.0, 1.0);
    final sparkleColor = (isDark ? AppColors.textPrimary : accentColor)
        .withValues(alpha: sparkleAlpha);
    _drawMiniSparkle(
      canvas,
      Offset(cx - 42, cy - 48 + math.sin(phase + 0.7) * 2.0),
      5.5 * (1.0 + 0.25 * pulseWave),
      sparkleColor,
    );
    _drawMiniSparkle(
      canvas,
      Offset(cx + 38, cy - 44 + math.sin(phase + 2.2) * 2.0),
      6.2 * (1.0 + 0.25 * pulseWave),
      sparkleColor,
    );
  }

  void _drawMiniSparkle(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GroupsCompositeMascotPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.tapPulse != tapPulse ||
        oldDelegate.isDark != isDark ||
        oldDelegate.accentColor != accentColor;
  }
}
