import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Compact monochrome app update dialog.
/// Call [UpdateDialog.show] after [UpdateService.checkForUpdate] returns [UpdateInfo].
class UpdateDialog extends StatelessWidget {
  final UpdateInfo info;

  static bool _isShowing = false;

  const UpdateDialog({super.key, required this.info});

  static Future<void> show(BuildContext context, UpdateInfo info) async {
    if (_isShowing || !context.mounted) return;
    _isShowing = true;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !info.forceUpdate,
        barrierColor: AppColors.modalScrim(isDark),
        builder: (_) => UpdateDialog(info: info),
      );
    } finally {
      _isShowing = false;
    }
  }

  Future<void> _openDownload(BuildContext context) async {
    String url = info.downloadUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (context.mounted) {
        showCustomSnackBar(
          context,
          'Invalid update URL',
          type: SnackBarType.error,
        );
      }
      return;
    }

    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      try {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        launched = false;
      }
    }
    if (!launched && context.mounted) {
      showCustomSnackBar(
        context,
        'Could not open: $url',
        type: SnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: !info.forceUpdate,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(20),
            vertical: context.dp(24),
          ),
          child: Material(
            color: Colors.transparent,
            child: _DialogCard(
              info: info,
              isDark: isDark,
              onDownload: (ctx) => _openDownload(ctx),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogCard extends StatefulWidget {
  final UpdateInfo info;
  final bool isDark;
  final void Function(BuildContext) onDownload;

  const _DialogCard({
    required this.info,
    required this.isDark,
    required this.onDownload,
  });

  @override
  State<_DialogCard> createState() => _DialogCardState();
}

class _DialogCardState extends State<_DialogCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _scale = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final info = widget.info;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final actionBg = textMain;
    final actionFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(
            context,
            maxWidth: 332,
            maxHeightFraction: 0.78,
          ),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: AppColors.modalDecoration(
              context,
              borderRadius: context.dp(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(14),
                    vertical: context.dp(12),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    border: Border(
                      bottom: BorderSide(
                        color: AppColors.dividerColor(isDark),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: context.dp(34),
                        height: context.dp(34),
                        decoration: BoxDecoration(
                          color: actionBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.system_update_rounded,
                          color: actionFg,
                          size: context.dp(17),
                        ),
                      ),
                      SizedBox(width: context.dp(10)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              info.forceUpdate
                                  ? 'Required Update'
                                  : 'Update Available',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textMain,
                                fontSize: context.sp(15.5),
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(height: context.dp(2)),
                            Text(
                              'v${info.currentVersion} → v${info.latestVersion}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: context.clampedTextScaler(
                                maxScale: 1.15,
                              ),
                              style: TextStyle(
                                color: textMuted,
                                fontSize: context.sp(11),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      context.dp(14),
                      context.dp(12),
                      context.dp(14),
                      context.dp(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          info.forceUpdate
                              ? 'This version is no longer supported. Update Cuqter to continue.'
                              : 'A new version of Cuqter is ready with the latest fixes.',
                          style: TextStyle(
                            fontSize: context.sp(12),
                            color: textMuted,
                            height: 1.4,
                          ),
                        ),
                        if (info.releaseNotes.isNotEmpty) ...[
                          SizedBox(height: context.dp(10)),
                          Container(
                            width: double.infinity,
                            constraints: BoxConstraints(
                              maxHeight: context.dp(136),
                            ),
                            padding: EdgeInsets.all(context.dp(10)),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceCard(isDark),
                              borderRadius: BorderRadius.circular(
                                context.dp(12),
                              ),
                              border: Border.all(
                                color: AppColors.dividerColor(isDark),
                              ),
                            ),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'What\'s new',
                                    style: TextStyle(
                                      fontSize: context.sp(11),
                                      fontWeight: FontWeight.w700,
                                      color: textMain,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(4)),
                                  Text(
                                    info.releaseNotes,
                                    style: TextStyle(
                                      fontSize: context.sp(11.5),
                                      color: textMuted,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        SizedBox(height: context.dp(14)),
                        Row(
                          children: [
                            if (!info.forceUpdate) ...[
                              Expanded(
                                child: SizedBox(
                                  height: context.dp(38),
                                  child: TextButton(
                                    onPressed: () => Navigator.of(context).pop(),
                                    style: TextButton.styleFrom(
                                      backgroundColor:
                                          AppColors.elevatedSurface(isDark),
                                      foregroundColor: textMain,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(11),
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      'Later',
                                      style: TextStyle(
                                        fontSize: context.sp(12.5),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: context.dp(8)),
                            ],
                            Expanded(
                              flex: info.forceUpdate ? 1 : 2,
                              child: SizedBox(
                                height: context.dp(38),
                                child: ElevatedButton.icon(
                                  onPressed: () => widget.onDownload(context),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: actionBg,
                                    foregroundColor: actionFg,
                                    elevation: 0,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.dp(10),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(11),
                                      ),
                                    ),
                                  ),
                                  icon: Icon(
                                    Icons.download_rounded,
                                    size: context.dp(16),
                                  ),
                                  label: Text(
                                    'Update',
                                    style: TextStyle(
                                      fontSize: context.sp(12.5),
                                      fontWeight: FontWeight.w700,
                                    ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
