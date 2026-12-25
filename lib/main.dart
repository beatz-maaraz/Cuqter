import 'package:cuqter/widgets/session_validator_wrapper.dart';
import 'dart:ui';
import 'package:cuqter/Account/login.dart';
import 'package:cuqter/Screen/home/navigation_screen.dart';
import 'package:cuqter/Screen/home/desktop_navigation_screen.dart';
import 'package:cuqter/responsive/responsive_layout.dart';
import 'package:cuqter/providers/chat_provider.dart';
import 'package:cuqter/providers/theme_provider.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cloud_firestore/cloud_firestore.dart'
    show FirebaseFirestore, Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/services/notification_service.dart';
import 'package:cuqter/services/deep_link_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:cuqter/services/biometric_service.dart';
import 'package:cuqter/Screen/settings/app_lock_screen.dart';
import 'firebase_options.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final data = message.data;
  final type = data['type'];

  // 1. If it's a call invite or call cancellation, handle Full-Screen Intent / CallKit:
  if (type == 'call_invite' || type == 'video_call' || type == 'voice_call') {
    final roomId = data['roomId'] ?? message.notification?.body ?? '';
    final callerName =
        data['callerName'] ??
        message.notification?.title ??
        data['title'] ??
        'Incoming Call';
    final callerId = data['callerId'] ?? data['senderId'] ?? '';
    final isVideoCall = data['isVideoCall'] == 'true' || type == 'video_call';
    final callerPic = data['callerPic'] ?? data['senderProfilePic'];

    if (roomId.isNotEmpty) {
      await NotificationService.showIncomingCallNotification(
        callerName: callerName,
        roomId: roomId,
        callerId: callerId,
        isVideoCall: isVideoCall,
        callerPic: callerPic,
      );
    }
    return;
  }

  if (type == 'call_cancel') {
    final roomId = data['roomId'];
    if (roomId != null && roomId.isNotEmpty) {
      await NotificationService.cancelCallNotification(roomId);
    }
    return;
  }

  // 2. Eliminate duplicate alerts:
  // When the message payload contains a notification block, the OS (Android / iOS)
  // automatically posts and displays the banner in the system tray.
  // We MUST NOT show another local notification here, or the user receives duplicate alerts!
  if (message.notification != null) {
    return;
  }

  // 3. Fallback for data-only messages:
  await showMessageNotification(message);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Optimize RAM usage and image decoding
  if (kIsWeb) {
    BrowserContextMenu.disableContextMenu();
    PaintingBinding.instance.imageCache.maximumSize = 120;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 48 * 1024 * 1024;
  } else {
    PaintingBinding.instance.imageCache.maximumSize = 80;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 36 * 1024 * 1024;
  }

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 40 * 1024 * 1024,
    );
  } catch (_) {}
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    await BiometricService.isAppLockEnabled();
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: const MainApp(),
    ),
  );
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return const ClampingScrollPhysics(
        parent: RangeMaintainingScrollPhysics(),
      );
    }
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  late final Stream<User?> _authStream;
  late final Widget _rootHome;
  bool _precached = false;

  static final ThemeData _lightTheme = _buildLightTheme();
  static final ThemeData _darkTheme = _buildDarkTheme();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authStream = FirebaseAuth.instance.authStateChanges();
    _rootHome = AppLockWrapper(
      child: StreamBuilder<User?>(
        stream: _authStream,
        initialData: FirebaseAuth.instance.currentUser,
        builder: (context, snapshot) {
          if (snapshot.hasData || FirebaseAuth.instance.currentUser != null) {
            return const SessionValidatorWrapper(
              child: ResponsiveLayout(
                mobileLayout: NavigationScreen(),
                desktopLayout: DesktopNavigationScreen(),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox.shrink();
          }
          return const Loginpage();
        },
      ),
    );
    if (!kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        DeepLinkService().init(navigatorKey);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          precacheImage(const AssetImage('assets/icon/icon.png'), context);
          precacheImage(
            const AssetImage('assets/icon/google_icon.png'),
            context,
          );
        } catch (_) {}
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<ThemeProvider, ThemeMode>(
      (provider) => provider.themeMode,
    );

    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Cuqter',
      scrollBehavior: const AppScrollBehavior(),
      builder: (context, child) {
        return MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.35,
          child: child ?? const SizedBox.shrink(),
        );
      },
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 300),
      themeAnimationCurve: Curves.easeOutCubic,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      home: _rootHome,
    );
  }

  static ThemeData _buildLightTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        colorScheme: const ColorScheme.light(
          primary: AppColors.accentMonochromeLight,
          onPrimary: Colors.white,
          primaryContainer: AppColors.lightSurfaceContainerHighest,
          onPrimaryContainer: AppColors.lightTextPrimary,
          secondary: Color(0xFF3F3F46),
          onSecondary: Colors.white,
          secondaryContainer: AppColors.lightChatListSurface,
          onSecondaryContainer: AppColors.lightTextPrimary,
          tertiary: Color(0xFF52525B),
          onTertiary: Colors.white,
          error: AppColors.errorFailed,
          onError: Colors.white,
          errorContainer: Color(0xFFFEE2E2),
          onErrorContainer: Color(0xFF7F1D1D),
          surface: AppColors.lightBackground,
          surfaceDim: AppColors.lightSurfaceContainerHigh,
          surfaceBright: AppColors.lightBackground,
          surfaceContainerLowest: AppColors.lightBackground,
          surfaceContainerLow: Color(0xFFFAFAFA),
          surfaceContainer: AppColors.lightChatListSurface,
          surfaceContainerHigh: AppColors.lightSurfaceContainerHigh,
          surfaceContainerHighest: AppColors.lightSurfaceContainerHighest,
          onSurface: AppColors.lightTextPrimary,
          onSurfaceVariant: AppColors.lightTextSecondary,
          outline: AppColors.lightModalBorder,
          outlineVariant: AppColors.lightDivider,
          scrim: AppColors.lightScrim,
        ),
        scaffoldBackgroundColor: AppColors.lightBackground,
        dividerColor: AppColors.lightDivider,
        dividerTheme: const DividerThemeData(
          color: AppColors.lightDivider,
          thickness: 1,
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: AppColors.lightBackground,
          indicatorColor: AppColors.lightSurfaceContainerHighest,
          minWidth: 72,
          selectedIconTheme: IconThemeData(
            color: AppColors.lightTextPrimary,
            size: 21,
          ),
          unselectedIconTheme: IconThemeData(
            color: AppColors.lightTextSecondary,
            size: 21,
          ),
          selectedLabelTextStyle: TextStyle(
            color: AppColors.lightTextPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
            letterSpacing: 0.2,
          ),
          unselectedLabelTextStyle: TextStyle(
            color: AppColors.lightTextSecondary,
            fontWeight: FontWeight.w500,
            fontSize: 10.5,
            letterSpacing: 0.2,
          ),
          useIndicator: true,
          indicatorShape: StadiumBorder(),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.lightBackground,
          foregroundColor: AppColors.lightTextPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: IconThemeData(color: AppColors.lightTextPrimary),
        ),
        listTileTheme: const ListTileThemeData(
          horizontalTitleGap: 12,
          minVerticalPadding: 6,
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.lightModalSurface,
          surfaceTintColor: Colors.transparent,
          barrierColor: AppColors.lightScrim,
          elevation: 16,
          shadowColor: Colors.black.withValues(alpha: 0.28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(
              color: AppColors.lightModalBorder,
              width: 1.25,
            ),
          ),
          titleTextStyle: const TextStyle(
            color: AppColors.lightTextPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          contentTextStyle: const TextStyle(
            color: AppColors.lightTextSecondary,
            fontSize: 14,
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: AppColors.lightModalSurface,
          modalBackgroundColor: AppColors.lightModalSurface,
          modalBarrierColor: AppColors.lightScrim,
          surfaceTintColor: Colors.transparent,
          elevation: 16,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: AppColors.lightModalBorder, width: 1.2),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: AppColors.lightModalSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 12,
          shadowColor: Colors.black.withValues(alpha: 0.22),
          textStyle: const TextStyle(
            color: AppColors.lightTextPrimary,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(
              color: AppColors.lightModalBorder,
              width: 1.2,
            ),
          ),
        ),
        cardTheme: CardThemeData(
          color: AppColors.lightChatListSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.lightDivider),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.lightModalSurface,
          actionTextColor: AppColors.accentMonochromeLight,
          elevation: 6,
          contentTextStyle: const TextStyle(
            color: AppColors.lightTextPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            height: 1.25,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(
              color: AppColors.lightModalBorder,
              width: 1.2,
            ),
          ),
        ),
      );

  static ThemeData _buildDarkTheme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        colorScheme: const ColorScheme.dark(
          primary: AppColors.accentMonochromeDark,
          onPrimary: AppColors.lightTextPrimary,
          primaryContainer: AppColors.outgoingMessageDark,
          onPrimaryContainer: AppColors.darkTextPrimary,
          secondary: AppColors.darkTextSecondary,
          onSecondary: AppColors.lightTextPrimary,
          secondaryContainer: AppColors.darkSurfaceContainerHigh,
          onSecondaryContainer: AppColors.darkTextPrimary,
          tertiary: Color(0xFFD4D4D8),
          onTertiary: AppColors.lightTextPrimary,
          error: AppColors.errorFailed,
          onError: Colors.white,
          errorContainer: Color(0xFF450A0A),
          onErrorContainer: Color(0xFFFCA5A5),
          surface: AppColors.darkBackground,
          surfaceDim: AppColors.darkBackground,
          surfaceBright: AppColors.darkSurfaceContainerHigh,
          surfaceContainerLowest: AppColors.darkBackground,
          surfaceContainerLow: Color(0xFF121214),
          surfaceContainer: AppColors.darkChatListSurface,
          surfaceContainerHigh: AppColors.darkSurfaceContainerHigh,
          surfaceContainerHighest: AppColors.darkSurfaceContainerHighest,
          onSurface: AppColors.darkTextPrimary,
          onSurfaceVariant: AppColors.darkTextSecondary,
          outline: AppColors.darkModalBorder,
          outlineVariant: AppColors.darkDivider,
          scrim: AppColors.darkScrim,
        ),
        scaffoldBackgroundColor: AppColors.darkBackground,
        dividerColor: AppColors.darkDivider,
        dividerTheme: const DividerThemeData(
          color: AppColors.darkDivider,
          thickness: 1,
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: AppColors.darkBackground,
          indicatorColor: AppColors.darkSurfaceContainerHigh,
          minWidth: 72,
          selectedIconTheme: IconThemeData(
            color: AppColors.darkTextPrimary,
            size: 21,
          ),
          unselectedIconTheme: IconThemeData(
            color: AppColors.darkTextSecondary,
            size: 21,
          ),
          selectedLabelTextStyle: TextStyle(
            color: AppColors.darkTextPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
            letterSpacing: 0.2,
          ),
          unselectedLabelTextStyle: TextStyle(
            color: AppColors.darkTextSecondary,
            fontWeight: FontWeight.w500,
            fontSize: 10.5,
            letterSpacing: 0.2,
          ),
          useIndicator: true,
          indicatorShape: StadiumBorder(),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.darkBackground,
          foregroundColor: AppColors.darkTextPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          iconTheme: IconThemeData(color: AppColors.darkTextPrimary),
        ),
        listTileTheme: const ListTileThemeData(
          horizontalTitleGap: 12,
          minVerticalPadding: 6,
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: AppColors.darkChatListSurface,
          selectedItemColor: AppColors.darkTextPrimary,
          unselectedItemColor: AppColors.darkTextSecondary,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.darkModalSurface,
          surfaceTintColor: Colors.transparent,
          barrierColor: AppColors.darkScrim,
          elevation: 18,
          shadowColor: Colors.black.withValues(alpha: 0.65),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(
              color: AppColors.darkModalBorder,
              width: 1.25,
            ),
          ),
          titleTextStyle: const TextStyle(
            color: AppColors.darkTextPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          contentTextStyle: const TextStyle(
            color: AppColors.darkTextSecondary,
            fontSize: 14,
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: AppColors.darkModalSurface,
          modalBackgroundColor: AppColors.darkModalSurface,
          modalBarrierColor: AppColors.darkScrim,
          surfaceTintColor: Colors.transparent,
          elevation: 18,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: AppColors.darkModalBorder, width: 1.2),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: AppColors.darkModalSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 14,
          shadowColor: Colors.black.withValues(alpha: 0.55),
          textStyle: const TextStyle(
            color: AppColors.darkTextPrimary,
            fontSize: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(
              color: AppColors.darkModalBorder,
              width: 1.2,
            ),
          ),
        ),
        cardTheme: CardThemeData(
          color: AppColors.darkChatListSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.darkDivider),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.darkModalSurface,
          actionTextColor: AppColors.accentMonochromeDark,
          elevation: 8,
          contentTextStyle: const TextStyle(
            color: AppColors.darkTextPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            height: 1.25,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(
              color: AppColors.darkModalBorder,
              width: 1.2,
            ),
          ),
        ),
      );
}

