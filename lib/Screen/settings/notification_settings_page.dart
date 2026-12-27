import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  bool _messageNotifications = true;
  bool _callNotifications = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _previewMessage = true;
  int _historyDuration = 0; // 0 means forever
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadNotificationPreferences();
  }

  Future<void> _loadNotificationPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _messageNotifications = prefs.getBool('notif_messages') ?? true;
        _callNotifications = prefs.getBool('notif_calls') ?? true;
        _soundEnabled = prefs.getBool('notif_sound') ?? true;
        _vibrationEnabled = prefs.getBool('notif_vibration') ?? true;
        _previewMessage = prefs.getBool('notif_preview') ?? true;
        _historyDuration = prefs.getInt('notif_history_duration') ?? 0;
      });
    } catch (e) {
      debugPrint('Error loading notification preferences: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updatePref(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _updateIntPref(String key, int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, value);
  }

  Future<void> _deleteOldNotifications(int days) async {
    if (days == 0) return; // 0 means forever
    
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;
    
    final threshold = DateTime.now().subtract(Duration(days: days));
    final thresholdTimestamp = Timestamp.fromDate(threshold);
    
    try {
      final notifsRef = FirebaseFirestore.instance
          .collection('notifications')
          .doc(currentUser.uid)
          .collection('userNotifications');
          
      final querySnapshot = await notifsRef
          .where('timestamp', isLessThan: thresholdTimestamp)
          .get();
          
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in querySnapshot.docs) {
        batch.delete(doc.reference);
      }
      
      if (querySnapshot.docs.isNotEmpty) {
        await batch.commit();
        debugPrint('Deleted ${querySnapshot.docs.length} old notifications');
      }
    } catch (e) {
      debugPrint('Error deleting old notifications: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: colorScheme.onSurface,
            size: 24,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Notifications',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(12),
                    vertical: context.dp(10),
                  ),
                  children: [
                    _buildSectionHeader('MESSAGES & CALLS'),
                    SizedBox(height: context.dp(6)),
                    _buildCardGroup([
                      _buildSwitchTile(
                        title: 'Message Notifications',
                        subtitle: 'Show alerts for incoming chat messages',
                        icon: huge.HugeIcons.strokeRoundedBubbleChat,
                        value: _messageNotifications,
                        onChanged: (val) {
                          setState(() => _messageNotifications = val);
                          _updatePref('notif_messages', val);
                        },
                      ),
                      Divider(height: 1, indent: context.dp(48)),
                      _buildSwitchTile(
                        title: 'Call Notifications',
                        subtitle:
                            'Show alerts for incoming voice & video calls',
                        icon: huge.HugeIcons.strokeRoundedCall02,
                        value: _callNotifications,
                        onChanged: (val) {
                          setState(() => _callNotifications = val);
                          _updatePref('notif_calls', val);
                        },
                      ),
                    ]),
                    SizedBox(height: context.dp(16)),
                    _buildSectionHeader('SOUND & ALERTS'),
                    SizedBox(height: context.dp(6)),
                    _buildCardGroup([
                      _buildSwitchTile(
                        title: 'In-App Sound',
                        subtitle: 'Play sounds for sent and received messages',
                        icon: huge.HugeIcons.strokeRoundedNotification01,
                        value: _soundEnabled,
                        onChanged: (val) {
                          setState(() => _soundEnabled = val);
                          _updatePref('notif_sound', val);
                        },
                      ),
                      Divider(height: 1, indent: context.dp(48)),
                      _buildSwitchTile(
                        title: 'Vibration',
                        subtitle:
                            'Vibrate on notifications and incoming calls',
                        icon: huge.HugeIcons.strokeRoundedSmartPhone01,
                        value: _vibrationEnabled,
                        onChanged: (val) {
                          setState(() => _vibrationEnabled = val);
                          _updatePref('notif_vibration', val);
                        },
                      ),
                      Divider(height: 1, indent: context.dp(48)),
                      _buildSwitchTile(
                        title: 'Message Preview',
                        subtitle:
                            'Show message content in push notification popups',
                        icon: huge.HugeIcons.strokeRoundedEye,
                        value: _previewMessage,
                        onChanged: (val) {
                          setState(() => _previewMessage = val);
                          _updatePref('notif_preview', val);
                        },
                      ),
                    ]),
                    SizedBox(height: context.dp(16)),
                    _buildSectionHeader('HISTORY & DATA'),
                    SizedBox(height: context.dp(6)),
                    _buildCardGroup([
                      _buildDurationTile(),
                    ]),
                    SizedBox(height: context.dp(20)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(2)),
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required List<List<dynamic>> icon,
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
      onTap: () => onChanged(!value),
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
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      trailing: CompactSwitch(
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildDurationTile() {
    final colorScheme = Theme.of(context).colorScheme;
    final durationText =
        _historyDuration == 0 ? 'Forever' : '$_historyDuration Days';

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
          icon: huge.HugeIcons.strokeRoundedClock01,
          size: context.dp(18),
          color: colorScheme.primary,
        ),
      ),
      title: Text(
        'Keep Notifications',
        style: TextStyle(
          fontSize: context.sp(14),
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        'Delete history older than selected duration',
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            durationText,
            textScaler: context.clampedTextScaler(maxScale: 1.15),
            style: TextStyle(
              fontSize: context.sp(12),
              color: colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(width: context.dp(4)),
          Icon(
            Icons.arrow_forward_ios,
            size: context.dp(12),
            color: colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ],
      ),
      onTap: () {
        _showDurationSelectionDialog();
      },
    );
  }

  void _showDurationSelectionDialog() {
    final options = [0, 30, 15, 10];
    final labels = ['Forever', '30 Days', '15 Days', '10 Days'];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return AlertDialog(
          backgroundColor: AppColors.modalSurface(isDark),
          insetPadding: EdgeInsets.symmetric(
            horizontal: context.dp(20),
            vertical: context.dp(24),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(20)),
            side: BorderSide(color: AppColors.modalBorder(isDark)),
          ),
          title: Text(
            'Keep Notifications For',
            style: TextStyle(
              fontSize: context.sp(17),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: ConstrainedBox(
            constraints: Responsive.dialogConstraints(context, maxWidth: 360),
            child: SingleChildScrollView(
              child: RadioGroup<int>(
                groupValue: _historyDuration,
                onChanged: (int? newValue) {
                  if (newValue != null) {
                    setState(() => _historyDuration = newValue);
                    _updateIntPref('notif_history_duration', newValue);
                    _deleteOldNotifications(newValue);
                    Navigator.pop(context);
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(options.length, (index) {
                    final val = options[index];
                    return RadioListTile<int>(
                      dense: true,
                      visualDensity: const VisualDensity(vertical: -1),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: context.dp(4),
                      ),
                      title: Text(
                        labels[index],
                        style: TextStyle(fontSize: context.sp(14)),
                      ),
                      value: val,
                      activeColor: colorScheme.primary,
                    );
                  }),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
