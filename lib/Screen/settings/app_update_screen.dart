import 'dart:async';
import 'dart:io';

import 'package:cuqter/data/app_release_history.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

enum _UpdatePhase { idle, downloading, downloaded, error }

/// Dedicated full-screen monochrome in-app update screen driven by
/// Firebase Remote Config ([UpdateInfo]).
///
/// - When [info.forceUpdate] is `true`, blocks back navigation/dismissal.
/// - Downloads the APK into app-private storage under `Cuqter/UpdateApp`.
/// - Streams live download progress and replaces it with an **Install** button
///   once complete, launching the system package installer via [OpenFilex].
/// - When [info.forceUpdate] is `false`, offers **Download Later** alongside
///   the primary action button.
class AppUpdateScreen extends StatefulWidget {
  final UpdateInfo info;

  static bool _isShowing = false;

  const AppUpdateScreen({super.key, required this.info});

  /// Pushes the dedicated update screen once (preventing duplicate routes).
  static Future<void> show(BuildContext context, UpdateInfo info) async {
    if (_isShowing || !context.mounted) return;
    _isShowing = true;

    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        PageRouteBuilder<void>(
          opaque: true,
          fullscreenDialog: true,
          pageBuilder: (_, _, _) => AppUpdateScreen(info: info),
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          transitionsBuilder: (_, animation, _, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
              child: child,
            );
          },
        ),
      );
    } finally {
      _isShowing = false;
    }
  }

  /// Parses raw Remote Config `release_notes` into a clean ordered list
  /// using the shared emoji-aware [parseWhatsNewNotes] parser.
  static List<ParsedReleaseNoteItem> parseReleaseNotes(String raw) {
    return parseWhatsNewNotes(raw);
  }

  @override
  State<AppUpdateScreen> createState() => _AppUpdateScreenState();
}

class _AppUpdateScreenState extends State<AppUpdateScreen> {
  _UpdatePhase _phase = _UpdatePhase.idle;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _downloadedFilePath;
  String? _errorMessage;

  http.Client? _httpClient;
  StreamSubscription<List<int>>? _downloadSub;
  IOSink? _fileSink;
  late final List<ParsedReleaseNoteItem> _notes;

  @override
  void initState() {
    super.initState();
    _notes = AppUpdateScreen.parseReleaseNotes(widget.info.releaseNotes);
    _checkExistingDownloadedApk();
  }

  @override
  void dispose() {
    _cancelActiveStream();
    super.dispose();
  }

  Future<void> _cancelActiveStream() async {
    await _downloadSub?.cancel();
    _downloadSub = null;
    try {
      await _fileSink?.close();
    } catch (_) {}
    _fileSink = null;
    _httpClient?.close();
    _httpClient = null;
  }

  String get _safeApkFileName {
    final cleaned = widget.info.latestVersion.replaceAll(
      RegExp(r'[^a-zA-Z0-9._-]'),
      '_',
    );
    return 'cuqter_update_$cleaned.apk';
  }

