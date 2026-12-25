import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

/// Compact, proportionally scaled monochrome toggle switch used consistently
/// across all settings pages.
class CompactSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const CompactSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeTrack = AppColors.textMain(isDark);
    final activeThumb = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final inactiveTrack = AppColors.elevatedSurface(isDark);
    final inactiveThumb = AppColors.textMuted(isDark);

    return SizedBox(
      width: context.dp(44.1),
      height: context.dp(27.1),
      child: FittedBox(
        fit: BoxFit.contain,
        child: Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          activeThumbColor: activeThumb,
          activeTrackColor: activeTrack,
          inactiveThumbColor: inactiveThumb,
          inactiveTrackColor: inactiveTrack,
          trackOutlineColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return activeTrack;
            }
            return AppColors.dividerColor(isDark);
          }),
        ),
      ),
    );
  }
}
