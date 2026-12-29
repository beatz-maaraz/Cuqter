import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/widgets/chat_message_text.dart';
import 'package:cuqter/modules/wallpaper.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';

class ChatSettingsPage extends StatefulWidget {
  const ChatSettingsPage({super.key});

  @override
  State<ChatSettingsPage> createState() => _ChatSettingsPageState();
}

class _ChatSettingsPageState extends State<ChatSettingsPage> {
  int _wallpaperIndex = 0;
  bool _alwaysShowSend = false;
  bool _saveToGallery = false;
  double _fontSize = 20.0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  String _getDensityLabel(double size) {
    if (size <= 14.5) return 'Small';
    if (size <= 18.5) return 'Medium';
    return 'Large';
  }

  Widget _buildDensityOption(String label, double size) {
    final colorScheme = Theme.of(context).colorScheme;
    bool isSelected = (_fontSize - size).abs() < 1.5;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _fontSize = size;
          });
          _savePreference('chat_font_size', size);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
            vertical: context.dp(10),
            horizontal: context.dp(4),
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.onSurface.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(context.dp(12)),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.onSurface.withValues(alpha: 0.1),
            ),
          ),
          child: Column(
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: context.sp(
                    label == 'Small'
                        ? 12
                        : label == 'Medium'
                        ? 14
                        : 16,
                  ),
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

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _wallpaperIndex = prefs.getInt('global_wallpaper_index') ?? 0;
        _alwaysShowSend = prefs.getBool('chat_always_show_send') ?? false;
        _saveToGallery = prefs.getBool('chat_save_to_gallery') ?? false;
        _fontSize = prefs.getDouble('chat_font_size') ?? 17.0;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _savePreference(String key, dynamic value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is int) {
      await prefs.setInt(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    }
  }

  void _clearAllHistories() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.modalSurface(isDark),
          insetPadding: EdgeInsets.symmetric(
            horizontal: context.dp(20),
            vertical: context.dp(24),
          ),
          title: Text(
            'Clear all chat histories?',
            style: TextStyle(
              fontSize: context.sp(17),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: ConstrainedBox(
            constraints: Responsive.dialogConstraints(context, maxWidth: 380),
            child: Text(
              'This will clear all local cached files and settings. Your messages on the server will not be deleted.',
              style: TextStyle(
                fontSize: context.sp(13),
                color: colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(20)),
            side: BorderSide(color: AppColors.modalBorder(isDark)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                showCustomSnackBar(context, 'Chat histories cleared');
              },
              child: Text(
                'Clear All',
                style: TextStyle(
                  color: colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Chat Settings',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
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
                    SizedBox(height: context.dp(6)),
                    _buildSectionLabel('DEFAULT CHAT WALLPAPER'),
                    SizedBox(height: context.dp(8)),
                    Container(
                      padding: EdgeInsets.all(context.dp(14)),
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        border: Border.all(
                          color: colorScheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Choose a default background for your conversations:',
                            style: TextStyle(
                              fontSize: context.sp(13),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          SizedBox(height: context.dp(12)),
                          SizedBox(
                            height: context.dp(48),
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: ChatWallpaper.defaultWallpapers.length,
                              itemBuilder: (context, index) {
                                final wp =
                                    ChatWallpaper.defaultWallpapers[index];
                                bool isSelected = _wallpaperIndex == index;
                                return GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _wallpaperIndex = index;
                                    });
                                    _savePreference(
                                      'global_wallpaper_index',
                                      index,
                                    );
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    width: context.dp(48),
                                    margin: EdgeInsets.only(
                                      right: context.dp(10),
                                    ),
                                    decoration: BoxDecoration(
                                      color: wp.type == WallpaperType.color
                                          ? (wp.color ??
                                                const Color(0xFF000000))
                                          : const Color(0xFF000000),
                                      image:
                                          (wp.type == WallpaperType.asset &&
                                              wp.path != null)
                                          ? DecorationImage(
                                              image: AssetImage(wp.path!),
                                              fit: wp.fit,
                                              onError: (e, s) {},
                                            )
                                          : null,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isSelected
                                            ? colorScheme.primary
                                            : colorScheme.onSurface.withValues(
                                                alpha: 0.1,
                                              ),
                                        width: isSelected ? 2.5 : 1,
                                      ),
                                      boxShadow: isSelected
                                          ? [
                                              BoxShadow(
                                                color: colorScheme.primary
                                                    .withValues(alpha: 0.2),
                                                blurRadius: 8,
                                                spreadRadius: 2,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: isSelected
                                        ? Icon(
                                            Icons.check_rounded,
                                            color: colorScheme.primary,
                                            size: context.dp(20),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: context.dp(18)),
                    _buildSectionLabel('TEXT DENSITY'),
                    SizedBox(height: context.dp(8)),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: Responsive.bubbleMaxWidth(
                            context,
                            MediaQuery.sizeOf(context).width.clamp(0.0, 680.0),
                          ),
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(8),
                            horizontal: context.dp(12),
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(context.dp(18)),
                              topRight: Radius.circular(context.dp(18)),
                              bottomLeft: Radius.circular(context.dp(18)),
                              bottomRight: Radius.circular(context.dp(4)),
                            ),
                          ),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: _fontSize,
                              end: _fontSize,
                            ),
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            builder: (context, animatedSize, child) {
                              return ChatMessageText(
                                text:
                                    'This is a preview of your chat message size.',
                                baseStyle: TextStyle(
                                  fontSize: context.sp(animatedSize),
                                  color: colorScheme.onPrimaryContainer,
                                ),
                                linkColor:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? Colors.blue[300]!
                                    : Colors.blue[800]!,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Now',
                                      style: TextStyle(
                                        fontSize: context.sp(10),
                                        color: colorScheme.onPrimaryContainer
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.only(
                                        left: context.dp(4),
                                      ),
                                      child: Icon(
                                        Icons.done_all,
                                        size: context.dp(13),
                                        color: Colors.blue,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(12)),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(14),
                        vertical: context.dp(12),
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        border: Border.all(
                          color: colorScheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Chat Text Density',
                                style: TextStyle(
                                  fontSize: context.sp(14),
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                _getDensityLabel(_fontSize),
                                style: TextStyle(
                                  fontSize: context.sp(13),
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: context.dp(10)),
                          Row(
                            children: [
                              _buildDensityOption('Small', 14.0),
                              SizedBox(width: context.dp(6)),
                              _buildDensityOption('Medium', 17.0),
                              SizedBox(width: context.dp(6)),
                              _buildDensityOption('Large', 20.0),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: context.dp(18)),
                    _buildSectionLabel('PREFERENCES'),
                    SizedBox(height: context.dp(8)),
                    Material(
                      color: colorScheme.onSurface.withValues(alpha: 0.04),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        side: BorderSide(
                          color: colorScheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          _buildSwitchTile(
                            icon: huge.HugeIcons.strokeRoundedSent,
                            title: 'Show Send Button',
                            subtitle: 'Always show the send button in chats',
                            value: _alwaysShowSend,
                            onChanged: (val) {
                              setState(() => _alwaysShowSend = val);
                              _savePreference('chat_always_show_send', val);
                            },
                          ),
                          Divider(height: 1, indent: context.dp(48)),
                          _buildSwitchTile(
                            icon: huge.HugeIcons.strokeRoundedDownload01,
                            title: 'Save to Gallery',
                            subtitle:
                                'Automatically save media files to your storage',
                            value: _saveToGallery,
                            onChanged: (val) {
                              setState(() => _saveToGallery = val);
                              _savePreference('chat_save_to_gallery', val);
                            },
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: context.dp(18)),
                    _buildSectionLabel('DANGER ZONE'),
                    SizedBox(height: context.dp(8)),
                    Material(
                      color: colorScheme.onSurface.withValues(alpha: 0.04),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        side: BorderSide(
                          color: colorScheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -1),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(2),
                        ),
                        onTap: _clearAllHistories,
                        leading: Container(
                          padding: EdgeInsets.all(context.dp(7)),
                          decoration: BoxDecoration(
                            color: colorScheme.error.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedDelete02,
                            size: context.dp(18),
                            color: colorScheme.error,
                          ),
                        ),
                        title: Text(
                          'Clear Chat Histories',
                          style: TextStyle(
                            fontSize: context.sp(14),
                            fontWeight: FontWeight.w600,
                            color: colorScheme.error,
                          ),
                        ),
                        subtitle: Text(
                          'Clear all conversation logs on this device',
                          style: TextStyle(
                            fontSize: context.sp(12),
                            color: colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                        trailing: Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: context.dp(14),
                          color: colorScheme.error.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(24)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(2),
      ),
      leading: Container(
        padding: EdgeInsets.all(context.dp(7)),
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: huge.HugeIcon(
          icon: icon,
          size: context.dp(18),
          color: colorScheme.primary,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(14),
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
      onTap: () => onChanged(!value),
      trailing: CompactSwitch(value: value, onChanged: onChanged),
    );
  }
}
