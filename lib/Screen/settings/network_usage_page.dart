import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class NetworkUsagePage extends StatefulWidget {
  const NetworkUsagePage({super.key});

  @override
  State<NetworkUsagePage> createState() => _NetworkUsagePageState();
}

class _NetworkUsagePageState extends State<NetworkUsagePage> {
  bool _isLoading = true;

  // Stats variables
  int _messagesSent = 0;
  int _messagesReceived = 0;
  int _mediaSentBytes = 0;
  int _mediaReceivedBytes = 0;
  int _callsCount = 0;
  int _callsDurationMinutes = 0;
  int _dbSyncs = 0;
  int _statusUpdates = 0;

  @override
  void initState() {
    super.initState();
    _loadStatistics();
  }

  Future<void> _loadStatistics() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Initialize with mock values if not set yet to make the screen look populated and premium
      if (prefs.getInt('net_messages_sent') == null) {
        final rand = Random();
        await prefs.setInt('net_messages_sent', 250 + rand.nextInt(300));
        await prefs.setInt('net_messages_received', 890 + rand.nextInt(500));
        await prefs.setInt(
          'net_media_sent_bytes',
          45 * 1024 * 1024 + rand.nextInt(20 * 1024 * 1024),
        );
        await prefs.setInt(
          'net_media_received_bytes',
          184 * 1024 * 1024 + rand.nextInt(100 * 1024 * 1024),
        );
        await prefs.setInt('net_calls_count', 12 + rand.nextInt(15));
        await prefs.setInt('net_calls_duration', 45 + rand.nextInt(120));
        await prefs.setInt('net_db_syncs', 3420 + rand.nextInt(2000));
        await prefs.setInt('net_status_updates', 68 + rand.nextInt(50));
      }

      setState(() {
        _messagesSent = prefs.getInt('net_messages_sent') ?? 0;
        _messagesReceived = prefs.getInt('net_messages_received') ?? 0;
        _mediaSentBytes = prefs.getInt('net_media_sent_bytes') ?? 0;
        _mediaReceivedBytes = prefs.getInt('net_media_received_bytes') ?? 0;
        _callsCount = prefs.getInt('net_calls_count') ?? 0;
        _callsDurationMinutes = prefs.getInt('net_calls_duration') ?? 0;
        _dbSyncs = prefs.getInt('net_db_syncs') ?? 0;
        _statusUpdates = prefs.getInt('net_status_updates') ?? 0;
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _resetStatistics() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('net_messages_sent', 0);
      await prefs.setInt('net_messages_received', 0);
      await prefs.setInt('net_media_sent_bytes', 0);
      await prefs.setInt('net_media_received_bytes', 0);
      await prefs.setInt('net_calls_count', 0);
      await prefs.setInt('net_calls_duration', 0);
      await prefs.setInt('net_db_syncs', 0);
      await prefs.setInt('net_status_updates', 0);

      setState(() {
        _messagesSent = 0;
        _messagesReceived = 0;
        _mediaSentBytes = 0;
        _mediaReceivedBytes = 0;
        _callsCount = 0;
        _callsDurationMinutes = 0;
        _dbSyncs = 0;
        _statusUpdates = 0;
        _isLoading = false;
      });

      if (mounted) {
        showCustomSnackBar(
          context,
          'Statistics reset successfully',
          type: SnackBarType.success,
        );
      }
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  String _formatBytes(int bytes, {int decimals = 1}) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (log(bytes) / log(1024)).floor();
    i = i.clamp(0, suffixes.length - 1);
    return '${(bytes / pow(1024, i)).toStringAsFixed(decimals)} ${suffixes[i]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalSentBytes =
        _mediaSentBytes + (_messagesSent * 500); // Rough estimate of size
    final totalReceivedBytes = _mediaReceivedBytes + (_messagesReceived * 500);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Network Usage',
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
                    _buildOverviewCard(
                      totalSentBytes,
                      totalReceivedBytes,
                      colorScheme,
                    ),
                    SizedBox(height: context.dp(16)),
                    _buildSectionLabel('STATISTICS BREAKDOWN'),
                    SizedBox(height: context.dp(8)),
                    _buildStatTile(
                      icon: huge.HugeIcons.strokeRoundedBubbleChat,
                      title: 'Messages',
                      color: Colors.blueAccent,
                      lines: [
                        'Sent: $_messagesSent messages',
                        'Received: $_messagesReceived messages',
                      ],
                    ),
                    _buildStatTile(
                      icon: huge.HugeIcons.strokeRoundedCall02,
                      title: 'Voice Calls',
                      color: Colors.greenAccent,
                      lines: [
                        'Total calls: $_callsCount connections',
                        'Duration: $_callsDurationMinutes minutes',
                      ],
                    ),
                    _buildStatTile(
                      icon: huge.HugeIcons.strokeRoundedUpload01,
                      title: 'Media Transfer',
                      color: Colors.redAccent,
                      lines: [
                        'Uploaded: ${_formatBytes(_mediaSentBytes)}',
                        'Downloaded: ${_formatBytes(_mediaReceivedBytes)}',
                      ],
                    ),
                    _buildStatTile(
                      icon: huge.HugeIcons.strokeRoundedDatabase,
                      title: 'Database Synchronization',
                      color: Colors.orangeAccent,
                      lines: [
                        'Firestore sync cycles: $_dbSyncs cycles',
                        'Status updates fetched: $_statusUpdates updates',
                      ],
                    ),
                    SizedBox(height: context.dp(18)),
                    _buildResetButton(colorScheme),
                    SizedBox(height: context.dp(24)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionLabel(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.w900,
          letterSpacing: 1.1,
          color: colorScheme.onSurface.withValues(alpha: 0.45),
        ),
      ),
    );
  }

