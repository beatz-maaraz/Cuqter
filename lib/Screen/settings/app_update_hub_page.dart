import 'package:cuqter/Screen/settings/app_update_screen.dart';
import 'package:cuqter/data/app_release_history.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:package_info_plus/package_info_plus.dart';

/// Dedicated **Settings → App Update** page showing the app name, installed
/// version, interactive **Check for Updates** action with live status, and the
/// static **What's New** release history.
class AppUpdateHubPage extends StatefulWidget {
  const AppUpdateHubPage({super.key});

  @override
  State<AppUpdateHubPage> createState() => _AppUpdateHubPageState();
}

enum _CheckState { idle, checking, upToDate, updateAvailable, error }

class _AppUpdateHubPageState extends State<AppUpdateHubPage>
    with SingleTickerProviderStateMixin {
  String _appName = 'Cuqter';
  String _version = '';
  String _buildNumber = '';
  String _remoteReleaseNotes = '';
  _CheckState _checkState = _CheckState.idle;
  UpdateInfo? _availableUpdate;
  bool _isPressed = false;
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _loadPackageInfo();
    _loadRemoteReleaseNotes();
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  Future<void> _loadRemoteReleaseNotes({bool forceRefresh = false}) async {
    final notes = await UpdateService.getReleaseNotes(
      forceRefresh: forceRefresh,
    );
    if (!mounted || notes.isEmpty) return;
    setState(() => _remoteReleaseNotes = notes);
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _appName = info.appName.isNotEmpty ? info.appName : 'Cuqter';
        _version = info.version.trim();
        _buildNumber = info.buildNumber.trim();
      });
    } catch (_) {}
  }

  Future<void> _handleBottomAction() async {
    if (_checkState == _CheckState.checking) return;
    HapticFeedback.lightImpact();
    if (_checkState == _CheckState.updateAvailable &&
        _availableUpdate != null) {
      await AppUpdateScreen.show(context, _availableUpdate!);
      return;
    }
    await _checkForUpdates();
  }

  Future<void> _checkForUpdates() async {
    if (_checkState == _CheckState.checking) return;
    final startedAt = DateTime.now();
    setState(() {
      _checkState = _CheckState.checking;
    });
    _spinController.repeat();

    try {
      final info = await UpdateService.checkForUpdate(forceRefresh: true);
      final notes = await UpdateService.getReleaseNotes(forceRefresh: false);

      // Ensure at least one smooth beat so fast/cached checks don't flicker.
      final elapsed = DateTime.now().difference(startedAt);
      const minDisplay = Duration(milliseconds: 700);
      if (elapsed < minDisplay) {
        await Future<void>.delayed(minDisplay - elapsed);
      }

      if (!mounted) return;
      if (notes.isNotEmpty) {
        _remoteReleaseNotes = notes;
      }
      if (info != null) {
        setState(() {
          _availableUpdate = info;
          _checkState = _CheckState.updateAvailable;
        });
        _spinController.stop();
        _spinController.reset();
        await AppUpdateScreen.show(context, info);
      } else {
        setState(() {
          _availableUpdate = null;
          _checkState = _CheckState.upToDate;
        });
        _spinController.stop();
        _spinController.reset();
      }
    } catch (_) {
      final elapsed = DateTime.now().difference(startedAt);
      const minDisplay = Duration(milliseconds: 700);
      if (elapsed < minDisplay) {
        await Future<void>.delayed(minDisplay - elapsed);
      }
      if (!mounted) return;
      setState(() {
        _checkState = _CheckState.error;
      });
      _spinController.stop();
      _spinController.reset();
    }
  }

  Widget _buildBottomActionBar({
    required bool isDark,
    required Color bg,
    required Color cardBg,
    required Color fg,
    required Color muted,
    required Color divider,
    required Color inverseFg,
  }) {
    final bool isChecking = _checkState == _CheckState.checking;
    final bool isUpToDate = _checkState == _CheckState.upToDate;
    final bool isError = _checkState == _CheckState.error;

    final Color buttonBg;
    final Color buttonFg;
    final BorderSide buttonBorder;
    final Widget iconWidget;
    final String labelText;

    switch (_checkState) {
      case _CheckState.idle:
        buttonBg = fg;
        buttonFg = inverseFg;
        buttonBorder = BorderSide.none;
        iconWidget = huge.HugeIcon(
          key: const ValueKey('icon_idle'),
          icon: huge.HugeIcons.strokeRoundedRefresh,
          color: buttonFg,
          size: context.dp(18),
          strokeWidth: 2.0,
        );
        labelText = 'Check for Updates';
        break;
      case _CheckState.checking:
        buttonBg = cardBg;
        buttonFg = fg;
        buttonBorder = BorderSide(color: divider);
        iconWidget = RotationTransition(
          key: const ValueKey('icon_checking'),
          alignment: Alignment.center,
          turns: _spinController,
          child: SizedBox(
            width: context.dp(18),
            height: context.dp(18),
            child: Center(
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedRefresh,
                color: buttonFg,
                size: context.dp(18),
                strokeWidth: 2.0,
              ),
            ),
          ),
        );
        labelText = 'Checking for updates...';
        break;
      case _CheckState.upToDate:
        buttonBg = cardBg;
        buttonFg = fg;
        buttonBorder = BorderSide(color: divider);
        iconWidget = huge.HugeIcon(
          key: const ValueKey('icon_uptodate'),
          icon: huge.HugeIcons.strokeRoundedCheckmarkCircle02,
          color: buttonFg,
          size: context.dp(18),
          strokeWidth: 2.0,
        );
        labelText = "You're up to date";
        break;
      case _CheckState.updateAvailable:
        buttonBg = fg;
        buttonFg = inverseFg;
        buttonBorder = BorderSide.none;
        iconWidget = huge.HugeIcon(
          key: const ValueKey('icon_update'),
          icon: huge.HugeIcons.strokeRoundedDownload04,
          color: buttonFg,
          size: context.dp(18),
          strokeWidth: 2.0,
        );
        labelText = 'Update to v${_availableUpdate?.latestVersion ?? ''}';
        break;
      case _CheckState.error:
        buttonBg = cardBg;
        buttonFg = fg;
        buttonBorder = BorderSide(color: divider);
        iconWidget = huge.HugeIcon(
          key: const ValueKey('icon_error'),
          icon: huge.HugeIcons.strokeRoundedAlertCircle,
          color: buttonFg,
          size: context.dp(18),
          strokeWidth: 2.0,
        );
        labelText = "Couldn't check · Retry";
        break;
    }

    return SafeArea(
      top: false,
      child: Container(
        color: Colors.transparent,
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.dp(14),
                context.dp(12),
                context.dp(14),
                context.dp(12),
              ),
              child: AnimatedScale(
                scale: _isPressed && !isChecking ? 0.975 : 1.0,
                duration: const Duration(milliseconds: 120),
                curve: Curves.easeOutCubic,
                child: Material(
                  color: Colors.transparent,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    width: double.infinity,
                    height: context.dp(46),
                    decoration: BoxDecoration(
                      color: buttonBg,
                      borderRadius: BorderRadius.circular(context.dp(14)),
                      border: buttonBorder == BorderSide.none
                          ? null
                          : Border.fromBorderSide(buttonBorder),
                    ),
                    child: InkWell(
                      onTap: isChecking ? null : _handleBottomAction,
                      onHighlightChanged: (pressed) {
                        if (_isPressed != pressed) {
                          setState(() => _isPressed = pressed);
                        }
                      },
                      borderRadius: BorderRadius.circular(context.dp(14)),
                      splashColor: buttonFg.withValues(alpha: 0.1),
                      highlightColor: buttonFg.withValues(alpha: 0.06),
                      child: Center(
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          clipBehavior: Clip.none,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: context.dp(18),
                                height: context.dp(18),
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 240),
                                  switchInCurve: Curves.easeOutBack,
                                  switchOutCurve: Curves.easeInCubic,
                                  layoutBuilder:
                                      (currentChild, previousChildren) => Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          ...previousChildren,
                                          ?currentChild,
                                        ],
                                      ),
                                  transitionBuilder: (child, animation) =>
                                      FadeTransition(
                                        opacity: animation,
                                        child: ScaleTransition(
                                          scale: Tween<double>(
                                            begin: 0.7,
                                            end: 1.0,
                                          ).animate(animation),
                                          child: child,
                                        ),
                                      ),
                                  child: Center(
                                    key: ValueKey('icon_${_checkState.name}'),
                                    child: iconWidget,
                                  ),
                                ),
                              ),
                              SizedBox(width: context.dp(8)),
                              Flexible(
                                child: ClipRect(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 220),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    layoutBuilder:
                                        (currentChild, previousChildren) =>
                                            Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                ...previousChildren,
                                                ?currentChild,
                                              ],
                                            ),
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: SlideTransition(
                                            position: Tween<Offset>(
                                              begin: const Offset(0, 0.12),
                                              end: Offset.zero,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: Text(
                                      labelText,
                                      key: ValueKey(
                                        'label_${_checkState.name}',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: context.sp(14),
                                        fontWeight: FontWeight.w700,
                                        height: 1.1,
                                        letterSpacing: -0.1,
                                        color: isUpToDate || isError
                                            ? fg
                                            : buttonFg,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    final String versionDisplay = _version.isEmpty
        ? 'Version loading...'
        : (_buildNumber.isNotEmpty
              ? 'Version $_version ($_buildNumber)'
              : 'Version $_version');

    return Scaffold(
      backgroundColor: bg,
      extendBody: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: fg,
            size: context.dp(22),
            strokeWidth: 1.9,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'App Update',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: fg,
            fontSize: context.sp(17),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(14),
              vertical: context.dp(10),
            ),
            children: [
              // Header + Check for Updates action card
              Container(
                padding: EdgeInsets.all(context.dp(18)),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(context.dp(20)),
                  border: Border.all(color: divider),
                ),
                child: Column(
                  children: [
                    Container(
                      width: context.dp(58),
                      height: context.dp(58),
                      decoration: BoxDecoration(
                        color: elevatedBg,
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        border: Border.all(color: divider),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(context.dp(17)),
                        child: Image.asset(
                          'assets/icon/icon.png',
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Center(
                            child: Text(
                              'C',
                              style: TextStyle(
                                fontSize: context.sp(24),
                                fontWeight: FontWeight.w800,
                                color: fg,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(12)),
                    Text(
                      _appName,
                      style: TextStyle(
                        fontSize: context.sp(19),
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: fg,
                      ),
                    ),
                    SizedBox(height: context.dp(4)),
                    Text(
                      versionDisplay,
                      style: TextStyle(
                        fontSize: context.sp(12.5),
                        fontWeight: FontWeight.w600,
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: context.dp(18)),

              // Static Release History ("What's New")
              Padding(
                padding: EdgeInsets.only(
                  left: context.dp(4),
                  bottom: context.dp(6),
                ),
                child: Text(
                  "WHAT'S NEW",
                  style: TextStyle(
                    fontSize: context.sp(11),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: muted,
                  ),
                ),
              ),
              ...List.generate(kAppReleaseHistory.length, (i) {
                final entry = kAppReleaseHistory[i];
                final isCurrent = i == 0 || entry.version == _version;
                return Container(
                  margin: EdgeInsets.only(bottom: context.dp(10)),
                  padding: EdgeInsets.all(context.dp(16)),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(context.dp(18)),
                    border: Border.all(
                      color: isCurrent ? fg.withValues(alpha: 0.32) : divider,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'v${entry.version}',
                            style: TextStyle(
                              fontSize: context.sp(15),
                              fontWeight: FontWeight.w800,
                              color: fg,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          SizedBox(width: context.dp(8)),
                          if (isCurrent)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(8),
                                vertical: context.dp(2.5),
                              ),
                              decoration: BoxDecoration(
                                color: fg.withValues(
                                  alpha: isDark ? 0.14 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(
                                  context.dp(10),
                                ),
                              ),
                              child: Text(
                                'CURRENT',
                                style: TextStyle(
                                  fontSize: context.sp(9.5),
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: fg,
                                ),
                              ),
                            ),
                          const Spacer(),
                          Text(
                            entry.date,
                            style: TextStyle(
                              fontSize: context.sp(11.5),
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: context.dp(10)),
                      ...parseWhatsNewNotes(
                        (isCurrent && _remoteReleaseNotes.isNotEmpty)
                            ? _remoteReleaseNotes
                            : entry.changes,
                      ).map(
                        (item) => Padding(
                          padding: EdgeInsets.only(bottom: context.dp(6)),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.emoji != null)
                                SizedBox(
                                  width: context.dp(20),
                                  child: Text(
                                    item.emoji!,
                                    style: TextStyle(fontSize: context.sp(13)),
                                  ),
                                )
                              else
                                Padding(
                                  padding: EdgeInsets.only(top: context.dp(6)),
                                  child: Container(
                                    width: context.dp(4.5),
                                    height: context.dp(4.5),
                                    decoration: BoxDecoration(
                                      color: isCurrent ? fg : muted,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              SizedBox(width: context.dp(10)),
                              Expanded(
                                child: Text(
                                  item.text,
                                  style: TextStyle(
                                    fontSize: context.sp(13),
                                    height: 1.38,
                                    color: fg.withValues(
                                      alpha: isCurrent ? 0.92 : 0.78,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              SizedBox(height: context.dp(88)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomActionBar(
        isDark: isDark,
        bg: bg,
        cardBg: cardBg,
        fg: fg,
        muted: muted,
        divider: divider,
        inverseFg: inverseFg,
      ),
    );
  }
}
