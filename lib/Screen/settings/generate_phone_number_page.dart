import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/home/desktop_navigation_screen.dart';
import 'package:cuqter/Screen/home/navigation_screen.dart';
import 'package:cuqter/responsive/responsive_layout.dart';
import 'package:cuqter/services/virtual_number_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';
import 'package:cuqter/widgets/cuqter_confirm_dialog.dart';
import 'package:cuqter/widgets/session_validator_wrapper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Dedicated page allowing users to generate a unique permanent virtual phone
/// number via an inline slot-machine lucky-spin animation, copy it, toggle
/// profile visibility, and remove it (enforcing a strict 90-day cooldown).
class GeneratePhoneNumberPage extends StatefulWidget {
  /// When `true`, automatically starts the lucky-spin animation once account
  /// eligibility finishes loading.
  final bool autoStartSpin;

  /// When `true`, this screen acts as a post-login onboarding step and routes
  /// into the main Cuqter home screen on Skip / Continue.
  final bool continueToHomeOnDone;

  const GeneratePhoneNumberPage({
    super.key,
    this.autoStartSpin = false,
    this.continueToHomeOnDone = false,
  });

  @override
  State<GeneratePhoneNumberPage> createState() =>
      _GeneratePhoneNumberPageState();
}

class _GeneratePhoneNumberPageState extends State<GeneratePhoneNumberPage>
    with SingleTickerProviderStateMixin {
  static const int _reelCount = 10;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final List<FixedExtentScrollController> _reelControllers = List.generate(
    _reelCount,
    (_) => FixedExtentScrollController(initialItem: 0),
  );
  final List<bool> _reelLocked = List.filled(_reelCount, false);
  final List<Timer> _spinTimers = [];

  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  String? _virtualNumber;
  bool _showNumber = false;
  bool _isOnCooldown = false;
  int _remainingCooldownDays = 0;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isSpinning = false;
  bool _isAssigning = false;
  bool _allReelsSettled = false;
  bool _justSettled = false;
  bool _autoSpinTriggered = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnim = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );
    _loadVirtualNumber();
  }

  @override
  void dispose() {
    for (final timer in _spinTimers) {
      timer.cancel();
    }
    for (final controller in _reelControllers) {
      controller.dispose();
    }
    _pulseController.dispose();
    super.dispose();
  }

  void _cancelSpinTimers() {
    for (final timer in _spinTimers) {
      timer.cancel();
    }
    _spinTimers.clear();
  }

  Future<void> _loadVirtualNumber() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        final doc = await _firestore.collection('users').doc(uid).get();
        final data = doc.data();
        if (data != null) {
          _virtualNumber = VirtualNumberService.readAssignedNumber(data);
          _showNumber = data['showVirtualNumber'] == true;
          _isOnCooldown =
              _virtualNumber == null && VirtualNumberService.isOnCooldown(data);
          _remainingCooldownDays = _isOnCooldown
              ? VirtualNumberService.remainingCooldownDays(data)
              : 0;
        }
      }
    } catch (e) {
      debugPrint('Error loading virtual phone number: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        if (widget.autoStartSpin &&
            !_autoSpinTriggered &&
            _virtualNumber == null &&
            !_isOnCooldown) {
          _autoSpinTriggered = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _startInlineLuckySpin();
          });
        }
      }
    }
  }

  Future<void> _startInlineLuckySpin() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null ||
        _isBusy ||
        _isSpinning ||
        _isAssigning ||
        _isOnCooldown ||
        _virtualNumber != null) {
      return;
    }

    _cancelSpinTimers();
    for (var i = 0; i < _reelCount; i++) {
      if (_reelControllers[i].hasClients) {
        _reelControllers[i].jumpToItem(0);
      }
      _reelLocked[i] = false;
    }
    setState(() {
      _isSpinning = true;
      _isAssigning = false;
      _allReelsSettled = false;
      _justSettled = false;
    });
    _pulseController.repeat(reverse: true);
    HapticFeedback.lightImpact();

    final uniqueNumber = await VirtualNumberService.generateUniqueNumber(
      firestore: _firestore,
    );
    if (!mounted) return;

    final targetDigits = VirtualNumberService.extractDigits(uniqueNumber);

    const baseMs = 680;
    const stepMs = 110;

    for (var i = 0; i < _reelCount; i++) {
      final durationMs = baseMs + (i * stepMs);
      final loops = 2 + (i % 4);
      final targetIndex = (loops * 10) + targetDigits[i];

      if (_reelControllers[i].hasClients) {
        _reelControllers[i].animateToItem(
          targetIndex,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.easeOutQuart,
        );
      }

      _spinTimers.add(
        Timer(Duration(milliseconds: durationMs), () {
          if (!mounted) return;
          HapticFeedback.selectionClick();
          setState(() => _reelLocked[i] = true);
        }),
      );
    }

    const totalMs = baseMs + ((_reelCount - 1) * stepMs) + 60;
    _spinTimers.add(
      Timer(const Duration(milliseconds: totalMs), () {
        if (!mounted) return;
        _assignSettledNumber(uid, uniqueNumber);
      }),
    );
  }

  Future<void> _assignSettledNumber(String uid, String number) async {
    setState(() {
      _isSpinning = false;
      _isAssigning = true;
    });
    try {
      await VirtualNumberService.assignVirtualNumber(
        uid: uid,
        number: number,
        showVirtualNumber: _showNumber,
        firestore: _firestore,
      );
      if (!mounted) return;
      _pulseController.stop();
      _pulseController.value = 0;
      HapticFeedback.mediumImpact();
      // Hold the locked-in inverted reels briefly so the user sees the final
      // number settle before morphing into the permanent card.
      setState(() {
        _isAssigning = false;
        _allReelsSettled = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 380));
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _allReelsSettled = false;
        _justSettled = true;
        _virtualNumber = number;
        _isOnCooldown = false;
        _remainingCooldownDays = 0;
      });
      showCustomSnackBar(
        context,
        'Permanent virtual number assigned',
        type: SnackBarType.success,
      );
    } catch (_) {
      if (!mounted) return;
      _pulseController.stop();
      _pulseController.value = 0;
      setState(() {
        _isAssigning = false;
        _isSpinning = false;
        _allReelsSettled = false;
        for (var i = 0; i < _reelCount; i++) {
          _reelLocked[i] = false;
        }
      });
      showCustomSnackBar(
        context,
        'Could not assign number. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _copyNumber() async {
    final number = _virtualNumber;
    if (number == null || number.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    showCustomSnackBar(
      context,
      'Number copied to clipboard',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleShowNumber(bool value) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final previous = _showNumber;
    setState(() => _showNumber = value);
    HapticFeedback.selectionClick();
    try {
      await _firestore.collection('users').doc(uid).update({
        'showVirtualNumber': value,
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _showNumber = previous);
      showCustomSnackBar(
        context,
        'Could not update visibility setting.',
        isError: true,
      );
    }
  }

  Future<void> _confirmRemoveNumber() async {
    final number = _virtualNumber;
    if (number == null || number.isEmpty || _isBusy) return;

    final confirmed = await CuqterConfirmDialog.show(
      context: context,
      title: 'Remove Number?',
      badgeLabel: number,
      badgeIcon: Icons.phone_outlined,
      message: VirtualNumberService.enforceCooldown
          ? 'Delete this virtual number from your account? You will not be able to generate a new number for ${VirtualNumberService.cooldownDays} days.'
          : 'Delete this virtual number from your account? It will no longer appear on your profile.',
      confirmLabel: 'Remove',
      confirmIcon: Icons.delete_outline_rounded,
      icon: Icons.delete_outline_rounded,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;

    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    setState(() => _isBusy = true);
    try {
      await VirtualNumberService.deleteVirtualNumber(
        uid: uid,
        firestore: _firestore,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      _cancelSpinTimers();
      for (var i = 0; i < _reelCount; i++) {
        _reelLocked[i] = false;
      }
      setState(() {
        _virtualNumber = null;
        _showNumber = false;
        _justSettled = false;
        _allReelsSettled = false;
        _isOnCooldown = VirtualNumberService.enforceCooldown;
        _remainingCooldownDays = VirtualNumberService.enforceCooldown
            ? VirtualNumberService.cooldownDays
            : 0;
        _isBusy = false;
      });
      showCustomSnackBar(
        context,
        VirtualNumberService.enforceCooldown
            ? 'Number removed. Cooldown started (${VirtualNumberService.cooldownDays} days).'
            : 'Virtual number removed',
        type: SnackBarType.info,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      showCustomSnackBar(
        context,
        'Could not remove number. Please try again.',
        isError: true,
      );
    }
  }

  Widget _buildInfoRow({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required Color fg,
    required Color muted,
    required Color divider,
    required Color elevated,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: context.dp(32),
          height: context.dp(32),
          decoration: BoxDecoration(
            color: elevated,
            borderRadius: BorderRadius.circular(context.dp(10)),
            border: Border.all(color: divider),
          ),
          child: Center(
            child: huge.HugeIcon(
              icon: icon,
              size: context.dp(15),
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
                  fontSize: context.sp(13.5),
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              SizedBox(height: context.dp(2)),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: context.sp(12),
                  color: muted,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel(String text, bool isDark) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(8)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: context.sp(11.5),
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: AppColors.textMuted(isDark),
        ),
      ),
    );
  }

  Widget _buildReel({
    required int index,
    required bool isDark,
    required Color fg,
    required Color muted,
    required Color divider,
  }) {
    final isLocked = _reelLocked[index] || _allReelsSettled;
    final isRolling = _isSpinning || _isAssigning;

    final tileBg = _allReelsSettled
        ? (isDark ? Colors.white : Colors.black)
        : (isLocked
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.08))
              : AppColors.elevatedSurface(isDark));
    final digitColor = _allReelsSettled
        ? (isDark ? Colors.black : Colors.white)
        : (isLocked ? fg : (isRolling ? muted : fg));
    final borderColor = _allReelsSettled
        ? (isDark ? Colors.white : Colors.black)
        : (isLocked
              ? fg.withValues(alpha: 0.65)
              : divider.withValues(alpha: 0.9));

    return RepaintBoundary(
      child: AnimatedScale(
        scale: _allReelsSettled ? 1.045 : 1.0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: context.dp(34),
          height: context.dp(52),
          decoration: BoxDecoration(
            color: tileBg,
            borderRadius: BorderRadius.circular(context.dp(10)),
            border: Border.all(color: borderColor, width: isLocked ? 1.3 : 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.dp(9)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ListWheelScrollView.useDelegate(
                  controller: _reelControllers[index],
                  physics: const NeverScrollableScrollPhysics(),
                  itemExtent: context.dp(52),
                  diameterRatio: 2.4,
                  perspective: 0.0018,
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: 200,
                    builder: (_, itemIndex) {
                      final digit = itemIndex % 10;
                      return Center(
                        child: Text(
                          '$digit',
                          style: TextStyle(
                            fontSize: context.sp(22),
                            fontWeight: FontWeight.w800,
                            color: digitColor,
                            height: 1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Zero-saveLayer fade edges (avoids 10x GPU ShaderMask passes)
                if (!_allReelsSettled) ...[
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: context.dp(12),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [tileBg, tileBg.withValues(alpha: 0.0)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: context.dp(12),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [tileBg, tileBg.withValues(alpha: 0.0)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardHeader({
    required bool isDark,
    required Color fg,
    required Color muted,
    required Color divider,
    required Color elevated,
    required String statusLabel,
    required bool highlightStatus,
    bool showPulseDot = false,
  }) {
    final pillBg = highlightStatus
        ? (isDark ? Colors.white : Colors.black)
        : elevated;
    final pillFg = highlightStatus
        ? (isDark ? Colors.black : Colors.white)
        : muted;

    return Row(
      children: [
        Container(
          width: context.dp(28),
          height: context.dp(28),
          decoration: BoxDecoration(
            color: elevated,
            borderRadius: BorderRadius.circular(context.dp(9)),
            border: Border.all(color: divider),
          ),
          child: Center(
            child: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedCall02,
              size: context.dp(14),
              color: fg,
              strokeWidth: 2,
            ),
          ),
        ),
        SizedBox(width: context.dp(8)),
        Text(
          'CUQTER VIRTUAL',
          style: TextStyle(
            fontSize: context.sp(10.5),
            fontWeight: FontWeight.w800,
            letterSpacing: 1.15,
            color: muted,
          ),
        ),
        const Spacer(),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(9),
            vertical: context.dp(4),
          ),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(context.dp(20)),
            border: Border.all(
              color: highlightStatus ? Colors.transparent : divider,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showPulseDot) ...[
                AnimatedBuilder(
                  animation: _pulseAnim,
                  builder: (_, _) => Container(
                    width: context.dp(6),
                    height: context.dp(6),
                    decoration: BoxDecoration(
                      color: pillFg.withValues(
                        alpha: 0.45 + (0.55 * _pulseAnim.value),
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                SizedBox(width: context.dp(5)),
              ] else if (highlightStatus) ...[
                huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedTick02,
                  size: context.dp(11),
                  color: pillFg,
                  strokeWidth: 2.5,
                ),
                SizedBox(width: context.dp(4)),
              ],
              Text(
                statusLabel,
                style: TextStyle(
                  fontSize: context.sp(9.5),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: pillFg,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFeatureChip({
    required List<List<dynamic>> icon,
    required String label,
    required Color fg,
    required Color muted,
    required Color divider,
    required Color elevated,
  }) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(6),
          vertical: context.dp(7),
        ),
        decoration: BoxDecoration(
          color: elevated.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(context.dp(10)),
          border: Border.all(color: divider.withValues(alpha: 0.75)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            huge.HugeIcon(
              icon: icon,
              size: context.dp(12.5),
              color: fg.withValues(alpha: 0.85),
              strokeWidth: 1.9,
            ),
            SizedBox(width: context.dp(4)),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineSpinnerCard(
    bool isDark,
    Color fg,
    Color muted,
    Color divider,
    Color elevated,
  ) {
    final isRolling = _isSpinning || _isAssigning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCardHeader(
          isDark: isDark,
          fg: fg,
          muted: muted,
          divider: divider,
          elevated: elevated,
          statusLabel: _allReelsSettled
              ? 'LOCKED IN'
              : (_isAssigning
                    ? 'ASSIGNING'
                    : (_isSpinning ? 'ROLLING' : 'READY')),
          highlightStatus: _allReelsSettled,
          showPulseDot: isRolling,
        ),
        SizedBox(height: context.dp(18)),
        Text(
          isRolling ? 'Rolling Your Lucky Number' : 'Claim Your Virtual Line',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: context.sp(17.5),
            fontWeight: FontWeight.w800,
            letterSpacing: -0.25,
            color: fg,
          ),
        ),
        SizedBox(height: context.dp(5)),
        Text(
          isRolling
              ? 'Locking in a unique permanent number for your account.'
              : 'Spin the reels to get a private number you can share safely.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: context.sp(12.5),
            color: muted,
            height: 1.38,
          ),
        ),
        SizedBox(height: context.dp(18)),
        // Recessed precision slot-machine tray
        AnimatedBuilder(
          animation: _pulseAnim,
          builder: (context, child) {
            final trayBorder = isRolling
                ? fg.withValues(alpha: 0.28 + (0.38 * _pulseAnim.value))
                : divider;
            return Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(16),
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0A0A0C)
                    : const Color(0xFFF3F3F5),
                borderRadius: BorderRadius.circular(context.dp(18)),
                border: Border.all(
                  color: trayBorder,
                  width: isRolling ? 1.4 : 1.1,
                ),
              ),
              child: child,
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(10),
                  vertical: context.dp(3.5),
                ),
                decoration: BoxDecoration(
                  color: elevated,
                  borderRadius: BorderRadius.circular(context.dp(20)),
                  border: Border.all(color: divider),
                ),
                child: Text(
                  'IN  +91',
                  style: TextStyle(
                    fontSize: context.sp(10.5),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              SizedBox(height: context.dp(14)),
              Stack(
                alignment: Alignment.center,
                children: [
                  // Subtle center focus guide band across the reels
                  Container(
                    height: context.dp(34),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.035)
                          : Colors.black.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(context.dp(10)),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 5; i++) ...[
                          if (i > 0) SizedBox(width: context.dp(3.5)),
                          _buildReel(
                            index: i,
                            isDark: isDark,
                            fg: fg,
                            muted: muted,
                            divider: divider,
                          ),
                        ],
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(6),
                          ),
                          child: Text(
                            '–',
                            style: TextStyle(
                              fontSize: context.sp(18),
                              fontWeight: FontWeight.w700,
                              color: muted,
                            ),
                          ),
                        ),
                        for (var i = 5; i < 10; i++) ...[
                          if (i > 5) SizedBox(width: context.dp(3.5)),
                          _buildReel(
                            index: i,
                            isDark: isDark,
                            fg: fg,
                            muted: muted,
                            divider: divider,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: context.dp(14)),
        Row(
          children: [
            _buildFeatureChip(
              icon: huge.HugeIcons.strokeRoundedSparkles,
              label: 'Unique',
              fg: fg,
              muted: muted,
              divider: divider,
              elevated: elevated,
            ),
            SizedBox(width: context.dp(8)),
            _buildFeatureChip(
              icon: huge.HugeIcons.strokeRoundedLockPassword,
              label: 'Private',
              fg: fg,
              muted: muted,
              divider: divider,
              elevated: elevated,
            ),
            SizedBox(width: context.dp(8)),
            _buildFeatureChip(
              icon: huge.HugeIcons.strokeRoundedShieldEnergy,
              label: 'Permanent',
              fg: fg,
              muted: muted,
              divider: divider,
              elevated: elevated,
            ),
          ],
        ),
        SizedBox(height: context.dp(16)),
        SizedBox(
          height: context.dp(48),
          child: FilledButton.icon(
            onPressed: (_isBusy || isRolling) ? null : _startInlineLuckySpin,
            icon: isRolling
                ? SizedBox(
                    width: context.dp(16),
                    height: context.dp(16),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: isDark ? Colors.black : Colors.white,
                    ),
                  )
                : huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedSparkles,
                    size: context.dp(18),
                    color: isDark ? Colors.black : Colors.white,
                  ),
            label: Text(
              _isAssigning
                  ? 'Assigning Number...'
                  : (_isSpinning ? 'Spinning...' : 'Generate Number'),
              style: TextStyle(
                fontSize: context.sp(14.5),
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: isDark ? Colors.white : Colors.black,
              foregroundColor: isDark ? Colors.black : Colors.white,
              disabledBackgroundColor: (isDark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.45),
              disabledForegroundColor: isDark ? Colors.black : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(14)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _goToHome() {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const SessionValidatorWrapper(
          child: ResponsiveLayout(
            mobileLayout: NavigationScreen(),
            desktopLayout: DesktopNavigationScreen(),
          ),
        ),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: child,
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final divider = AppColors.dividerColor(isDark);
    final elevated = AppColors.elevatedSurface(isDark);
    final lockBack =
        _isSpinning ||
        _isAssigning ||
        _allReelsSettled ||
        widget.continueToHomeOnDone;

    return PopScope(
      canPop: !lockBack,
      child: Scaffold(
        backgroundColor: AppColors.primaryBg(isDark),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          centerTitle: true,
          automaticallyImplyLeading: !lockBack,
          iconTheme: IconThemeData(color: fg, size: context.dp(20)),
          title: Text(
            'Generate Phone Number',
            style: TextStyle(
              fontSize: context.sp(19),
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
          actions: [
            if (widget.continueToHomeOnDone &&
                !_isSpinning &&
                !_isAssigning &&
                !_allReelsSettled &&
                _virtualNumber == null)
              TextButton(
                onPressed: _goToHome,
                child: Text(
                  'Skip',
                  style: TextStyle(
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(16),
                        vertical: context.dp(10),
                      ),
                      children: [
                        // Section 1: PHONE NUMBER GENERATION
                        _buildSectionLabel('PHONE NUMBER GENERATION', isDark),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          padding: EdgeInsets.all(context.dp(20)),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isDark
                                  ? const [Color(0xFF19191D), Color(0xFF111114)]
                                  : const [
                                      Color(0xFFFFFFFF),
                                      Color(0xFFF5F5F7),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(context.dp(22)),
                            border: Border.all(
                              color: _justSettled
                                  ? fg.withValues(alpha: 0.72)
                                  : divider,
                              width: _justSettled ? 1.5 : 1.1,
                            ),
                          ),
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 420),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animation) {
                                return FadeTransition(
                                  opacity: animation,
                                  child: ScaleTransition(
                                    scale: Tween<double>(
                                      begin: 0.95,
                                      end: 1.0,
                                    ).animate(animation),
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.04),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                              child: _virtualNumber != null
                                  ? Column(
                                      key: const ValueKey('assigned'),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _buildCardHeader(
                                          isDark: isDark,
                                          fg: fg,
                                          muted: muted,
                                          divider: divider,
                                          elevated: elevated,
                                          statusLabel: _justSettled
                                              ? 'ASSIGNED'
                                              : 'ACTIVE',
                                          highlightStatus: true,
                                        ),
                                        SizedBox(height: context.dp(22)),
                                        TweenAnimationBuilder<double>(
                                          tween: Tween<double>(
                                            begin: _justSettled ? 0.88 : 1.0,
                                            end: 1.0,
                                          ),
                                          duration: const Duration(
                                            milliseconds: 440,
                                          ),
                                          curve: Curves.easeOutBack,
                                          builder: (_, scale, child) =>
                                              Transform.scale(
                                                scale: scale,
                                                child: child,
                                              ),
                                          child: SelectableText(
                                            _virtualNumber!,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: context.sp(27),
                                              fontWeight: FontWeight.w800,
                                              color: fg,
                                              letterSpacing: 0.5,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        SizedBox(height: context.dp(6)),
                                        Text(
                                          'Your permanent private number',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(12.5),
                                            color: muted,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        SizedBox(height: context.dp(20)),
                                        Divider(height: 1, color: divider),
                                        SizedBox(height: context.dp(14)),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  huge.HugeIcon(
                                                    icon: huge
                                                        .HugeIcons
                                                        .strokeRoundedShieldEnergy,
                                                    size: context.dp(14),
                                                    color: muted,
                                                  ),
                                                  SizedBox(
                                                    width: context.dp(6),
                                                  ),
                                                  Flexible(
                                                    child: Text(
                                                      'Permanent Line',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: context.sp(
                                                          12,
                                                        ),
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: muted,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: _copyNumber,
                                              icon: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedCopy01,
                                                size: context.dp(15),
                                                color: fg,
                                              ),
                                              label: Text(
                                                'Copy',
                                                style: TextStyle(
                                                  fontSize: context.sp(13),
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: fg,
                                                side: BorderSide(
                                                  color: divider,
                                                ),
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: context.dp(16),
                                                  vertical: context.dp(8),
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        context.dp(10),
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (widget.continueToHomeOnDone) ...[
                                          SizedBox(height: context.dp(16)),
                                          SizedBox(
                                            height: context.dp(46),
                                            child: FilledButton(
                                              onPressed: _goToHome,
                                              style: FilledButton.styleFrom(
                                                backgroundColor: isDark
                                                    ? Colors.white
                                                    : Colors.black,
                                                foregroundColor: isDark
                                                    ? Colors.black
                                                    : Colors.white,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        context.dp(12),
                                                      ),
                                                ),
                                              ),
                                              child: Text(
                                                'Continue to Cuqter',
                                                style: TextStyle(
                                                  fontSize: context.sp(14.5),
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    )
                                  : _isOnCooldown
                                  ? Column(
                                      key: const ValueKey('cooldown'),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _buildCardHeader(
                                          isDark: isDark,
                                          fg: fg,
                                          muted: muted,
                                          divider: divider,
                                          elevated: elevated,
                                          statusLabel: 'LOCKED',
                                          highlightStatus: false,
                                        ),
                                        SizedBox(height: context.dp(18)),
                                        Center(
                                          child: Container(
                                            width: context.dp(52),
                                            height: context.dp(52),
                                            decoration: BoxDecoration(
                                              color: elevated,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: divider,
                                              ),
                                            ),
                                            child: Center(
                                              child: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedLockPassword,
                                                color: fg,
                                                size: context.dp(24),
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(height: context.dp(12)),
                                        Text(
                                          'Cooldown Active',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(16.5),
                                            fontWeight: FontWeight.w800,
                                            color: fg,
                                          ),
                                        ),
                                        SizedBox(height: context.dp(6)),
                                        Text(
                                          'You removed your previous virtual number. Number generation is locked for $_remainingCooldownDays ${_remainingCooldownDays == 1 ? 'day' : 'days'}.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(12.5),
                                            color: muted,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    )
                                  : KeyedSubtree(
                                      key: const ValueKey('spinner'),
                                      child: _buildInlineSpinnerCard(
                                        isDark,
                                        fg,
                                        muted,
                                        divider,
                                        elevated,
                                      ),
                                    ),
                            ),
                          ),
                        ),

                        if (!widget.continueToHomeOnDone) ...[
                          SizedBox(height: context.dp(22)),

                          // Section 2: PRIVACY & VISIBILITY
                          _buildSectionLabel('PRIVACY & VISIBILITY', isDark),
                          Container(
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(
                                context.dp(16),
                              ),
                              border: Border.all(color: divider, width: 1.1),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  context.dp(16),
                                ),
                                onTap: _virtualNumber == null
                                    ? null
                                    : () => _toggleShowNumber(!_showNumber),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(16),
                                    vertical: context.dp(14),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Show Number',
                                              style: TextStyle(
                                                fontSize: context.sp(15),
                                                fontWeight: FontWeight.w700,
                                                color: fg,
                                              ),
                                            ),
                                            SizedBox(height: context.dp(3)),
                                            Text(
                                              'Show this generated number on your profile',
                                              style: TextStyle(
                                                fontSize: context.sp(12.5),
                                                color: muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(width: context.dp(10)),
                                      CompactSwitch(
                                        value: _showNumber,
                                        onChanged: _virtualNumber == null
                                            ? (_) {}
                                            : _toggleShowNumber,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],

                        SizedBox(height: context.dp(22)),

                        // Section 3: ABOUT THIS NUMBER (in-app only notice)
                        _buildSectionLabel('ABOUT THIS NUMBER', isDark),
                        Container(
                          padding: EdgeInsets.all(context.dp(16)),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(context.dp(16)),
                            border: Border.all(color: divider, width: 1.1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  huge.HugeIcon(
                                    icon: huge
                                        .HugeIcons
                                        .strokeRoundedInformationCircle,
                                    size: context.dp(16),
                                    color: fg,
                                    strokeWidth: 2,
                                  ),
                                  SizedBox(width: context.dp(7)),
                                  Text(
                                    'Used in Cuqter Only',
                                    style: TextStyle(
                                      fontSize: context.sp(14),
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: context.dp(14)),
                              _buildInfoRow(
                                icon: huge.HugeIcons.strokeRoundedCall02,
                                title: 'In-app calls & discovery',
                                subtitle:
                                    'This virtual number works exclusively inside the Cuqter app.',
                                fg: fg,
                                muted: muted,
                                divider: divider,
                                elevated: elevated,
                              ),
                              SizedBox(height: context.dp(12)),
                              Divider(height: 1, color: divider),
                              SizedBox(height: context.dp(12)),
                              _buildInfoRow(
                                icon: huge.HugeIcons.strokeRoundedCancelCircle,
                                title: 'No SIM calls, SMS, or OTPs',
                                subtitle:
                                    'It cannot be used with mobile carriers, banking OTPs, or other apps.',
                                fg: fg,
                                muted: muted,
                                divider: divider,
                                elevated: elevated,
                              ),
                              SizedBox(height: context.dp(12)),
                              Divider(height: 1, color: divider),
                              SizedBox(height: context.dp(12)),
                              _buildInfoRow(
                                icon: huge.HugeIcons.strokeRoundedShieldEnergy,
                                title: 'Keeps your real number private',
                                subtitle:
                                    'Share this Cuqter line without exposing your personal phone number.',
                                fg: fg,
                                muted: muted,
                                divider: divider,
                                elevated: elevated,
                              ),
                            ],
                          ),
                        ),

                        if (!widget.continueToHomeOnDone &&
                            _virtualNumber != null) ...[
                          SizedBox(height: context.dp(22)),

                          // Section 4: REMOVE NUMBER
                          _buildSectionLabel('REMOVE NUMBER', isDark),
                          Container(
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(
                                context.dp(16),
                              ),
                              border: Border.all(color: divider, width: 1.1),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  context.dp(16),
                                ),
                                onTap: _confirmRemoveNumber,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(16),
                                    vertical: context.dp(14),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: context.dp(40),
                                        height: context.dp(40),
                                        decoration: BoxDecoration(
                                          color: elevated,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: divider),
                                        ),
                                        child: Center(
                                          child: huge.HugeIcon(
                                            icon: huge
                                                .HugeIcons
                                                .strokeRoundedDelete02,
                                            color: fg,
                                            size: context.dp(20),
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: context.dp(14)),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Remove Number',
                                              style: TextStyle(
                                                fontSize: context.sp(15),
                                                fontWeight: FontWeight.w700,
                                                color: fg,
                                              ),
                                            ),
                                            SizedBox(height: context.dp(2)),
                                            Text(
                                              VirtualNumberService
                                                      .enforceCooldown
                                                  ? 'Starts a ${VirtualNumberService.cooldownDays}-day cooldown before regenerating'
                                                  : 'Delete this virtual number',
                                              style: TextStyle(
                                                fontSize: context.sp(12.5),
                                                color: muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      huge.HugeIcon(
                                        icon: huge
                                            .HugeIcons
                                            .strokeRoundedArrowRight01,
                                        color: muted,
                                        size: context.dp(20),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
