import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/virtual_number_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

enum _SpinPhase {
  checking,
  ready,
  spinning,
  assigning,
  settled,
  blocked,
  error,
}

/// Dedicated dark-mode modal displaying a slot-machine lucky-spin animation
/// that rolls through digits, settles on a unique phone number, and
/// automatically assigns it as the user's permanent virtual number.
class LuckyNumberSpinModal extends StatefulWidget {
  final bool autoStart;

  const LuckyNumberSpinModal({super.key, this.autoStart = true});

  /// Presents the modal and resolves to the newly assigned permanent number
  /// (or `null` if dismissed/blocked/failed).
  static Future<String?> show(BuildContext context, {bool autoStart = true}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (_) => LuckyNumberSpinModal(autoStart: autoStart),
    );
  }

  @override
  State<LuckyNumberSpinModal> createState() => _LuckyNumberSpinModalState();
}

class _LuckyNumberSpinModalState extends State<LuckyNumberSpinModal>
    with SingleTickerProviderStateMixin {
  static const int _reelCount = 7;

  final List<FixedExtentScrollController> _controllers = List.generate(
    _reelCount,
    (_) => FixedExtentScrollController(initialItem: 0),
  );
  final List<bool> _reelLocked = List.filled(_reelCount, false);
  final List<Timer> _timers = [];

  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  _SpinPhase _phase = _SpinPhase.checking;
  String? _finalNumber;
  String? _statusMessage;
  int _remainingCooldownDays = 0;
  bool _hasStartedAutoSpin = false;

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
    _verifyEligibility();
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    for (final controller in _controllers) {
      controller.dispose();
    }
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _verifyEligibility() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (!mounted) return;
      setState(() {
        _phase = _SpinPhase.error;
        _statusMessage = 'Please sign in to generate a virtual number.';
      });
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final data = doc.data();
      final existing = VirtualNumberService.readAssignedNumber(data);
      if (existing != null) {
        if (!mounted) return;
        setState(() {
          _finalNumber = existing;
          _phase = _SpinPhase.settled;
          for (var i = 0; i < _reelCount; i++) {
            _reelLocked[i] = true;
          }
          _statusMessage = 'Your permanent virtual number is already active.';
        });
        _jumpReelsToNumber(existing);
        return;
      }

      if (VirtualNumberService.isOnCooldown(data)) {
        final days = VirtualNumberService.remainingCooldownDays(data);
        if (!mounted) return;
        setState(() {
          _remainingCooldownDays = days;
          _phase = _SpinPhase.blocked;
          _statusMessage =
              'You removed your previous number. Try again in $days ${days == 1 ? 'day' : 'days'}.';
        });
        return;
      }

      if (!mounted) return;
      setState(() => _phase = _SpinPhase.ready);
      if (widget.autoStart && !_hasStartedAutoSpin) {
        _hasStartedAutoSpin = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startLuckySpin();
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _SpinPhase.error;
        _statusMessage = 'Could not verify account status. Please try again.';
      });
    }
  }

  void _jumpReelsToNumber(String formatted) {
    final digits = VirtualNumberService.extractDigits(formatted);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (var i = 0; i < _reelCount; i++) {
        if (_controllers[i].hasClients) {
          _controllers[i].jumpToItem(digits[i]);
        }
      }
    });
  }

  Future<void> _startLuckySpin() async {
    if (_phase != _SpinPhase.ready) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    for (var i = 0; i < _reelCount; i++) {
      if (_controllers[i].hasClients) {
        _controllers[i].jumpToItem(0);
      }
      _reelLocked[i] = false;
    }
    setState(() {
      _phase = _SpinPhase.spinning;
      _statusMessage = null;
    });
    _pulseController.repeat(reverse: true);
    HapticFeedback.lightImpact();

    final uniqueNumber = await VirtualNumberService.generateUniqueNumber();
    if (!mounted) return;

    final targetDigits = VirtualNumberService.extractDigits(uniqueNumber);
    _finalNumber = uniqueNumber;

    // Staggered smooth slot-machine roll animations across reels.
    const baseMs = 680;
    const stepMs = 110;

    for (var i = 0; i < _reelCount; i++) {
      final durationMs = baseMs + (i * stepMs);
      final loops = 2 + (i % 4);
      final targetIndex = (loops * 10) + targetDigits[i];

      if (_controllers[i].hasClients) {
        _controllers[i].animateToItem(
          targetIndex,
          duration: Duration(milliseconds: durationMs),
          curve: Curves.easeOutQuart,
        );
      }

      final lockTimer = Timer(Duration(milliseconds: durationMs), () {
        if (!mounted) return;
        HapticFeedback.selectionClick();
        setState(() => _reelLocked[i] = true);
      });
      _timers.add(lockTimer);
    }

    const totalMs = baseMs + ((_reelCount - 1) * stepMs) + 60;
    final settleTimer = Timer(const Duration(milliseconds: totalMs), () {
      if (!mounted) return;
      _assignFinalNumber(uid, uniqueNumber);
    });
    _timers.add(settleTimer);
  }

  Future<void> _assignFinalNumber(String uid, String number) async {
    setState(() => _phase = _SpinPhase.assigning);
    try {
      await VirtualNumberService.assignVirtualNumber(
        uid: uid,
        number: number,
        showVirtualNumber: false,
      );
      if (!mounted) return;
      _pulseController.stop();
      _pulseController.value = 0;
      HapticFeedback.mediumImpact();
      setState(() {
        _phase = _SpinPhase.settled;
        _statusMessage = 'Assigned as your permanent virtual number.';
      });
    } catch (_) {
      if (!mounted) return;
      _pulseController.stop();
      _pulseController.value = 0;
      setState(() {
        _phase = _SpinPhase.error;
        _statusMessage = 'Number could not be saved. Please try again.';
      });
    }
  }

  Future<void> _copyNumber() async {
    final number = _finalNumber;
    if (number == null) return;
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

  Widget _buildReel({
    required int index,
    required bool isDark,
    required Color fg,
    required Color muted,
    required Color divider,
  }) {
    final isLocked = _reelLocked[index];
    final isSettled = _phase == _SpinPhase.settled;
    final isSpinning =
        _phase == _SpinPhase.spinning || _phase == _SpinPhase.assigning;

    final tileBg = isSettled
        ? (isDark ? Colors.white : Colors.black)
        : (isLocked
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.08))
              : AppColors.elevatedSurface(isDark));
    final digitColor = isSettled
        ? (isDark ? Colors.black : Colors.white)
        : (isLocked ? fg : (isSpinning ? muted : fg));
    final borderColor = isSettled
        ? (isDark ? Colors.white : Colors.black)
        : (isLocked
              ? fg.withValues(alpha: 0.65)
              : divider.withValues(alpha: 0.9));

    return RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: context.dp(32),
        height: context.dp(50),
        decoration: BoxDecoration(
          color: tileBg,
          borderRadius: BorderRadius.circular(context.dp(10)),
          border: Border.all(
            color: borderColor,
            width: isSettled || isLocked ? 1.3 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(context.dp(9)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ListWheelScrollView.useDelegate(
                controller: _controllers[index],
                physics: const NeverScrollableScrollPhysics(),
                itemExtent: context.dp(50),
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
              if (!isSettled) ...[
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final elevated = AppColors.elevatedSurface(isDark);
    final isSpinning =
        _phase == _SpinPhase.spinning || _phase == _SpinPhase.assigning;
    final isSettled = _phase == _SpinPhase.settled;
    final canClose = !isSpinning;

    return PopScope(
      canPop: canClose,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(18),
          vertical: context.dp(24),
        ),
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(24)),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.2),
        ),
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 400),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(20),
              context.dp(22),
              context.dp(20),
              context.dp(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header icon badge
                AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  width: context.dp(48),
                  height: context.dp(48),
                  decoration: BoxDecoration(
                    color: isSettled
                        ? (isDark ? Colors.white : Colors.black)
                        : elevated,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSettled ? Colors.transparent : divider,
                    ),
                  ),
                  child: Center(
                    child: huge.HugeIcon(
                      icon: isSettled
                          ? huge.HugeIcons.strokeRoundedTick02
                          : (_phase == _SpinPhase.blocked
                                ? huge.HugeIcons.strokeRoundedLockPassword
                                : huge.HugeIcons.strokeRoundedSparkles),
                      size: context.dp(22),
                      color: isSettled
                          ? (isDark ? Colors.black : Colors.white)
                          : fg,
                      strokeWidth: isSettled ? 2.4 : 1.9,
                    ),
                  ),
                ),
                SizedBox(height: context.dp(14)),
                Text(
                  isSettled
                      ? 'Number Assigned'
                      : (_phase == _SpinPhase.blocked
                            ? 'Cooldown Active'
                            : 'Generate Number'),
                  style: TextStyle(
                    fontSize: context.sp(18),
                    fontWeight: FontWeight.w800,
                    color: fg,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: context.dp(6)),
                Text(
                  _phase == _SpinPhase.blocked
                      ? (_statusMessage ??
                            'Number generation is locked for $_remainingCooldownDays days.')
                      : isSettled
                      ? (_statusMessage ??
                            'Assigned as your permanent virtual number.')
                      : isSpinning
                      ? 'Spinning digits to lock in a unique number...'
                      : 'Tap spin to generate your unique permanent number.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(12.5),
                    color: muted,
                    height: 1.35,
                  ),
                ),
                SizedBox(height: context.dp(20)),

                // Slot-machine number reel tray (hidden during blocked/error)
                if (_phase != _SpinPhase.blocked &&
                    _phase != _SpinPhase.error) ...[
                  AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (context, child) {
                      final pulse = _pulseAnim.value;
                      final trayBorder = isSettled
                          ? (isDark
                                ? Colors.white.withValues(alpha: 0.75)
                                : Colors.black.withValues(alpha: 0.65))
                          : (isSpinning
                                ? fg.withValues(alpha: 0.25 + (0.35 * pulse))
                                : divider);
                      return Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(16),
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0E0E10)
                              : const Color(0xFFF6F6F7),
                          borderRadius: BorderRadius.circular(context.dp(18)),
                          border: Border.all(
                            color: trayBorder,
                            width: isSettled ? 1.5 : 1.1,
                          ),
                        ),
                        child: child,
                      );
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(8),
                                vertical: context.dp(3),
                              ),
                              decoration: BoxDecoration(
                                color: elevated,
                                borderRadius: BorderRadius.circular(
                                  context.dp(8),
                                ),
                                border: Border.all(color: divider),
                              ),
                              child: Text(
                                '+1 (555)',
                                style: TextStyle(
                                  fontSize: context.sp(11.5),
                                  fontWeight: FontWeight.w700,
                                  color: muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: context.dp(8)),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: Text(
                                isSettled
                                    ? 'PERMANENT'
                                    : (isSpinning ? 'ROLLING' : 'READY'),
                                key: ValueKey(
                                  isSettled
                                      ? 'permanent'
                                      : (isSpinning ? 'rolling' : 'ready'),
                                ),
                                style: TextStyle(
                                  fontSize: context.sp(10.5),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: isSettled ? fg : muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: context.dp(14)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < 3; i++) ...[
                                if (i > 0) SizedBox(width: context.dp(4)),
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
                                    fontSize: context.sp(20),
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                              ),
                              for (var i = 3; i < 7; i++) ...[
                                if (i > 3) SizedBox(width: context.dp(4)),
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
                  ),
                  SizedBox(height: context.dp(18)),
                ],

                if (_phase == _SpinPhase.checking)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: context.dp(8)),
                    child: SizedBox(
                      width: context.dp(20),
                      height: context.dp(20),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    ),
                  )
                else if (isSpinning)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: context.dp(14),
                        height: context.dp(14),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      ),
                      SizedBox(width: context.dp(8)),
                      Text(
                        _phase == _SpinPhase.assigning
                            ? 'Locking in your number...'
                            : 'Rolling lucky digits...',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ],
                  )
                else if (isSettled)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _copyNumber,
                          icon: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedCopy01,
                            size: context.dp(16),
                            color: fg,
                          ),
                          label: const Text('Copy'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: fg,
                            side: BorderSide(color: divider),
                            padding: EdgeInsets.symmetric(
                              vertical: context.dp(12),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: context.dp(10)),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.of(context).pop(_finalNumber),
                          style: FilledButton.styleFrom(
                            backgroundColor: isDark
                                ? Colors.white
                                : Colors.black,
                            foregroundColor: isDark
                                ? Colors.black
                                : Colors.white,
                            padding: EdgeInsets.symmetric(
                              vertical: context.dp(12),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(12),
                              ),
                            ),
                          ),
                          child: const Text(
                            'Done',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_phase == _SpinPhase.ready)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: fg,
                            side: BorderSide(color: divider),
                            padding: EdgeInsets.symmetric(
                              vertical: context.dp(12),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(12),
                              ),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      SizedBox(width: context.dp(10)),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _startLuckySpin,
                          icon: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedSparkles,
                            size: context.dp(16),
                            color: isDark ? Colors.black : Colors.white,
                          ),
                          label: const Text(
                            'Spin',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: isDark
                                ? Colors.white
                                : Colors.black,
                            foregroundColor: isDark
                                ? Colors.black
                                : Colors.white,
                            padding: EdgeInsets.symmetric(
                              vertical: context.dp(12),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark ? Colors.white : Colors.black,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                        padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(context.dp(12)),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
