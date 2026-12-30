import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/providers/theme_provider.dart';
import 'package:cuqter/widgets/compact_switch.dart';
import 'package:cuqter/Screen/settings/labels_settings_page.dart';

class AppearanceSettingsPage extends StatefulWidget {
  const AppearanceSettingsPage({super.key});

  @override
  State<AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<AppearanceSettingsPage> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeMode = context.select<ThemeProvider, ThemeMode>(
      (provider) => provider.themeMode,
    );
    final statusInNavigation = context.select<ThemeProvider, bool>(
      (provider) => provider.statusInNavigation,
    );
    final showNavLabels = context.select<ThemeProvider, bool>(
      (provider) => provider.showNavigationLabels,
    );
    final showFriendsAlphabet = context.select<ThemeProvider, bool>(
      (provider) => provider.showFriendsAlphabet,
    );
    final onlyShowOnGroupLabel = context.select<ThemeProvider, bool>(
      (provider) => provider.onlyShowOnGroupLabel,
    );

    return Scaffold(
      backgroundColor: AppColors.primaryBg(
        theme.brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: Text(
          'Appearance',
          style: TextStyle(
            fontSize: context.sp(19),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(theme.brightness == Brightness.dark),
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: IconThemeData(
          size: context.dp(20),
          color: AppColors.textMain(theme.brightness == Brightness.dark),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(14),
                vertical: context.dp(8),
              ),
              children: [
                _buildLivePreview(colorScheme, themeMode),
                SizedBox(height: context.dp(16)),
                _buildSectionLabel('THEME MODE'),
                SizedBox(height: context.dp(8)),
                _buildThemeSelector(themeMode, colorScheme),
                SizedBox(height: context.dp(16)),
                _buildSectionLabel('LAYOUT'),
                SizedBox(height: context.dp(8)),
                _buildLayoutOptionsCard(
                  colorScheme: colorScheme,
                  statusInNavigation: statusInNavigation,
                  showNavLabels: showNavLabels,
                  showFriendsAlphabet: showFriendsAlphabet,
                ),
                SizedBox(height: context.dp(16)),
                _buildSectionLabel('GROUP SETTINGS'),
                SizedBox(height: context.dp(8)),
                _buildGroupSettingsCard(onlyShowOnGroupLabel),
                SizedBox(height: context.dp(16)),
                _buildSectionLabel('LABELS'),
                SizedBox(height: context.dp(8)),
                _buildLabelsNavigationCard(),
                SizedBox(height: context.dp(20)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.dp(4)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: AppColors.textMuted(isDark),
        ),
      ),
    );
  }

  Widget _buildLivePreview(
    ColorScheme colorScheme,
    ThemeMode themeMode,
  ) {
    final isDark =
        themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    const animDuration = Duration(milliseconds: 300);
    const animCurve = Curves.easeOutCubic;
    final cardWidth =
        (MediaQuery.sizeOf(context).width - context.dp(28)).clamp(240.0, 652.0);
    final bubbleMax = (cardWidth * 0.78).clamp(180.0, 420.0);

    return RepaintBoundary(
      child: AnimatedContainer(
        duration: animDuration,
        curve: animCurve,
        padding: EdgeInsets.all(context.dp(14)),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard(isDark),
          borderRadius: BorderRadius.circular(context.dp(18)),
          border: Border.all(
            color: AppColors.dividerColor(isDark),
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: animDuration,
                  curve: animCurve,
                  width: context.dp(34),
                  height: context.dp(34),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.dividerColor(isDark),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(context.dp(5)),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/icon/icon.png',
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.chat_bubble_rounded,
                            color: AppColors.textMain(isDark),
                            size: context.dp(16),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: context.dp(10)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: animDuration,
                        curve: animCurve,
                        style: TextStyle(
                          fontSize: context.sp(13.5),
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMain(isDark),
                        ),
                        child: const Text(
                          'Live Theme Preview',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(height: context.dp(1)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: context.dp(6),
                            height: context.dp(6),
                            decoration: const BoxDecoration(
                              color: AppColors.onlineSuccess,
                              shape: BoxShape.circle,
                            ),
                          ),
                          SizedBox(width: context.dp(4)),
                          AnimatedDefaultTextStyle(
                            duration: animDuration,
                            curve: animCurve,
                            style: TextStyle(
                              fontSize: context.sp(11),
                              fontWeight: FontWeight.w500,
                              color: AppColors.textMuted(isDark),
                            ),
                            child: const Text('Online'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: context.dp(12)),
            // Recipient Message
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bubbleMax),
                child: AnimatedContainer(
                  duration: animDuration,
                  curve: animCurve,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(12),
                    vertical: context.dp(8),
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceContainerHigh
                        : AppColors.lightBackground,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(context.dp(14)),
                      topRight: Radius.circular(context.dp(14)),
                      bottomRight: Radius.circular(context.dp(14)),
                      bottomLeft: Radius.circular(context.dp(4)),
                    ),
                    border: Border.all(
                      color: AppColors.dividerColor(isDark),
                      width: 1,
                    ),
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: animDuration,
                    curve: animCurve,
                    style: TextStyle(
                      fontSize: context.sp(13.5),
                      height: 1.3,
                      color: AppColors.textMain(isDark),
                    ),
                    child: const Text(
                      'How does the new theme setup look to you?',
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: context.dp(8)),
            // Sender Message
            Align(
              alignment: Alignment.centerRight,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bubbleMax),
                child: AnimatedContainer(
                  duration: animDuration,
                  curve: animCurve,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(12),
                    vertical: context.dp(8),
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.outgoingMessageDark
                        : AppColors.outgoingMessageLight,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(context.dp(14)),
                      topRight: Radius.circular(context.dp(14)),
                      bottomLeft: Radius.circular(context.dp(14)),
                      bottomRight: Radius.circular(context.dp(4)),
                    ),
                  ),
                  child: Text(
                    'Cuqter palette looks clean & crisp!',
                    style: TextStyle(
                      fontSize: context.sp(13.5),
                      height: 1.3,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeSelector(
    ThemeMode currentMode,
    ColorScheme colorScheme,
  ) {
    final themeProvider = context.read<ThemeProvider>();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildThemeCard(
            label: 'Light',
            mode: ThemeMode.light,
            icon: huge.HugeIcons.strokeRoundedSun02,
            currentMode: currentMode,
            onTap: () {
              HapticFeedback.selectionClick();
              themeProvider.setThemeMode(ThemeMode.light);
            },
            colorScheme: colorScheme,
          ),
          SizedBox(width: context.dp(8)),
          _buildThemeCard(
            label: 'Dark',
            mode: ThemeMode.dark,
            icon: huge.HugeIcons.strokeRoundedMoon02,
            currentMode: currentMode,
            onTap: () {
              HapticFeedback.selectionClick();
              themeProvider.setThemeMode(ThemeMode.dark);
            },
            colorScheme: colorScheme,
          ),
          SizedBox(width: context.dp(8)),
          _buildThemeCard(
            label: 'System',
            mode: ThemeMode.system,
            icon: huge.HugeIcons.strokeRoundedSettings02,
            currentMode: currentMode,
            onTap: () {
              HapticFeedback.selectionClick();
              themeProvider.setThemeMode(ThemeMode.system);
            },
            colorScheme: colorScheme,
          ),
        ],
      ),
    );
  }

  Widget _buildThemeCard({
    required String label,
    required ThemeMode mode,
    required List<List<dynamic>> icon,
    required ThemeMode currentMode,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
  }) {
    final isSelected = currentMode == mode;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            vertical: context.dp(12),
            horizontal: context.dp(6),
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary
                : AppColors.surfaceCard(isDark),
            borderRadius: BorderRadius.circular(context.dp(16)),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : AppColors.dividerColor(isDark),
              width: 1.25,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                huge.HugeIcon(
                  icon: icon,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : AppColors.textMuted(isDark),
                  size: context.dp(20),
                ),
                SizedBox(height: context.dp(6)),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    fontSize: context.sp(12.5),
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : AppColors.textMain(isDark),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: context.clampedTextScaler(maxScale: 1.15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLayoutOptionsCard({
    required ColorScheme colorScheme,
    required bool statusInNavigation,
    required bool showNavLabels,
    required bool showFriendsAlphabet,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: AppColors.dividerColor(isDark),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.dp(15)),
        child: Column(
          children: [
            _buildLayoutToggleTile(
              isDark: isDark,
              icon: huge.HugeIcons.strokeRoundedUserStory,
              title: 'Status in Navigation',
              subtitle: statusInNavigation
                  ? 'Shown as a navigation tab and hidden from top of Chats'
                  : 'Shown at the top of Chats instead of the navigation bar',
              value: statusInNavigation,
              showDivider: true,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                context.read<ThemeProvider>().setStatusInNavigation(value);
              },
            ),
            _buildLayoutToggleTile(
              isDark: isDark,
              icon: huge.HugeIcons.strokeRoundedText,
              title: 'Navigation Names',
              subtitle: showNavLabels
                  ? 'Show tab names (Chats, Calls, Profile) under icons'
                  : 'Hide tab names for a clean icon-only navigation bar',
              value: showNavLabels,
              showDivider: true,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                context.read<ThemeProvider>().setShowNavigationLabels(value);
              },
            ),
            _buildLayoutToggleTile(
              isDark: isDark,
              icon: huge.HugeIcons.strokeRoundedUserGroup,
              title: 'Friends Alphabet Letters',
              subtitle: showFriendsAlphabet
                  ? 'Show A–Z section letters and quick-jump sidebar on Friends'
                  : 'Hide A–Z letters and sidebar for a clean continuous list',
              value: showFriendsAlphabet,
              showDivider: false,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                context.read<ThemeProvider>().setShowFriendsAlphabet(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutToggleTile({
    required bool isDark,
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required bool value,
    required bool showDivider,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
            )
          : null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onChanged(!value),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(12),
              vertical: context.dp(10),
            ),
            child: Row(
              children: [
                Container(
                  width: context.dp(36),
                  height: context.dp(36),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    borderRadius: BorderRadius.circular(context.dp(10)),
                    border: Border.all(
                      color: AppColors.dividerColor(isDark),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: huge.HugeIcon(
                      icon: icon,
                      color: AppColors.textMain(isDark),
                      size: context.dp(19),
                    ),
                  ),
                ),
                SizedBox(width: context.dp(12)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(14),
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMain(isDark),
                        ),
                      ),
                      SizedBox(height: context.dp(2)),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: context.sp(12),
                          height: 1.3,
                          color: AppColors.textMuted(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: context.dp(8)),
                CompactSwitch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabelsNavigationCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: AppColors.dividerColor(isDark),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.dp(15)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LabelsSettingsPage(),
                ),
              );
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(12),
              ),
              child: Row(
                children: [
                  Container(
                    width: context.dp(36),
                    height: context.dp(36),
                    decoration: BoxDecoration(
                      color: AppColors.elevatedSurface(isDark),
                      borderRadius: BorderRadius.circular(context.dp(10)),
                      border: Border.all(
                        color: AppColors.dividerColor(isDark),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedTag01,
                        color: AppColors.textMain(isDark),
                        size: context.dp(19),
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Labels',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.sp(14),
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMain(isDark),
                          ),
                        ),
                        SizedBox(height: context.dp(2)),
                        Text(
                          'View, create, and reorder chat filter labels',
                          style: TextStyle(
                            fontSize: context.sp(12),
                            height: 1.3,
                            color: AppColors.textMuted(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: context.dp(8)),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted(isDark),
                    size: context.dp(22),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupSettingsCard(bool onlyShowOnGroupLabel) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: AppColors.dividerColor(isDark),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.dp(15)),
        child: _buildLayoutToggleTile(
          isDark: isDark,
          icon: huge.HugeIcons.strokeRoundedUserGroup,
          title: 'Only show on Group Label',
          subtitle: onlyShowOnGroupLabel
              ? 'Group chats are hidden from All and shown only under the Group label'
              : 'Group chats appear normally inside the All filter',
          value: onlyShowOnGroupLabel,
          showDivider: false,
          onChanged: (value) {
            HapticFeedback.selectionClick();
            context.read<ThemeProvider>().setOnlyShowOnGroupLabel(value);
          },
        ),
      ),
    );
  }
}
