import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

enum SnackBarType { success, error, info, warning }

/// Shows a compact, monochrome, responsive floating SnackBar across the app.
void showCustomSnackBar(
  BuildContext context,
  String message, {
  SnackBarType? type,
  bool isError = false,
  Duration duration = const Duration(seconds: 3),
  VoidCallback? onAction,
  String? actionLabel,
}) {
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final resolvedType =
      type ?? (isError ? SnackBarType.error : SnackBarType.success);

  final (Color accentColor, IconData icon) = switch (resolvedType) {
    SnackBarType.success => (
      AppColors.onlineSuccess,
      Icons.check_circle_rounded,
    ),
    SnackBarType.error => (AppColors.errorFailed, Icons.error_rounded),
    SnackBarType.warning => (AppColors.warning, Icons.warning_rounded),
    SnackBarType.info => (AppColors.textMain(isDark), Icons.info_rounded),
  };

  final screenWidth = MediaQuery.sizeOf(context).width;
  final isWide = screenWidth > 540;
  final double targetWidth = (screenWidth * 0.45).clamp(260.0, 360.0);
  final double horizontalMargin = isWide
      ? ((screenWidth - targetWidth) / 2).clamp(14.0, double.infinity)
      : context.dp(14);
  final textColor = AppColors.textMain(isDark);

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: context.dp(22),
              height: context.dp(22),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: accentColor,
                size: context.dp(14),
              ),
            ),
            SizedBox(width: context.dp(9)),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: context.sp(12.5),
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.modalSurface(isDark),
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.horizontal,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(12)),
          side: BorderSide(
            color: AppColors.modalBorder(isDark),
            width: 1.2,
          ),
        ),
        margin: EdgeInsets.fromLTRB(
          horizontalMargin,
          0,
          horizontalMargin,
          context.dp(12),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(8),
        ),
        duration: duration,
        action: (onAction != null && actionLabel != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: colorScheme.primary,
                onPressed: onAction,
              )
            : null,
      ),
    );
}