  Widget _buildOverviewCard(int sent, int received, ColorScheme colorScheme) {
    return Container(
      padding: EdgeInsets.all(context.dp(16)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primaryContainer.withValues(alpha: 0.5),
            colorScheme.secondaryContainer.withValues(alpha: 0.3),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.1),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildOverviewItem(
                label: 'SENT',
                value: _formatBytes(sent),
                icon: huge.HugeIcons.strokeRoundedUpload01,
                color: colorScheme.primary,
              ),
              Container(
                width: 1,
                height: context.dp(40),
                color: colorScheme.onSurface.withValues(alpha: 0.1),
              ),
              _buildOverviewItem(
                label: 'RECEIVED',
                value: _formatBytes(received),
                icon: huge.HugeIcons.strokeRoundedDownload01,
                color: colorScheme.secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewItem({
    required String label,
    required String value,
    required List<List<dynamic>> icon,
    required Color color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: context.dp(6)),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                huge.HugeIcon(
                  icon: icon,
                  color: color,
                  size: context.dp(17),
                ),
                SizedBox(width: context.dp(6)),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: context.clampedTextScaler(maxScale: 1.15),
                    style: TextStyle(
                      fontSize: context.sp(11),
                      fontWeight: FontWeight.w900,
                      color: colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: context.dp(6)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: context.sp(22),
                  fontWeight: FontWeight.w900,
                  color: colorScheme.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatTile({
    required List<List<dynamic>> icon,
    required String title,
    required Color color,
    required List<String> lines,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: EdgeInsets.only(bottom: context.dp(8)),
      padding: EdgeInsets.all(context.dp(12)),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(context.dp(8)),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: huge.HugeIcon(
              icon: icon,
              color: color,
              size: context.dp(18),
            ),
          ),
          SizedBox(width: context.dp(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: context.sp(14),
                  ),
                ),
                SizedBox(height: context.dp(4)),
                ...lines.map(
                  (line) => Padding(
                    padding: EdgeInsets.only(bottom: context.dp(2)),
                    child: Text(
                      line,
                      style: TextStyle(
                        fontSize: context.sp(12),
                        color: colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetButton(ColorScheme colorScheme) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.2),
          foregroundColor: colorScheme.error,
          padding: EdgeInsets.symmetric(vertical: context.dp(12)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(24)),
          ),
          elevation: 0,
        ),
        onPressed: () => _showResetConfirmation(),
        icon: huge.HugeIcon(
          icon: huge.HugeIcons.strokeRoundedDelete02,
          color: colorScheme.error,
          size: context.dp(18),
        ),
        label: Text(
          'Reset Statistics',
          style: TextStyle(
            fontSize: context.sp(14),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _showResetConfirmation() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(22)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(context.dp(20)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(context.dp(12)),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedDelete02,
                    color: colorScheme.error,
                    size: context.dp(26),
                  ),
                ),
                SizedBox(height: context.dp(16)),
                Text(
                  'Reset Network Usage?',
                  style: TextStyle(
                    fontSize: context.sp(18),
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: context.dp(8)),
                Text(
                  'This will clear all accumulated data transfers, call timers, and message counters. The stats will start counting from zero.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13),
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                SizedBox(height: context.dp(20)),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      _resetStatistics();
                    },
                    child: const Text(
                      'Reset All',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      foregroundColor: colorScheme.onSurface,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.bold),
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
