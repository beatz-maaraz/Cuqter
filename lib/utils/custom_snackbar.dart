import 'package:flutter/material.dart';

enum SnackBarType { success, error, info, warning }

/// Shows a custom styled SnackBar across the app with consistent Modern Vibrant aesthetics.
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

  final resolvedType =
      type ?? (isError ? SnackBarType.error : SnackBarType.success);

  final (Color bgColor, IconData icon) = switch (resolvedType) {
    SnackBarType.success => (const Color(0xFF059669), Icons.check_circle_rounded),
    SnackBarType.error   => (const Color(0xFFE11D48), Icons.error_rounded),
    SnackBarType.warning => (const Color(0xFFD97706), Icons.warning_rounded),
    SnackBarType.info    => (const Color(0xFF8B5CF6), Icons.info_rounded),
  };

  final screenWidth = MediaQuery.of(context).size.width;
  final isDesktop = screenWidth > 640;

  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.horizontal,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.15),
            width: 1,
          ),
        ),
        width: isDesktop ? 440 : null,
        margin: isDesktop ? null : const EdgeInsets.fromLTRB(16, 0, 16, 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        duration: duration,
        action: (onAction != null && actionLabel != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
      ),
    );
}
