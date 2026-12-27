import 'dart:async';
import 'package:cuqter/Account/signup.dart';
import 'package:cuqter/Account/forgot_password.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/utils/picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cuqter/widgets/google_logo_icon.dart';
import 'package:cuqter/Screen/home/post_login_loading_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class Loginpage extends StatefulWidget {
  const Loginpage({super.key});

  @override
  State<Loginpage> createState() => _LoginpageState();
}

// ignore: camel_case_types
class _LoginpageState extends State<Loginpage> {
  TextEditingController emailController = TextEditingController();
  TextEditingController passwordController = TextEditingController();
  bool isPasswordVisible = false;
  bool _isLoading = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void loginuser() async {
    FocusScope.of(context).unfocus();
    final String emailOrUsername = emailController.text.trim();
    final String password = passwordController.text.trim();

    if (emailOrUsername.isEmpty || password.isEmpty) {
      showSnackBar('Please enter all the fields', context);
      return;
    }

    setState(() {
      _isLoading = true;
    });

    String res;
    try {
      res = await AuthMethod()
          .loginuser(emailOrUsername: emailOrUsername, password: password)
          .timeout(const Duration(seconds: 18));
    } on TimeoutException {
      if (mounted) {
        setState(() => _isLoading = false);
        showSnackBar(
          'Sign-in timed out. Please check your internet connection.',
          context,
        );
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
        showSnackBar('Unable to sign in. Please try again.', context);
      }
      return;
    }

    if (res == 'success') {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        if (mounted) {
          setState(() => _isLoading = false);
          showSnackBar('Unable to sign in. Please try again.', context);
        }
        return;
      }

      if (!mounted) return;
      setState(() => _isLoading = false);
      emailController.clear();
      passwordController.clear();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (context) =>
              const PostLoginLoadingScreen(checkTwoStepAfterLoad: true),
        ),
        (route) => false,
      );
    } else if (mounted) {
      setState(() => _isLoading = false);
      showSnackBar(res, context);
    }
  }

  void loginWithGoogle() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
    });

    String res;
    try {
      res = await AuthMethod().signInWithGoogle().timeout(
        const Duration(seconds: 25),
      );
    } on TimeoutException {
      if (mounted) {
        setState(() => _isLoading = false);
        showSnackBar(
          'Google sign-in timed out. Please check your internet connection.',
          context,
        );
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
        showSnackBar('Google sign-in failed. Please try again.', context);
      }
      return;
    }

    if (res == 'success') {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        if (mounted) {
          setState(() => _isLoading = false);
          showSnackBar('Google sign-in failed. Please try again.', context);
        }
        return;
      }

      if (!mounted) return;
      setState(() => _isLoading = false);
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (context) =>
              const PostLoginLoadingScreen(checkTwoStepAfterLoad: true),
        ),
        (route) => false,
      );
    } else if (mounted) {
      setState(() => _isLoading = false);
      if (res != 'cancelled') {
        showSnackBar(res, context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final textPrimary = AppColors.textMain(isDark);
    final textSecondary = AppColors.textMuted(isDark);
    final borderColor = AppColors.dividerColor(isDark);
    final fieldFill = AppColors.elevatedSurface(isDark);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: context.clampedTextScaler()),
      child: Scaffold(
        backgroundColor: AppColors.primaryBg(isDark),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(16),
                    vertical: context.dp(20),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                          (viewportConstraints.maxHeight - context.dp(40))
                              .clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Brand Header
                            Container(
                              padding: EdgeInsets.all(context.dp(10)),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.2,
                                ),
                              ),
                              child: Image.asset(
                                'assets/icon/icon.png',
                                height: context.dp(46),
                                width: context.dp(46),
                                filterQuality: FilterQuality.high,
                                errorBuilder: (context, error, stackTrace) =>
                                    Icon(
                                      Icons.chat_bubble_rounded,
                                      size: context.dp(34),
                                      color: colorScheme.primary,
                                    ),
                              ),
                            ),
                            SizedBox(height: context.dp(10)),
                            Text(
                              'Cuqter',
                              style: TextStyle(
                                fontSize: context.sp(28),
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                                letterSpacing: -0.5,
                              ),
                            ),
                            SizedBox(height: context.dp(4)),
                            Text(
                              'Join the world of conversation',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(13.5),
                                fontWeight: FontWeight.w500,
                                color: textSecondary,
                              ),
                            ),
                            SizedBox(height: context.dp(20)),

                            // Monochrome Card
                            RepaintBoundary(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceCard(isDark),
                                  borderRadius: BorderRadius.circular(
                                    context.dp(22),
                                  ),
                                  border: Border.all(
                                    color: borderColor,
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.45 : 0.07,
                                      ),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                padding: EdgeInsets.all(context.dp(20)),
                                child: AutofillGroup(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Email Label
                                      Text(
                                        'EMAIL OR USERNAME',
                                        style: TextStyle(
                                          fontSize: context.sp(10.5),
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.1,
                                          color: textSecondary,
                                        ),
                                      ),
                                      SizedBox(height: context.dp(6)),
                                      TextField(
                                        controller: emailController,
                                        textInputAction: TextInputAction.next,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        autofillHints: const [
                                          AutofillHints.username,
                                          AutofillHints.email,
                                        ],
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontSize: context.sp(14.5),
                                        ),
                                        decoration: InputDecoration(
                                          prefixIcon: Icon(
                                            Icons.mail_outline_rounded,
                                            size: context.dp(20),
                                            color: textSecondary,
                                          ),
                                          prefixIconConstraints: BoxConstraints(
                                            minWidth: context.dp(42),
                                            minHeight: context.dp(40),
                                          ),
                                          hintText: "hello@example.com",
                                          hintStyle: TextStyle(
                                            fontSize: context.sp(14),
                                            color: textSecondary.withValues(
                                              alpha: 0.65,
                                            ),
                                          ),
                                          filled: true,
                                          fillColor: fieldFill,
                                          contentPadding: EdgeInsets.symmetric(
                                            horizontal: context.dp(16),
                                            vertical: context.dp(13),
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: borderColor,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: borderColor,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: colorScheme.primary,
                                              width: 1.4,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: context.dp(16)),

                                      // Password Row Label + Forgot
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              'PASSWORD',
                                              style: TextStyle(
                                                fontSize: context.sp(10.5),
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 1.1,
                                                color: textSecondary,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      const ForgotPasswordPage(),
                                                ),
                                              );
                                            },
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: context.dp(4),
                                                vertical: context.dp(2),
                                              ),
                                              child: Text(
                                                'Forgot?',
                                                style: TextStyle(
                                                  fontSize: context.sp(12),
                                                  fontWeight: FontWeight.w700,
                                                  color: textPrimary,
                                                  decoration:
                                                      TextDecoration.underline,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: context.dp(6)),
                                      TextField(
                                        controller: passwordController,
                                        obscureText: !isPasswordVisible,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const [
                                          AutofillHints.password,
                                        ],
                                        onSubmitted: (_) {
                                          if (!_isLoading) loginuser();
                                        },
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontSize: context.sp(14.5),
                                        ),
                                        decoration: InputDecoration(
                                          prefixIcon: Icon(
                                            Icons.lock_outline_rounded,
                                            size: context.dp(20),
                                            color: textSecondary,
                                          ),
                                          prefixIconConstraints: BoxConstraints(
                                            minWidth: context.dp(42),
                                            minHeight: context.dp(40),
                                          ),
                                          suffixIconConstraints: BoxConstraints(
                                            minWidth: context.dp(42),
                                            minHeight: context.dp(40),
                                          ),
                                          suffixIcon: IconButton(
                                            icon: Icon(
                                              isPasswordVisible
                                                  ? Icons.visibility_rounded
                                                  : Icons
                                                        .visibility_off_rounded,
                                              size: context.dp(20),
                                              color: textSecondary,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                isPasswordVisible =
                                                    !isPasswordVisible;
                                              });
                                            },
                                          ),
                                          hintText: "••••••••",
                                          hintStyle: TextStyle(
                                            fontSize: context.sp(14),
                                            color: textSecondary.withValues(
                                              alpha: 0.65,
                                            ),
                                          ),
                                          filled: true,
                                          fillColor: fieldFill,
                                          contentPadding: EdgeInsets.symmetric(
                                            horizontal: context.dp(16),
                                            vertical: context.dp(13),
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: borderColor,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: borderColor,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(24),
                                            ),
                                            borderSide: BorderSide(
                                              color: colorScheme.primary,
                                              width: 1.4,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: context.dp(20)),

                                      // Login Primary Monochrome Action Button
                                      SizedBox(
                                        width: double.infinity,
                                        height: context.dp(48),
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                colorScheme.primary,
                                            foregroundColor:
                                                colorScheme.onPrimary,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(24),
                                                  ),
                                            ),
                                          ),
                                          onPressed: _isLoading
                                              ? null
                                              : () {
                                                  HapticFeedback.selectionClick();
                                                  loginuser();
                                                },
                                          child: _isLoading
                                              ? SizedBox(
                                                  width: context.dp(20),
                                                  height: context.dp(20),
                                                  child:
                                                      CircularProgressIndicator(
                                                        color: colorScheme
                                                            .onPrimary,
                                                        strokeWidth: 2.2,
                                                      ),
                                                )
                                              : Text(
                                                  'Login',
                                                  style: TextStyle(
                                                    fontSize: context.sp(16),
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                        ),
                                      ),
                                      SizedBox(height: context.dp(20)),

                                      // Social Divider
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Container(
                                              height: 1,
                                              color: borderColor,
                                            ),
                                          ),
                                          Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: context.dp(12),
                                            ),
                                            child: Text(
                                              'OR CONTINUE WITH',
                                              style: TextStyle(
                                                fontSize: context.sp(10),
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 1.2,
                                                color: textSecondary,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Container(
                                              height: 1,
                                              color: borderColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: context.dp(16)),

                                      // Full-width Google Sign-In Button
                                      SizedBox(
                                        width: double.infinity,
                                        height: context.dp(46),
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: textPrimary,
                                            backgroundColor:
                                                AppColors.primaryBg(isDark),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(24),
                                                  ),
                                            ),
                                            side: BorderSide(
                                              color: borderColor,
                                              width: 1.2,
                                            ),
                                          ),
                                          onPressed: _isLoading
                                              ? null
                                              : () {
                                                  HapticFeedback.selectionClick();
                                                  loginWithGoogle();
                                                },
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              GoogleLogoIcon(
                                                size: context.dp(18),
                                              ),
                                              SizedBox(width: context.dp(10)),
                                              Flexible(
                                                child: Text(
                                                  'Continue with Google',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: context.sp(14.5),
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: context.dp(20)),

                            // Footer Link
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  "Don't have an account? ",
                                  style: TextStyle(
                                    color: textSecondary,
                                    fontSize: context.sp(13.5),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const Sighuppage(),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.dp(4),
                                      vertical: context.dp(4),
                                    ),
                                    child: Text(
                                      "Sign Up",
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontWeight: FontWeight.w700,
                                        decoration: TextDecoration.underline,
                                        fontSize: context.sp(13.5),
                                      ),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