  /// Resolves the app-private `Cuqter/UpdateApp` directory.
  Future<Directory> _getUpdateDirectory() async {
    final baseDir = await getApplicationSupportDirectory();
    final updateDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}Cuqter${Platform.pathSeparator}UpdateApp',
    );
    if (!await updateDir.exists()) {
      await updateDir.create(recursive: true);
    }
    return updateDir;
  }

  /// Checks if the target APK was already downloaded into `Cuqter/UpdateApp`.
  Future<void> _checkExistingDownloadedApk() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final dir = await _getUpdateDirectory();
      final apkFile = File(
        '${dir.path}${Platform.pathSeparator}$_safeApkFileName',
      );
      if (await apkFile.exists() && await apkFile.length() > 0 && mounted) {
        setState(() {
          _downloadedFilePath = apkFile.path;
          _progress = 1.0;
          _phase = _UpdatePhase.downloaded;
        });
      }
    } catch (_) {}
  }

  Uri? _normalizedDownloadUri() {
    String url = widget.info.downloadUrl.trim();
    if (url.isEmpty) return null;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return Uri.tryParse(url);
  }

  Future<void> _startDownload() async {
    final uri = _normalizedDownloadUri();
    if (uri == null) {
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Update link is invalid. Please try again later.';
      });
      return;
    }

    // On non-Android platforms (web/iOS/desktop), open the download URL directly.
    if (kIsWeb || !Platform.isAndroid) {
      await _openExternalFallback(uri);
      return;
    }

    await _cancelActiveStream();
    if (!mounted) return;
    setState(() {
      _phase = _UpdatePhase.downloading;
      _progress = 0.0;
      _receivedBytes = 0;
      _totalBytes = 0;
      _errorMessage = null;
      _downloadedFilePath = null;
    });

    File? targetFile;
    try {
      final updateDir = await _getUpdateDirectory();
      // Remove older cached APKs inside Cuqter/UpdateApp to save storage.
      try {
        await for (final entity in updateDir.list()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
            await entity.delete();
          }
        }
      } catch (_) {}

      targetFile = File(
        '${updateDir.path}${Platform.pathSeparator}$_safeApkFileName',
      );
      final client = http.Client();
      _httpClient = client;

      final request = http.Request('GET', uri);
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 25));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Server returned status ${response.statusCode}');
      }

      final total = response.contentLength ?? 0;
      final sink = targetFile.openWrite();
      _fileSink = sink;
      int received = 0;

      if (mounted) {
        setState(() => _totalBytes = total);
      }

      final completer = Completer<void>();
      _downloadSub = response.stream.listen(
        (chunk) {
          sink.add(chunk);
          received += chunk.length;
          if (!mounted) return;
          final double nextProgress = total > 0
              ? (received / total).clamp(0.0, 1.0)
              : 0.0;
          setState(() {
            _receivedBytes = received;
            _progress = nextProgress;
          });
        },
        onError: (Object error) {
          if (!completer.isCompleted) completer.completeError(error);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );

      await completer.future;
      await sink.flush();
      await sink.close();
      _fileSink = null;
      client.close();
      _httpClient = null;
      _downloadSub = null;

      if (!await targetFile.exists() || await targetFile.length() == 0) {
        throw const FileSystemException('Downloaded file is empty');
      }

      if (!mounted) return;
      setState(() {
        _downloadedFilePath = targetFile!.path;
        _progress = 1.0;
        _phase = _UpdatePhase.downloaded;
      });
    } catch (e) {
      debugPrint('[AppUpdateScreen] Download failed: $e');
      await _cancelActiveStream();
      if (targetFile != null && await targetFile.exists()) {
        try {
          await targetFile.delete();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.error;
        _errorMessage = 'Download failed. Check your connection and try again.';
      });
    }
  }

  Future<void> _installApk() async {
    final path = _downloadedFilePath;
    if (path == null || path.isEmpty) {
      await _startDownload();
      return;
    }

    try {
      final result = await OpenFilex.open(
        path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done && mounted) {
        showCustomSnackBar(
          context,
          'Unable to open installer. Allow "Install unknown apps" for Cuqter and try again.',
          type: SnackBarType.error,
          duration: const Duration(seconds: 4),
        );
      }
    } catch (e) {
      debugPrint('[AppUpdateScreen] Install error: $e');
      if (mounted) {
        showCustomSnackBar(
          context,
          'Could not start the installer. Please try again.',
          type: SnackBarType.error,
        );
      }
    }
  }

  Future<void> _openExternalFallback(Uri uri) async {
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
    if (!launched && mounted) {
      showCustomSnackBar(
        context,
        'Could not open update link.',
        type: SnackBarType.error,
      );
    }
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final info = widget.info;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return PopScope(
      canPop: !info.forceUpdate && _phase != _UpdatePhase.downloading,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  context.dp(20),
                  context.dp(20),
                  context.dp(20),
                  context.dp(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header
                    Column(
                      children: [
                        Container(
                          width: context.dp(60),
                          height: context.dp(60),
                          decoration: BoxDecoration(
                            color: fg,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.45 : 0.14,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Center(
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedDownload04,
                              color: inverseFg,
                              size: context.dp(26),
                              strokeWidth: 2.0,
                            ),
                          ),
                        ),
                        SizedBox(height: context.dp(16)),
                        if (info.forceUpdate) ...[
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: context.dp(10),
                              vertical: context.dp(4),
                            ),
                            decoration: BoxDecoration(
                              color: fg.withValues(alpha: isDark ? 0.12 : 0.08),
                              borderRadius: BorderRadius.circular(
                                context.dp(20),
                              ),
                              border: Border.all(color: divider),
                            ),
                            child: Text(
                              'REQUIRED UPDATE',
                              style: TextStyle(
                                fontSize: context.sp(10),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: fg,
                              ),
                            ),
                          ),
                          SizedBox(height: context.dp(10)),
                        ],
                        Text(
                          info.forceUpdate
                              ? 'Update Required'
                              : 'Update Available',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: context.sp(22),
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: fg,
                          ),
                        ),
                        SizedBox(height: context.dp(6)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(12),
                            vertical: context.dp(5),
                          ),
                          decoration: BoxDecoration(
                            color: elevatedBg,
                            borderRadius: BorderRadius.circular(context.dp(20)),
                            border: Border.all(color: divider),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'v${info.currentVersion}  →  v${info.latestVersion}',
                              maxLines: 1,
                              textScaler: context.clampedTextScaler(
                                maxScale: 1.2,
                              ),
                              style: TextStyle(
                                fontSize: context.sp(12.5),
                                fontWeight: FontWeight.w700,
                                color: fg,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: context.dp(22)),

                    // What's New ordered list card
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(context.dp(18)),
                          border: Border.all(color: divider),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                context.dp(16),
                                context.dp(14),
                                context.dp(16),
                                context.dp(10),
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
                            Divider(height: 1, color: divider),
                            Expanded(
                              child: ListView.separated(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(16),
                                  vertical: context.dp(12),
                                ),
                                itemCount: _notes.length,
                                separatorBuilder: (_, _) =>
                                    SizedBox(height: context.dp(10)),
                                itemBuilder: (context, index) {
                                  final note = _notes[index];
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: context.dp(24),
                                        height: context.dp(24),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: elevatedBg,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: divider),
                                        ),
                                        child: Text(
                                          note.emoji ?? '${index + 1}',
                                          style: TextStyle(
                                            fontSize: context.sp(
                                              note.emoji != null ? 12.5 : 11,
                                            ),
                                            fontWeight: FontWeight.w700,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: context.dp(10)),
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            top: context.dp(2),
                                          ),
                                          child: Text(
                                            note.text,
                                            style: TextStyle(
                                              fontSize: context.sp(13.5),
                                              height: 1.4,
                                              color: fg.withValues(alpha: 0.9),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: context.dp(18)),

                    // Live download progress or error status
                    if (_phase == _UpdatePhase.downloading) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Downloading update...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(12.5),
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                          SizedBox(width: context.dp(8)),
                          Flexible(
                            child: Text(
                              _totalBytes > 0
                                  ? '${(_progress * 100).round()}% (${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)})'
                                  : _formatMb(_receivedBytes),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: context.sp(11.5),
                                fontWeight: FontWeight.w600,
                                color: muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: context.dp(8)),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(context.dp(8)),
                        child: LinearProgressIndicator(
                          minHeight: context.dp(7),
                          value: _totalBytes > 0 ? _progress : null,
                          backgroundColor: elevatedBg,
                          valueColor: AlwaysStoppedAnimation<Color>(fg),
                        ),
                      ),
                      SizedBox(height: context.dp(6)),
                      Text(
                        'Saving securely to Cuqter/UpdateApp',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(11),
                          color: muted,
                        ),
                      ),
                    ] else if (_phase == _UpdatePhase.error &&
                        _errorMessage != null) ...[
                      Container(
                        padding: EdgeInsets.all(context.dp(12)),
                        margin: EdgeInsets.only(bottom: context.dp(12)),
                        decoration: BoxDecoration(
                          color: AppColors.errorFailed.withValues(
                            alpha: isDark ? 0.14 : 0.08,
                          ),
                          borderRadius: BorderRadius.circular(context.dp(12)),
                          border: Border.all(
                            color: AppColors.errorFailed.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: context.dp(18),
                              color: AppColors.errorFailed,
                            ),
                            SizedBox(width: context.dp(8)),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: context.sp(12.5),
                                  color: AppColors.errorFailed,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Primary & optional secondary actions
                    if (_phase == _UpdatePhase.downloaded) ...[
                      SizedBox(
                        height: context.dp(46),
                        child: FilledButton.icon(
                          onPressed: _installApk,
                          style: FilledButton.styleFrom(
                            backgroundColor: fg,
                            foregroundColor: inverseFg,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                            ),
                          ),
                          icon: Icon(
                            Icons.install_mobile_rounded,
                            size: context.dp(18),
                          ),
                          label: Text(
                            'Install',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(14.5),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (!info.forceUpdate) ...[
                        SizedBox(height: context.dp(8)),
                        SizedBox(
                          height: context.dp(42),
                          child: TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: TextButton.styleFrom(
                              foregroundColor: muted,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  context.dp(14),
                                ),
                              ),
                            ),
                            child: Text(
                              'Download Later',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(14),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ] else if (_phase != _UpdatePhase.downloading) ...[
                      SizedBox(
                        height: context.dp(46),
                        child: FilledButton.icon(
                          onPressed: _startDownload,
                          style: FilledButton.styleFrom(
                            backgroundColor: fg,
                            foregroundColor: inverseFg,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                            ),
                          ),
                          icon: Icon(
                            _phase == _UpdatePhase.error
                                ? Icons.refresh_rounded
                                : Icons.download_rounded,
                            size: context.dp(18),
                          ),
                          label: Text(
                            _phase == _UpdatePhase.error
                                ? 'Retry Download'
                                : 'Install Now',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(14.5),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (!info.forceUpdate) ...[
                        SizedBox(height: context.dp(8)),
                        SizedBox(
                          height: context.dp(42),
                          child: TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: TextButton.styleFrom(
                              foregroundColor: muted,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  context.dp(14),
                                ),
                              ),
                            ),
                            child: Text(
                              'Download Later',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(14),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
