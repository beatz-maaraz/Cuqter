import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/providers/theme_provider.dart';

class AppearanceSettingsPage extends StatefulWidget {
  const AppearanceSettingsPage({super.key});

  @override
  State<AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<AppearanceSettingsPage> {
  int _selectedIconIndex = 0;
  bool _isLoading = true;

  final List<Map<String, dynamic>> _appIcons = [
    {
      'name': 'Classic Violet',
      'colors': [const Color(0xFF7C3AED), const Color(0xFFC4B5FD)],
      'textColor': Colors.white,
    },
    {
      'name': 'Stealth Midnight',
      'colors': [const Color(0xFF0F172A), const Color(0xFF1E293B)],
      'textColor': const Color(0xFFC4B5FD),
    },
    {
      'name': 'Ocean Breeze',
      'colors': [const Color(0xFF0EA5E9), const Color(0xFF06B6D4)],
      'textColor': Colors.white,
    },
    {
      'name': 'Sunset Glow',
      'colors': [const Color(0xFFF43F5E), const Color(0xFFF97316)],
      'textColor': Colors.white,
    },
    {
      'name': 'Mint Fresh',
      'colors': [const Color(0xFF10B981), const Color(0xFF059669)],
      'textColor': Colors.white,
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadAppIconPreference();
  }

  Future<void> _loadAppIconPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _selectedIconIndex = prefs.getInt('selected_app_icon_index') ?? 0;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _updateAppIconPreference(int index) async {
    setState(() {
      _selectedIconIndex = index;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('selected_app_icon_index', index);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeProvider = Provider.of<ThemeProvider>(context);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Appearance',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(12),
                    vertical: context.dp(8),
                  ),
                  children: [
                    _buildLivePreview(colorScheme, themeProvider),
                    SizedBox(height: context.dp(18)),
                    _buildSectionLabel('THEME MODE'),
                    SizedBox(height: context.dp(8)),
                    _buildThemeSelector(themeProvider, colorScheme),
                    SizedBox(height: context.dp(18)),
                    _buildSectionLabel('APP ICON STYLE'),
                    SizedBox(height: context.dp(8)),
                    _buildAppIconPicker(colorScheme),
                    SizedBox(height: context.dp(14)),
                    _buildHomeScreenMockup(colorScheme),
                    SizedBox(height: context.dp(24)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionLabel(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return Text(
      label,
      style: TextStyle(
        fontSize: context.sp(11),
        fontWeight: FontWeight.w900,
        letterSpacing: 1.1,
        color: colorScheme.onSurface.withValues(alpha: 0.45),
      ),
    );
  }

  Widget _buildLivePreview(
    ColorScheme colorScheme,
    ThemeProvider themeProvider,
  ) {
    final isDark =
        themeProvider.themeMode == ThemeMode.dark ||
        (themeProvider.themeMode == ThemeMode.system &&
            MediaQuery.of(context).platformBrightness == Brightness.dark);

    return Container(
      padding: EdgeInsets.all(context.dp(14)),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(
          color: isDark
              ? AppColors.persistentBar
              : colorScheme.onSurface.withValues(alpha: 0.05),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: context.dp(30),
                height: context.dp(30),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.interactiveFocus.withValues(alpha: 0.25)
                      : colorScheme.primary.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(context.dp(5)),
                    child: _selectedIconIndex == 0
                        ? ClipOval(
                            child: Image.asset(
                              'assets/icon/icon.png',
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Icon(
                                    Icons.chat_bubble_rounded,
                                    color: isDark
                                        ? AppColors.interactiveFocus
                                        : colorScheme.primary,
                                    size: context.dp(15),
                                  ),
                            ),
                          )
                        : Icon(
                            Icons.chat_bubble_rounded,
                            color: isDark
                                ? AppColors.interactiveFocus
                                : colorScheme.primary,
                            size: context.dp(15),
                          ),
                  ),
                ),
              ),
              SizedBox(width: context.dp(8)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Theme Preview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(13),
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? AppColors.textPrimary
                            : colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Online',
                      style: TextStyle(
                        fontSize: context.sp(10),
                        color: isDark ? AppColors.textSecondary : Colors.green,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: context.dp(14)),
          // Recipient Message
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: Responsive.bubbleMaxWidth(
                  context,
                  MediaQuery.sizeOf(context).width.clamp(0.0, 680.0),
                ),
              ),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(12),
                  vertical: context.dp(9),
                ),
                margin: EdgeInsets.only(right: context.dp(24)),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.persistentBar : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(context.dp(16)),
                    topRight: Radius.circular(context.dp(16)),
                    bottomRight: Radius.circular(context.dp(16)),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.2 : 0.03,
                      ),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  'How does the new theme setup look to you?',
                  style: TextStyle(
                    fontSize: context.sp(14),
                    color: isDark ? AppColors.textPrimary : Colors.black87,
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
              constraints: BoxConstraints(
                maxWidth: Responsive.bubbleMaxWidth(
                  context,
                  MediaQuery.sizeOf(context).width.clamp(0.0, 680.0),
                ),
              ),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(12),
                  vertical: context.dp(9),
                ),
                margin: EdgeInsets.only(left: context.dp(24)),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.outgoingMessageDark
                      : AppColors.outgoingMessageLight,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(context.dp(16)),
                    topRight: Radius.circular(context.dp(16)),
                    bottomLeft: Radius.circular(context.dp(16)),
                  ),
                ),
                child: Text(
                  'Cuqter palette looks stunning! 🎨✨',
                  style: TextStyle(
                    fontSize: context.sp(14),
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeSelector(
    ThemeProvider themeProvider,
    ColorScheme colorScheme,
  ) {
    return Row(
      children: [
        _buildThemeCard(
          label: 'Light',
          mode: ThemeMode.light,
          icon: huge.HugeIcons.strokeRoundedSun02,
          currentMode: themeProvider.themeMode,
          onTap: () => themeProvider.setThemeMode(ThemeMode.light),
          colorScheme: colorScheme,
        ),
        SizedBox(width: context.dp(8)),
        _buildThemeCard(
          label: 'Dark',
          mode: ThemeMode.dark,
          icon: huge.HugeIcons.strokeRoundedMoon02,
          currentMode: themeProvider.themeMode,
          onTap: () => themeProvider.setThemeMode(ThemeMode.dark),
          colorScheme: colorScheme,
        ),
        SizedBox(width: context.dp(8)),
        _buildThemeCard(
          label: 'System',
          mode: ThemeMode.system,
          icon: huge.HugeIcons.strokeRoundedSettings02,
          currentMode: themeProvider.themeMode,
          onTap: () => themeProvider.setThemeMode(ThemeMode.system),
          colorScheme: colorScheme,
        ),
      ],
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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: EdgeInsets.symmetric(
            vertical: context.dp(12),
            horizontal: context.dp(4),
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(context.dp(16)),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.onSurface.withValues(alpha: 0.08),
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              huge.HugeIcon(
                icon: icon,
                color: isSelected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurface.withValues(alpha: 0.6),
                size: context.dp(20),
              ),
              SizedBox(height: context.dp(6)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontSize: context.sp(12),
                  fontWeight: FontWeight.bold,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppIconPicker(ColorScheme colorScheme) {
    final iconSize = context.dp(40);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(_appIcons.length, (index) {
          final iconData = _appIcons[index];
          final isSelected = _selectedIconIndex == index;
          final colors = iconData['colors'] as List<Color>;
          final textColor = iconData['textColor'] as Color;

          return GestureDetector(
            onTap: () => _updateAppIconPreference(index),
            child: Container(
              margin: EdgeInsets.only(
                right: context.dp(10),
                top: context.dp(2),
                bottom: context.dp(2),
              ),
              width: context.dp(82),
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(8),
                vertical: context.dp(10),
              ),
              decoration: BoxDecoration(
                color: colorScheme.onSurface.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(context.dp(16)),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurface.withValues(alpha: 0.08),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  index == 0
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(context.dp(10)),
                          child: Image.asset(
                            'assets/icon/icon.png',
                            width: iconSize,
                            height: iconSize,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  width: iconSize,
                                  height: iconSize,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: colors),
                                    borderRadius: BorderRadius.circular(
                                      context.dp(10),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.chat_bubble_rounded,
                                    color: textColor,
                                    size: context.dp(20),
                                  ),
                                ),
                          ),
                        )
                      : Container(
                          width: iconSize,
                          height: iconSize,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: colors,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(context.dp(10)),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.chat_bubble_rounded,
                              color: textColor,
                              size: context.dp(20),
                            ),
                          ),
                        ),
                  SizedBox(height: context.dp(6)),
                  Text(
                    iconData['name'].split(' ').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: context.clampedTextScaler(maxScale: 1.15),
                    style: TextStyle(
                      fontSize: context.sp(11),
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildHomeScreenMockup(ColorScheme colorScheme) {
    final activeIcon = _appIcons[_selectedIconIndex];
    final activeColors = activeIcon['colors'] as List<Color>;
    final activeTextColor = activeIcon['textColor'] as Color;
    final mockBoxSize = context.dp(40);

    return Container(
      padding: EdgeInsets.all(context.dp(14)),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Home Screen Mockup',
            style: TextStyle(
              fontSize: context.sp(13),
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          SizedBox(height: context.dp(12)),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.dp(16)),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    vertical: context.dp(22),
                    horizontal: context.dp(10),
                  ),
                  decoration: BoxDecoration(
                    image: const DecorationImage(
                      image: NetworkImage(
                        'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?w=500&auto=format&fit=crop&q=60',
                      ),
                      fit: BoxFit.cover,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  foregroundDecoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildMockAppIcon(
                        'Camera',
                        Colors.grey.shade800,
                        Icons.camera_alt,
                      ),
                      _buildMockAppIcon(
                        'Mail',
                        Colors.blue.shade800,
                        Icons.mail,
                      ),
                      // Cuqter App Mock Launcher Icon
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _selectedIconIndex == 0
                              ? Container(
                                  width: mockBoxSize,
                                  height: mockBoxSize,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      context.dp(11),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: activeColors.first.withValues(
                                          alpha: 0.4,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      context.dp(11),
                                    ),
                                    child: Image.asset(
                                      'assets/icon/icon.png',
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) => Icon(
                                            Icons.chat_bubble_rounded,
                                            color: activeTextColor,
                                            size: context.dp(20),
                                          ),
                                    ),
                                  ),
                                )
                              : Container(
                                  width: mockBoxSize,
                                  height: mockBoxSize,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: activeColors,
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      context.dp(11),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: activeColors.first.withValues(
                                          alpha: 0.4,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Icon(
                                      Icons.chat_bubble_rounded,
                                      color: activeTextColor,
                                      size: context.dp(20),
                                    ),
                                  ),
                                ),
                          SizedBox(height: context.dp(4)),
                          Text(
                            'Cuqter',
                            textScaler: context.clampedTextScaler(
                              maxScale: 1.1,
                            ),
                            style: TextStyle(
                              fontSize: context.sp(10),
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              shadows: const [
                                Shadow(
                                  color: Colors.black54,
                                  offset: Offset(0, 1.5),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      _buildMockAppIcon(
                        'Photos',
                        Colors.white,
                        Icons.photo_library,
                        iconColor: Colors.amber.shade700,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMockAppIcon(
    String label,
    Color bgColor,
    IconData icon, {
    Color iconColor = Colors.white,
  }) {
    final mockBoxSize = context.dp(40);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: mockBoxSize,
          height: mockBoxSize,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(context.dp(11)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: iconColor, size: context.dp(20)),
        ),
        SizedBox(height: context.dp(4)),
        Text(
          label,
          textScaler: context.clampedTextScaler(maxScale: 1.1),
          style: TextStyle(
            fontSize: context.sp(10),
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
