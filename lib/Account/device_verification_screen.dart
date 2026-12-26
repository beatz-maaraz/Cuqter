import 'dart:async';

import 'package:cuqter/Account/login.dart';
import 'package:cuqter/Screen/home/desktop_navigation_screen.dart';
import 'package:cuqter/Screen/home/navigation_screen.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/responsive/responsive_layout.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:cuqter/widgets/session_validator_wrapper.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Displayed after the post-login loading screen finishes when a user signs in
/// from a new or unrecognized device.
///
/// Blocks navigation to the main dashboard until a valid OTP code is entered.
/// On cancellation or exceeding max attempts, signs out, clears preloaded
/// session data, and redirects back to [Loginpage].
class DeviceVerificationScreen extends StatefulWidget {
  const DeviceVerificationScreen({super.key});

  @override
  State<DeviceVerificationScreen> createState() =>
      _DeviceVerificationScreenState();
}

class _DeviceVerificationScreenState extends State<DeviceVerificationScreen> {
  static const int _resendCooldownSeconds = 30;

  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocusNode = FocusNode();
  final SessionService _sessionService = SessionService();

  bool _isVerifying = false;
  bool _isResending = false;
  bool _trustDevice = true;
  bool _isTwoStepPinMode = false;
  String? _errorMessage;
  String _deviceLabel = 'This device';
  int _cooldownRemaining = _resendCooldownSeconds;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _initVerificationMode();
    _loadDeviceInfo();
  }

  Future<void> _initVerificationMode() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _startCooldown();
      return;
    }
    final mode = await _sessionService.getVerificationMode(user.uid);
    if (!mounted) return;
    final isPin = mode == SessionService.verificationModePin;
    setState(() {
      _isTwoStepPinMode = isPin;
    });
    if (!isPin) {
      _startCooldown();
    }
  }

  Future<void> _loadDeviceInfo() async {
    final metadata = await _sessionService.getDeviceMetadata();
    if (!mounted) return;
    final model = metadata['model'] ?? 'Unknown Device';
    final os = metadata['os'] ?? '';
    setState(() {
      _deviceLabel = os.isNotEmpty ? '$model ($os)' : model;
    });
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownRemaining = _resendCooldownSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownRemaining <= 1) {
        timer.cancel();
        setState(() => _cooldownRemaining = 0);
      } else {
        setState(() => _cooldownRemaining--);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _errorMessage = 'Enter the 6-digit verification code.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await _cancelAndLogout(reason: 'Session expired. Please sign in again.');
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final result = await _sessionService.verifyCode(user.uid, code);
      if (!mounted) return;

      switch (result) {
        case VerificationResult.valid:
          await _sessionService.markDeviceVerified(
            user.uid,
            trustDevice: _trustDevice,
          );
          if (!mounted) return;
          HapticFeedback.lightImpact();
          Navigator.of(context).pushAndRemoveUntil(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const SessionValidatorWrapper(
                child: ResponsiveLayout(
                  mobileLayout: NavigationScreen(),
                  desktopLayout: DesktopNavigationScreen(),
                ),
              ),
              transitionDuration: const Duration(milliseconds: 300),
              transitionsBuilder: (_, animation, _, child) {
                return FadeTransition(
                  opacity: CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                  child: child,
                );
              },
            ),
            (route) => false,
          );
          break;
        case VerificationResult.invalid:
          final remaining = await _sessionService.getRemainingAttempts(
            user.uid,
          );
          if (!mounted) return;
          HapticFeedback.mediumImpact();
          setState(() {
            _isVerifying = false;
            _errorMessage =
                'Invalid code. $remaining attempt${remaining == 1 ? '' : 's'} remaining.';
          });
          break;
        case VerificationResult.expired:
          HapticFeedback.mediumImpact();
          setState(() {
            _isVerifying = false;
            _errorMessage =
                'This code has expired. Tap Resend code to get a new one.';
          });
          break;
        case VerificationResult.maxAttempts:
          await _cancelAndLogout(
            reason:
                'Maximum verification attempts exceeded. Please sign in again.',
          );
          break;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _errorMessage = 'Could not verify the code right now. Try again.';
      });
    }
  }

  Future<void> _resendCode() async {
    if (_cooldownRemaining > 0 || _isResending) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await _cancelAndLogout(reason: 'Session expired. Please sign in again.');
      return;
    }

    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      await _sessionService.createPendingVerification(user.uid);
      if (!mounted) return;
      _codeController.clear();
      _startCooldown();
      showCustomSnackBar(
        context,
        'New verification code sent to your trusted devices.',
        type: SnackBarType.info,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not resend code right now. Try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  Future<void> _cancelAndLogout({String? reason}) async {
    _cooldownTimer?.cancel();
    setState(() => _isVerifying = true);
    try {
      await AuthMethod().signOut();
    } catch (_) {}
    await _sessionService.clearLocalSession();
    await _sessionService.clearPendingVerification();

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const Loginpage()),
      (route) => false,
    );

    if (reason != null && reason.isNotEmpty) {
      final ctx = context;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ctx.mounted) {
          showCustomSnackBar(ctx, reason, type: SnackBarType.error);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isVerifying) {
          _cancelAndLogout();
        }
      },
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(20),
                vertical: context.dp(16),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Container(
                  padding: EdgeInsets.all(context.dp(22)),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(context.dp(22)),
                    border: Border.all(color: divider, width: 1.0),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: context.dp(54),
                          height: context.dp(54),
                          decoration: BoxDecoration(
                            color: fg.withValues(alpha: isDark ? 0.12 : 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(color: divider),
                          ),
                          child: Center(
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedShieldKey,
                              color: fg,
                              size: context.dp(24),
                              strokeWidth: 1.8,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: context.dp(16)),
                      Text(
                        _isTwoStepPinMode
                            ? 'Two-Step Verification'
                            : 'Verify This Device',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(20),
                          fontWeight: FontWeight.w800,
                          color: fg,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: context.dp(6)),
                      Text(
                        _isTwoStepPinMode
                            ? 'Enter your 6-digit Security PIN to finish signing in on $_deviceLabel.'
                            : 'New sign-in detected on $_deviceLabel. Enter the 6-digit code sent to your trusted devices.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(13),
                          height: 1.4,
                          color: muted,
                        ),
                      ),
                      SizedBox(height: context.dp(20)),
                      TextField(
                        controller: _codeController,
                        focusNode: _codeFocusNode,
                        keyboardType: TextInputType.number,
                        obscureText: _isTwoStepPinMode,
                        textAlign: TextAlign.center,
                        maxLength: 6,
                        autofocus: true,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onSubmitted: (_) => _verifyCode(),
                        onChanged: (_) {
                          if (_errorMessage != null) {
                            setState(() => _errorMessage = null);
                          }
                        },
                        style: TextStyle(
                          fontSize: context.sp(24),
                          fontWeight: FontWeight.w700,
                          letterSpacing: context.dp(8),
                          color: fg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••••',
                          hintStyle: TextStyle(
                            color: muted.withValues(alpha: 0.45),
                            letterSpacing: context.dp(8),
                          ),
                          filled: true,
                          fillColor: AppColors.elevatedSurface(isDark),
                          contentPadding: EdgeInsets.symmetric(
                            vertical: context.dp(14),
                            horizontal: context.dp(16),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                            borderSide: BorderSide(color: divider),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                            borderSide: BorderSide(
                              color: _errorMessage != null
                                  ? AppColors.errorFailed
                                  : divider,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                            borderSide: BorderSide(
                              color: _errorMessage != null
                                  ? AppColors.errorFailed
                                  : fg,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        SizedBox(height: context.dp(10)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: context.dp(1)),
                              child: Icon(
                                Icons.error_outline_rounded,
                                size: context.dp(15),
                                color: AppColors.errorFailed,
                              ),
                            ),
                            SizedBox(width: context.dp(6)),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: context.sp(12),
                                  color: AppColors.errorFailed,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      SizedBox(height: context.dp(16)),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(10),
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.elevatedSurface(isDark),
                          borderRadius: BorderRadius.circular(context.dp(12)),
                          border: Border.all(color: divider),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Trust this device',
                                    style: TextStyle(
                                      fontSize: context.sp(13),
                                      fontWeight: FontWeight.w600,
                                      color: fg,
                                    ),
                                  ),
                                  Text(
                                    'Skip verification next time you sign in',
                                    style: TextStyle(
                                      fontSize: context.sp(11.5),
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CompactSwitch(
                              value: _trustDevice,
                              onChanged: _isVerifying
                                  ? null
                                  : (v) => setState(() => _trustDevice = v),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: context.dp(18)),
                      SizedBox(
                        height: context.dp(46),
                        child: ElevatedButton(
                          onPressed: _isVerifying ? null : _verifyCode,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: fg,
                            foregroundColor: inverseFg,
                            disabledBackgroundColor: fg.withValues(alpha: 0.4),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                            ),
                          ),
                          child: _isVerifying
                              ? SizedBox(
                                  width: context.dp(18),
                                  height: context.dp(18),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: inverseFg,
                                  ),
                                )
                              : Text(
                                  'Verify & Continue',
                                  style: TextStyle(
                                    fontSize: context.sp(14),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      SizedBox(height: context.dp(10)),
                      Row(
                        mainAxisAlignment: _isTwoStepPinMode
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.spaceBetween,
                        children: [
                          if (!_isTwoStepPinMode)
                            TextButton(
                              onPressed:
                                  (_cooldownRemaining > 0 || _isResending)
                                  ? null
                                  : _resendCode,
                              child: Text(
                                _cooldownRemaining > 0
                                    ? 'Resend in ${_cooldownRemaining}s'
                                    : (_isResending
                                          ? 'Sending...'
                                          : 'Resend code'),
                                style: TextStyle(
                                  fontSize: context.sp(12.5),
                                  fontWeight: FontWeight.w600,
                                  color: _cooldownRemaining > 0 ? muted : fg,
                                ),
                              ),
                            ),
                          TextButton(
                            onPressed: _isVerifying ? null : _cancelAndLogout,
                            child: Text(
                              'Cancel & Sign Out',
                              style: TextStyle(
                                fontSize: context.sp(12.5),
                                fontWeight: FontWeight.w600,
                                color: AppColors.errorFailed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