class AppLockWrapper extends StatefulWidget {
  final Widget child;
  const AppLockWrapper({super.key, required this.child});

  @override
  State<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends State<AppLockWrapper>
    with WidgetsBindingObserver {
  late bool _isLocked;
  bool _isPaused = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _isLocked =
        BiometricService.appLockEnabled &&
        FirebaseAuth.instance.currentUser != null;
    _checkAppLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _isPaused = true;
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (_isPaused && !_isLocked) {
        _isPaused = false;
        _checkAppLockOnResume();
      }
    }
  }

  Future<void> _checkAppLock() async {
    if (BiometricService.isAuthenticating) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final isLockEnabled = await BiometricService.isAppLockEnabled();
    if (mounted) {
      setState(() {
        _isLocked = isLockEnabled;
      });
    }
  }

  Future<void> _checkAppLockOnResume() async {
    if (BiometricService.isAuthenticating) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final isLockEnabled = await BiometricService.isAppLockEnabled();
    if (!isLockEnabled) return;

    final timeoutSeconds = await BiometricService.getAppLockTimeoutSeconds();
    if (timeoutSeconds > 0 && _pausedAt != null) {
      final elapsed = DateTime.now().difference(_pausedAt!).inSeconds;
      if (elapsed < timeoutSeconds) {
        return;
      }
    }

    if (mounted) {
      setState(() {
        _isLocked = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLocked) {
      return AppLockScreen(
        onUnlocked: () {
          if (mounted) {
            setState(() {
              _isLocked = false;
              _isPaused = false;
            });
          }
        },
      );
    }
    return widget.child;
  }
}
