import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Account/device_verification_screen.dart';
import 'package:cuqter/Account/login.dart';
import 'package:cuqter/Screen/home/desktop_navigation_screen.dart';
import 'package:cuqter/Screen/home/navigation_screen.dart';
import 'package:cuqter/Screen/settings/generate_phone_number_page.dart';
import 'package:cuqter/main.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/responsive/responsive_layout.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:cuqter/services/virtual_number_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/session_validator_wrapper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:shared_preferences/shared_preferences.dart';

/// Full-screen monochrome loading view shown immediately after sign-in/sign-up.
///
/// Stays visible for at least 5 seconds while preloading initial data and
/// checking whether Two-Step Verification is explicitly enabled for the user.
/// Every network call is timeout-guarded and error-isolated so the user can
/// never get stuck infinitely on the spinner.
class PostLoginLoadingScreen extends StatefulWidget {
  final bool pendingDeviceVerification;
  final bool checkTwoStepAfterLoad;

  const PostLoginLoadingScreen({
    super.key,
    this.pendingDeviceVerification = false,
    this.checkTwoStepAfterLoad = false,
  });

  @override
  State<PostLoginLoadingScreen> createState() => _PostLoginLoadingScreenState();
}

class _PostLoginLoadingScreenState extends State<PostLoginLoadingScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _minDisplayDuration = Duration(seconds: 5);
  static const Duration _taskTimeout = Duration(seconds: 4);
  static const Duration _maxWaitTimeout = Duration(seconds: 7);

  late final AnimationController _pulseController;
  bool _navigated = false;
  bool _hasFatalError = false;
  bool _needsVirtualNumber = false;
  String _statusMessage = 'Setting up your workspace...';

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _preloadAndTransition();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _preloadAndTransition() async {
    final stopwatch = Stopwatch()..start();
    bool requiresVerification = widget.pendingDeviceVerification;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _goToLogin();
        return;
      }

      // 1. Preload all initial data concurrently with strict per-task timeouts.
      await _loadInitialData(user.uid).timeout(_maxWaitTimeout);

      // 2. Only check Two-Step Verification explicitly (never hang on stale flags).
      if (widget.checkTwoStepAfterLoad) {
        try {
          requiresVerification = await SessionService()
              .checkAndPrepareDeviceSession(user.uid)
              .timeout(_taskTimeout);
        } catch (e) {
          debugPrint('Two-step check skipped after error/timeout: $e');
          requiresVerification = false;
        }
      }
    } on TimeoutException {
      debugPrint('Post-login preload timed out; continuing safely.');
    } catch (e) {
      debugPrint('Post-login preload error: $e');
    }

    // 3. Always honor the 5-second minimum display duration.
    final remaining = _minDisplayDuration - stopwatch.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }

    if (mounted) {
      setState(() => _statusMessage = 'Almost ready...');
    }

    if (!mounted || _navigated) return;
    _navigateNext(requiresVerification: requiresVerification);
  }

  void _navigateNext({required bool requiresVerification}) {
    if (_navigated) return;
    _navigated = true;

    try {
      final Widget nextScreen = requiresVerification
          ? const DeviceVerificationScreen()
          : (_needsVirtualNumber
                ? const GeneratePhoneNumberPage(continueToHomeOnDone: true)
                : const SessionValidatorWrapper(
                    child: ResponsiveLayout(
                      mobileLayout: NavigationScreen(),
                      desktopLayout: DesktopNavigationScreen(),
                    ),
                  ));

      final navState = navigatorKey.currentState ?? Navigator.of(context);
      navState.pushAndRemoveUntil(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => nextScreen,
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 200),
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
    } catch (e) {
      debugPrint('Post-login navigation error: $e');
      _navigated = false;
      if (mounted) {
        setState(() {
          _hasFatalError = true;
          _statusMessage = 'Could not open your workspace.';
        });
      }
    }
  }

  Future<void> _goToLogin() async {
    if (_navigated) return;
    _navigated = true;
    try {
      await AuthMethod().signOut();
    } catch (_) {}
    final navState =
        navigatorKey.currentState ?? (mounted ? Navigator.of(context) : null);
    navState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const Loginpage()),
      (route) => false,
    );
  }

  Future<void> _loadInitialData(String uid) async {
    await Future.wait([
      _preloadUserProfile(uid),
      _preloadRecentChats(uid),
      _preloadPreferences(),
    ]);
  }

  Future<void> _preloadUserProfile(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(_taskTimeout);
      final data = doc.data();
      if (data == null) return;

      _needsVirtualNumber = VirtualNumberService.canGenerate(data);

      final prefs = await SharedPreferences.getInstance();
      final name = (data['name'] ?? '') as String;
      final username = (data['username'] ?? '') as String;
      final bio = (data['bio'] ?? '') as String;
      final profilePic = (data['profilepic'] ?? '') as String;

      if (name.isNotEmpty) {
        await prefs.setString('cached_profile_name', name);
      }
      if (username.isNotEmpty) {
        await prefs.setString('cached_profile_username', username);
      }
      await prefs.setString('cached_profile_bio', bio);
      await prefs.setString('cached_profile_pic', profilePic);

      if (mounted) {
        setState(() => _statusMessage = 'Loading your chats...');
      }
    } catch (e) {
      debugPrint('Failed to preload profile: $e');
    }
  }

  Future<void> _preloadRecentChats(String uid) async {
    try {
      await FirebaseFirestore.instance
          .collection('chats')
          .where('participants', arrayContains: uid)
          .limit(20)
          .get()
          .timeout(_taskTimeout);
    } catch (e) {
      debugPrint('Failed to preload recent chats: $e');
    }
  }

  Future<void> _preloadPreferences() async {
    try {
      await SharedPreferences.getInstance().timeout(_taskTimeout);
    } catch (e) {
      debugPrint('Failed to preload preferences: $e');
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

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(28),
            vertical: context.dp(20),
          ),
          child: Stack(
            children: [
              // True horizontal & vertical center
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Subtle pulsing monochrome brand emblem
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        final double t = Curves.easeInOut.transform(
                          _pulseController.value,
                        );
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            Transform.scale(
                              scale: 1.0 + (0.16 * t),
                              child: Container(
                                width: context.dp(88),
                                height: context.dp(88),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    context.dp(28),
                                  ),
                                  border: Border.all(
                                    color: fg.withValues(
                                      alpha: 0.08 + 0.10 * (1 - t),
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                            child!,
                          ],
                        );
                      },
                      child: Container(
                        width: context.dp(72),
                        height: context.dp(72),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(context.dp(22)),
                          border: Border.all(color: divider, width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.45 : 0.08,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(context.dp(20.8)),
                          child: Image.asset(
                            'assets/icon/icon.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                'C',
                                style: TextStyle(
                                  fontSize: context.sp(30),
                                  fontWeight: FontWeight.w800,
                                  color: fg,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(22)),
                    Text(
                      'Cuqter',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: context.sp(24),
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: fg,
                      ),
                    ),
                    SizedBox(height: context.dp(24)),
                    if (!_hasFatalError) ...[
                      SizedBox(
                        width: context.dp(148),
                        height: context.dp(3),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(context.dp(4)),
                          child: LinearProgressIndicator(
                            backgroundColor: divider,
                            valueColor: AlwaysStoppedAnimation<Color>(fg),
                          ),
                        ),
                      ),
                      SizedBox(height: context.dp(14)),
                    ],
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: Text(
                        _statusMessage,
                        key: ValueKey(_statusMessage),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(13),
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                    ),
                    if (_hasFatalError) ...[
                      SizedBox(height: context.dp(20)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton(
                            onPressed: _goToLogin,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: fg,
                              side: BorderSide(color: divider),
                            ),
                            child: const Text('Back to Login'),
                          ),
                          SizedBox(width: context.dp(10)),
                          FilledButton(
                            onPressed: () =>
                                _navigateNext(requiresVerification: false),
                            style: FilledButton.styleFrom(
                              backgroundColor: fg,
                              foregroundColor: inverseFg,
                            ),
                            child: const Text('Continue'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedLockPassword,
                      color: muted.withValues(alpha: 0.7),
                      size: context.dp(13),
                      strokeWidth: 1.8,
                    ),
                    SizedBox(width: context.dp(5)),
                    Text(
                      'End-to-end secured',
                      style: TextStyle(
                        fontSize: context.sp(11.5),
                        fontWeight: FontWeight.w500,
                        color: muted.withValues(alpha: 0.7),
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
