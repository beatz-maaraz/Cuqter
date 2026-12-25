import 'dart:io';

import 'package:cuqter/Screen/settings/network_usage_page.dart';
import 'package:cuqter/Screen/settings/storage_category_files_page.dart';
import 'package:cuqter/services/local_storage_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CategoryMeta {
  final StorageCategoryType type;
  final String title;
  final String legendLabel;
  final List<List<dynamic>> icon;

  const _CategoryMeta({
    required this.type,
    required this.title,
    required this.legendLabel,
    required this.icon,
  });
}

class _CleanupSuggestion {
  final String title;
  final String subtitle;
  final int reclaimableBytes;
  final List<List<dynamic>> icon;
  final VoidCallback onTap;
  final String? quickActionLabel;
  final VoidCallback? onQuickAction;

  const _CleanupSuggestion({
    required this.title,
    required this.subtitle,
    required this.reclaimableBytes,
    required this.icon,
    required this.onTap,
    this.quickActionLabel,
    this.onQuickAction,
  });
}

class StorageSettingsPage extends StatefulWidget {
  const StorageSettingsPage({super.key});

  @override
  State<StorageSettingsPage> createState() => _StorageSettingsPageState();
}

class _StorageSettingsPageState extends State<StorageSettingsPage> {
  static const int _largeFileThresholdBytes = 5 * 1024 * 1024;
  static const int _oldFileThresholdDays = 30;
  static const int _cacheSuggestionThresholdBytes = 5 * 1024 * 1024;

  static const List<_CategoryMeta> _categories = [
    _CategoryMeta(
      type: StorageCategoryType.photos,
      title: 'Photos',
      legendLabel: 'Photos',
      icon: huge.HugeIcons.strokeRoundedImage01,
    ),
    _CategoryMeta(
      type: StorageCategoryType.videos,
      title: 'Videos',
      legendLabel: 'Videos',
      icon: huge.HugeIcons.strokeRoundedVideo01,
    ),
    _CategoryMeta(
      type: StorageCategoryType.audio,
      title: 'Voice & Audio',
      legendLabel: 'Audio',
      icon: huge.HugeIcons.strokeRoundedMic01,
    ),
    _CategoryMeta(
      type: StorageCategoryType.documents,
      title: 'Documents & Files',
      legendLabel: 'Docs',
      icon: huge.HugeIcons.strokeRoundedDocumentCode,
    ),
    _CategoryMeta(
      type: StorageCategoryType.cache,
      title: 'Cached Data',
      legendLabel: 'Cache',
      icon: huge.HugeIcons.strokeRoundedDatabase,
    ),
  ];

  Map<StorageCategoryType, StorageScanBucket> _buckets = const {};
  int _totalSize = 0;
  int _totalFileCount = 0;
  int _ramImageCacheBytes = 0;
  int _ramImageCacheCount = 0;
  DateTime? _lastScannedAt;

  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _useLessData = false;
  bool _autoDownloadMedia = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _calculateStorageSizes();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _useLessData = prefs.getBool('storage_use_less_data') ?? false;
        _autoDownloadMedia =
            prefs.getBool('storage_auto_download_media') ?? true;
      });
    } catch (e) {
      debugPrint('Error loading preferences: $e');
    }
  }

  Future<void> _savePreference(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (e) {
      debugPrint('Error saving preference: $e');
    }
  }

  Future<String?> _safeTempPath() async {
    if (kIsWeb) return null;
    try {
      final dir = await getTemporaryDirectory();
      return dir.path;
    } catch (e) {
      debugPrint('Error resolving temporary directory: $e');
      return null;
    }
  }

  Future<void> _calculateStorageSizes({bool showLoader = true}) async {
    if (showLoader) {
      setState(() => _isLoading = true);
    } else {
      setState(() => _isRefreshing = true);
    }

    try {
      final paths = await Future.wait<String?>([
        LocalStorageService.getLocalFolderPath('image'),
        LocalStorageService.getLocalFolderPath('video'),
        LocalStorageService.getLocalFolderPath('audio'),
        LocalStorageService.getLocalFolderPath('document'),
        _safeTempPath(),
      ]);

      final targets = [
        StorageScanTarget(category: StorageCategoryType.photos, path: paths[0]),
        StorageScanTarget(category: StorageCategoryType.videos, path: paths[1]),
        StorageScanTarget(category: StorageCategoryType.audio, path: paths[2]),
        StorageScanTarget(
          category: StorageCategoryType.documents,
          path: paths[3],
        ),
        StorageScanTarget(category: StorageCategoryType.cache, path: paths[4]),
      ];

      final scanned = await scanAllStorageBuckets(targets);
      final imageCache = PaintingBinding.instance.imageCache;

      int totalSize = 0;
      int totalFiles = 0;
      for (final bucket in scanned.values) {
        totalSize += bucket.size;
        totalFiles += bucket.count;
      }

      if (!mounted) return;
      setState(() {
        _buckets = scanned;
        _totalSize = totalSize;
        _totalFileCount = totalFiles;
        _ramImageCacheBytes = imageCache.currentSizeBytes;
        _ramImageCacheCount = imageCache.currentSize;
        _lastScannedAt = DateTime.now();
        _isLoading = false;
        _isRefreshing = false;
      });
    } catch (e) {
      debugPrint('Error calculating storage sizes: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  StorageScanBucket _bucketFor(StorageCategoryType type) =>
      _buckets[type] ?? StorageScanBucket.empty;

  List<StorageFileItem> get _allMediaFiles {
    return [
      ..._bucketFor(StorageCategoryType.photos).files,
      ..._bucketFor(StorageCategoryType.videos).files,
      ..._bucketFor(StorageCategoryType.audio).files,
      ..._bucketFor(StorageCategoryType.documents).files,
    ];
  }

  Future<void> _pushSmoothPage(Widget page, {bool refreshOnMutate = false}) async {
    final result = await Navigator.of(context).push<bool>(
      PageRouteBuilder<bool>(
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.05, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );

    if (refreshOnMutate && result == true && mounted) {
      await _calculateStorageSizes(showLoader: false);
    }
  }

  void _openCategoryPage(_CategoryMeta meta) {
    final bucket = _bucketFor(meta.type);
    _pushSmoothPage(
      StorageCategoryFilesPage(
        title: meta.title,
        subtitle: '${bucket.count} files • ${formatStorageBytes(bucket.size)}',
        category: meta.type,
        initialFiles: bucket.files,
        totalAppBytes: _totalSize,
        folderPath: bucket.folderPath,
        icon: meta.icon,
      ),
      refreshOnMutate: true,
    );
  }

  List<_CleanupSuggestion> _buildSuggestions() {
    final suggestions = <_CleanupSuggestion>[];
    final mediaFiles = _allMediaFiles;
    final now = DateTime.now();

    final largeFiles =
        mediaFiles
            .where((file) => file.size >= _largeFileThresholdBytes)
            .toList()
          ..sort((a, b) => b.size.compareTo(a.size));

    if (largeFiles.isNotEmpty) {
      final largeBytes = largeFiles.fold<int>(0, (sum, f) => sum + f.size);
      suggestions.add(
        _CleanupSuggestion(
          title: 'Review large files',
          subtitle:
              '${largeFiles.length} ${largeFiles.length == 1 ? 'file' : 'files'} over 5 MB using ${formatStorageBytes(largeBytes)}',
          reclaimableBytes: largeBytes,
          icon: huge.HugeIcons.strokeRoundedHardDrive,
          onTap: () => _pushSmoothPage(
            StorageCategoryFilesPage(
              title: 'Large Files (> 5 MB)',
              subtitle:
                  '${largeFiles.length} files • ${formatStorageBytes(largeBytes)}',
              category: StorageCategoryType.largeFiles,
              initialFiles: largeFiles,
              totalAppBytes: _totalSize,
              icon: huge.HugeIcons.strokeRoundedHardDrive,
            ),
            refreshOnMutate: true,
          ),
        ),
      );
    }

    final oldFiles =
        mediaFiles
            .where(
              (file) =>
                  now.difference(file.modifiedAt).inDays >=
                  _oldFileThresholdDays,
            )
            .toList()
          ..sort((a, b) => b.size.compareTo(a.size));

    if (oldFiles.isNotEmpty) {
      final oldBytes = oldFiles.fold<int>(0, (sum, f) => sum + f.size);
      suggestions.add(
        _CleanupSuggestion(
          title: 'Clean older media (30d+)',
          subtitle:
              '${oldFiles.length} older ${oldFiles.length == 1 ? 'file' : 'files'} taking ${formatStorageBytes(oldBytes)}',
          reclaimableBytes: oldBytes,
          icon: huge.HugeIcons.strokeRoundedClock01,
          onTap: () => _pushSmoothPage(
            StorageCategoryFilesPage(
              title: 'Older Media (30d+)',
              subtitle:
                  '${oldFiles.length} files • ${formatStorageBytes(oldBytes)}',
              category: StorageCategoryType.oldFiles,
              initialFiles: oldFiles,
              totalAppBytes: _totalSize,
              icon: huge.HugeIcons.strokeRoundedClock01,
            ),
            refreshOnMutate: true,
          ),
        ),
      );
    }

    final cacheBucket = _bucketFor(StorageCategoryType.cache);
    if (cacheBucket.size >= _cacheSuggestionThresholdBytes) {
      suggestions.add(
        _CleanupSuggestion(
          title: 'Clear temporary cache bloat',
          subtitle:
              '${cacheBucket.count} temp files • ${formatStorageBytes(cacheBucket.size)} safe to remove',
          reclaimableBytes: cacheBucket.size,
          icon: huge.HugeIcons.strokeRoundedClean,
          onTap: () => _openCategoryPage(_categories.last),
          quickActionLabel: 'Clear',
          onQuickAction: _clearCache,
        ),
      );
    }

    // Highlight the heaviest media category when it dominates downloaded space.
    final mediaMetaTypes = _categories.take(4).toList();
    _CategoryMeta? topMeta;
    StorageScanBucket topBucket = StorageScanBucket.empty;
    int totalMediaBytes = 0;

    for (final meta in mediaMetaTypes) {
      final bucket = _bucketFor(meta.type);
      totalMediaBytes += bucket.size;
      if (bucket.size > topBucket.size) {
        topBucket = bucket;
        topMeta = meta;
      }
    }

    if (topMeta != null &&
        totalMediaBytes > 0 &&
        topBucket.size > 0 &&
        (topBucket.size / totalMediaBytes) >= 0.45) {
      final share = ((topBucket.size / totalMediaBytes) * 100).round();
      suggestions.add(
        _CleanupSuggestion(
          title: 'Inspect ${topMeta.title.toLowerCase()}',
          subtitle:
              '$share% of downloaded media (${formatStorageBytes(topBucket.size)} across ${topBucket.count} files)',
          reclaimableBytes: topBucket.size,
          icon: topMeta.icon,
          onTap: () => _openCategoryPage(topMeta!),
        ),
      );
    }

    return suggestions;
  }

  List<Color> _segmentColors(bool isDark) {
    if (isDark) {
      return const [
        Color(0xFFFAFAFA),
        Color(0xFFD4D4D8),
        Color(0xFFA1A1AA),
        Color(0xFF71717A),
        Color(0xFF3F3F46),
      ];
    }
    return const [
      Color(0xFF18181B),
      Color(0xFF3F3F46),
      Color(0xFF71717A),
      Color(0xFFA1A1AA),
      Color(0xFFD4D4D8),
    ];
  }

  Future<void> _clearRamImageCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (!mounted) return;
    setState(() {
      _ramImageCacheBytes = PaintingBinding.instance.imageCache.currentSizeBytes;
      _ramImageCacheCount = PaintingBinding.instance.imageCache.currentSize;
    });
    showCustomSnackBar(
      context,
      'In-memory image cache trimmed',
      type: SnackBarType.success,
    );
  }

  Future<void> _clearCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        final entities = tempDir.listSync(recursive: false);
        for (final entity in entities) {
          try {
            if (entity is File) {
              await entity.delete();
            } else if (entity is Directory) {
              await entity.delete(recursive: true);
            }
          } catch (e) {
            debugPrint('Failed to delete cache entity: $e');
          }
        }
      }

      if (mounted) {
        showCustomSnackBar(
          context,
          'Temporary cache cleared successfully',
          type: SnackBarType.success,
        );
      }
    } catch (e) {
      debugPrint('Error clearing cache: $e');
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to clear cache: $e',
          type: SnackBarType.error,
        );
      }
    }

    await _calculateStorageSizes(showLoader: false);
  }

  Future<void> _clearLocalDownloads() async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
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
                  'Delete downloaded media?',
                  style: TextStyle(
                    fontSize: context.sp(18),
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain(isDark),
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: context.dp(8)),
                Text(
                  'This will permanently delete all downloaded files (photos, videos, audio, and documents) saved by Cuqter on your device. You can download them again from chats at any time.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13),
                    height: 1.38,
                    color: AppColors.textMuted(isDark),
                  ),
                ),
                SizedBox(height: context.dp(18)),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.error,
                      foregroundColor: colorScheme.onError,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text(
                      'Delete All',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.elevatedSurface(isDark),
                      foregroundColor: AppColors.textMain(isDark),
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext, false),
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

    if (confirm == true) {
      try {
        final paths = await Future.wait<String?>([
          LocalStorageService.getLocalFolderPath('image'),
          LocalStorageService.getLocalFolderPath('video'),
          LocalStorageService.getLocalFolderPath('audio'),
          LocalStorageService.getLocalFolderPath('document'),
        ]);

        for (final path in paths) {
          if (path != null) {
            final dir = Directory(path);
            if (await dir.exists()) {
              await for (final file in dir.list(
                recursive: true,
                followLinks: false,
              )) {
                if (file is File) {
                  try {
                    await file.delete();
                  } catch (e) {
                    debugPrint('Error deleting download file: $e');
                  }
                }
              }
            }
          }
        }

        if (mounted) {
          showCustomSnackBar(
            context,
            'All local downloaded media deleted',
            type: SnackBarType.info,
          );
        }
      } catch (e) {
        debugPrint('Error deleting local downloaded media: $e');
      }

      await _calculateStorageSizes(showLoader: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final segmentColors = _segmentColors(isDark);
    final suggestions = _buildSuggestions();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(
          'Storage & Data',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: textMain,
          ),
        ),
        centerTitle: true,
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: textMain),
        actions: [
          if (!_isLoading)
            IconButton(
              tooltip: 'Rescan storage',
              onPressed: _isRefreshing
                  ? null
                  : () => _calculateStorageSizes(showLoader: false),
              icon: _isRefreshing
                  ? SizedBox(
                      width: context.dp(16),
                      height: context.dp(16),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: textMain,
                      ),
                    )
                  : Icon(
                      Icons.refresh_rounded,
                      size: context.dp(20),
                      color: textMain,
                    ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: textMain))
          : RefreshIndicator(
              color: textMain,
              backgroundColor: AppColors.modalSurface(isDark),
              onRefresh: () => _calculateStorageSizes(showLoader: false),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(12),
                      vertical: context.dp(8),
                    ),
                    children: [
                      SizedBox(height: context.dp(4)),
                      _buildUsageCard(
                        isDark: isDark,
                        textMain: textMain,
                        textMuted: textMuted,
                        segmentColors: segmentColors,
                      ),
                      SizedBox(height: context.dp(16)),
                      _buildSectionLabel('CLEANUP SUGGESTIONS', textMuted),
                      SizedBox(height: context.dp(6)),
                      _buildSuggestionsSection(
                        suggestions: suggestions,
                        isDark: isDark,
                        textMain: textMain,
                        textMuted: textMuted,
                      ),
                      SizedBox(height: context.dp(16)),
                      _buildSectionLabel('FILES BY TYPE', textMuted),
                      SizedBox(height: context.dp(6)),
                      _buildGroupedSection(
                        isDark: isDark,
                        children: [
                          for (int i = 0; i < _categories.length; i++)
                            _buildStorageBreakdownTile(
                              meta: _categories[i],
                              bucket: _bucketFor(_categories[i].type),
                              swatchColor: segmentColors[i],
                              isDark: isDark,
                              textMain: textMain,
                              textMuted: textMuted,
                              showDivider: i != _categories.length - 1,
                            ),
                        ],
                      ),
                      SizedBox(height: context.dp(16)),
                      _buildSectionLabel('NETWORK & DATA CONTROLS', textMuted),
                      SizedBox(height: context.dp(6)),
                      _buildGroupedSection(
                        isDark: isDark,
                        children: [
                          _buildSwitchTile(
                            icon: huge.HugeIcons.strokeRoundedDownload02,
                            title: 'Auto-Download Media',
                            subtitle:
                                'Automatically save incoming media to local storage',
                            value: _autoDownloadMedia,
                            isDark: isDark,
                            textMain: textMain,
                            textMuted: textMuted,
                            onChanged: (val) {
                              setState(() => _autoDownloadMedia = val);
                              _savePreference(
                                'storage_auto_download_media',
                                val,
                              );
                            },
                          ),
                          _buildSwitchTile(
                            icon: huge.HugeIcons.strokeRoundedDatabase,
                            title: 'Use Less Data',
                            subtitle:
                                'Optimize media upload quality for poor connections',
                            value: _useLessData,
                            isDark: isDark,
                            textMain: textMain,
                            textMuted: textMuted,
                            onChanged: (val) {
                              setState(() => _useLessData = val);
                              _savePreference('storage_use_less_data', val);
                            },
                          ),
                          _buildActionTile(
                            icon: huge.HugeIcons.strokeRoundedUpload01,
                            title: 'Network Usage Statistics',
                            subtitle:
                                'Inspect sent & received bytes across messages and calls',
                            onTap: () => _pushSmoothPage(
                              const NetworkUsagePage(),
                            ),
                            isDark: isDark,
                            textColor: textMain,
                            textMuted: textMuted,
                            showChevron: true,
                            showDivider: false,
                          ),
                        ],
                      ),
                      SizedBox(height: context.dp(16)),
                      _buildSectionLabel('MANAGEMENT ACTIONS', textMuted),
                      SizedBox(height: context.dp(6)),
                      _buildGroupedSection(
                        isDark: isDark,
                        children: [
                          _buildActionTile(
                            icon: huge.HugeIcons.strokeRoundedImage01,
                            title: 'Trim In-Memory Image Cache',
                            subtitle:
                                'Currently ${_formatRamCacheSummary()} in RAM without removing saved files',
                            onTap: _clearRamImageCache,
                            isDark: isDark,
                            textColor: textMain,
                            textMuted: textMuted,
                          ),
                          _buildActionTile(
                            icon: huge.HugeIcons.strokeRoundedClean,
                            title: 'Clear Temporary Cache',
                            subtitle:
                                'Free ${formatStorageBytes(_bucketFor(StorageCategoryType.cache).size)} without deleting downloads',
                            onTap: _clearCache,
                            isDark: isDark,
                            textColor: textMain,
                            textMuted: textMuted,
                          ),
                          _buildActionTile(
                            icon: huge.HugeIcons.strokeRoundedDelete02,
                            title: 'Delete All Downloaded Media',
                            subtitle:
                                'Permanently remove saved photos, videos, audio, and docs',
                            onTap: _clearLocalDownloads,
                            isDark: isDark,
                            textColor: colorScheme.error,
                            textMuted: textMuted,
                            showDivider: false,
                          ),
                        ],
                      ),
                      SizedBox(height: context.dp(24)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  String _formatRamCacheSummary() {
    if (_ramImageCacheBytes <= 0 && _ramImageCacheCount <= 0) {
      return '0 B cached';
    }
    return '${formatStorageBytes(_ramImageCacheBytes)} ($_ramImageCacheCount images)';
  }

  Widget _buildSectionLabel(String label, Color textMuted) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          color: textMuted,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  Widget _buildGroupedSection({
    required bool isDark,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: AppColors.dividerColor(isDark)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.dp(17)),
        child: Column(children: children),
      ),
    );
  }

  Widget _buildUsageCard({
    required bool isDark,
    required Color textMain,
    required Color textMuted,
    required List<Color> segmentColors,
  }) {
    final scannedLabel = _lastScannedAt == null
        ? 'Scanning...'
        : 'Updated ${DateFormat('HH:mm').format(_lastScannedAt!)}';

    return Container(
      padding: EdgeInsets.all(context.dp(16)),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(color: AppColors.dividerColor(isDark)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(9),
                  vertical: context.dp(4),
                ),
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurface(isDark),
                  borderRadius: BorderRadius.circular(context.dp(20)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedHardDrive,
                      color: textMain,
                      size: context.dp(14),
                    ),
                    SizedBox(width: context.dp(5)),
                    Text(
                      '$_totalFileCount ${_totalFileCount == 1 ? 'file' : 'files'}',
                      style: TextStyle(
                        fontSize: context.sp(11),
                        fontWeight: FontWeight.w600,
                        color: textMain,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                scannedLabel,
                style: TextStyle(fontSize: context.sp(11), color: textMuted),
              ),
            ],
          ),
          SizedBox(height: context.dp(12)),
          Text(
            'Total App Storage Used',
            style: TextStyle(
              fontSize: context.sp(13),
              fontWeight: FontWeight.w600,
              color: textMuted,
            ),
          ),
          SizedBox(height: context.dp(4)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatStorageBytes(_totalSize),
              style: TextStyle(
                fontSize: context.sp(30),
                fontWeight: FontWeight.w900,
                color: textMain,
                letterSpacing: -0.9,
              ),
            ),
          ),
          SizedBox(height: context.dp(4)),
          Text(
            'Tap any category below to browse, sort, preview, or delete files.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: context.sp(11), color: textMuted),
          ),
          _buildSegmentBar(
            isDark: isDark,
            textMuted: textMuted,
            segmentColors: segmentColors,
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentBar({
    required bool isDark,
    required Color textMuted,
    required List<Color> segmentColors,
  }) {
    if (_totalSize <= 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: context.dp(14)),
        ClipRRect(
          borderRadius: BorderRadius.circular(context.dp(8)),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 700),
            curve: Curves.fastOutSlowIn,
            builder: (context, val, child) {
              return FractionallySizedBox(
                widthFactor: val,
                alignment: Alignment.centerLeft,
                child: child,
              );
            },
            child: Container(
              height: context.dp(9),
              width: double.infinity,
              color: AppColors.elevatedSurface(isDark),
              child: Row(
                children: [
                  for (int i = 0; i < _categories.length; i++)
                    _buildBarSegment(
                      _bucketFor(_categories[i].type).size / _totalSize,
                      segmentColors[i],
                    ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: context.dp(10)),
        Wrap(
          spacing: context.dp(10),
          runSpacing: context.dp(6),
          alignment: WrapAlignment.center,
          children: [
            for (int i = 0; i < _categories.length; i++)
              _buildLegendItem(
                label: _categories[i].legendLabel,
                size: _bucketFor(_categories[i].type).size,
                color: segmentColors[i],
                textMuted: textMuted,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildBarSegment(double ratio, Color color) {
    if (ratio <= 0) return const SizedBox.shrink();
    return Expanded(
      flex: (ratio * 1000).round().clamp(1, 1000),
      child: Container(color: color),
    );
  }

  Widget _buildLegendItem({
    required String label,
    required int size,
    required Color color,
    required Color textMuted,
  }) {
    if (size <= 0) return const SizedBox.shrink();
    final percentage = _totalSize > 0
        ? (size / _totalSize * 100).toStringAsFixed(1)
        : '0';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: context.dp(7),
          height: context.dp(7),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: context.dp(5)),
        Text(
          '$label ($percentage%)',
          textScaler: context.clampedTextScaler(maxScale: 1.15),
          style: TextStyle(
            fontSize: context.sp(11),
            fontWeight: FontWeight.w600,
            color: textMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestionsSection({
    required List<_CleanupSuggestion> suggestions,
    required bool isDark,
    required Color textMain,
    required Color textMuted,
  }) {
    if (suggestions.isEmpty) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(12),
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard(isDark),
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(color: AppColors.dividerColor(isDark)),
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(context.dp(7)),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurface(isDark),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_rounded,
                size: context.dp(16),
                color: textMain,
              ),
            ),
            SizedBox(width: context.dp(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Storage is already optimized',
                    style: TextStyle(
                      fontSize: context.sp(13),
                      fontWeight: FontWeight.bold,
                      color: textMain,
                    ),
                  ),
                  Text(
                    'No large files, stale media, or cache bloat detected.',
                    style: TextStyle(
                      fontSize: context.sp(11),
                      color: textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return _buildGroupedSection(
      isDark: isDark,
      children: [
        for (int i = 0; i < suggestions.length; i++)
          _buildSuggestionTile(
            suggestion: suggestions[i],
            isDark: isDark,
            textMain: textMain,
            textMuted: textMuted,
            showDivider: i != suggestions.length - 1,
          ),
      ],
    );
  }

  Widget _buildSuggestionTile({
    required _CleanupSuggestion suggestion,
    required bool isDark,
    required Color textMain,
    required Color textMuted,
    required bool showDivider,
  }) {
    final pillFg = isDark ? AppColors.darkBackground : AppColors.lightBackground;

    return Container(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
            )
          : null,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(4),
        ),
        onTap: suggestion.onTap,
        leading: Container(
          padding: EdgeInsets.all(context.dp(8)),
          decoration: BoxDecoration(
            color: AppColors.elevatedSurface(isDark),
            shape: BoxShape.circle,
          ),
          child: huge.HugeIcon(
            icon: suggestion.icon,
            color: textMain,
            size: context.dp(17),
          ),
        ),
        title: Text(
          suggestion.title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: context.sp(13),
            color: textMain,
          ),
        ),
        subtitle: Text(
          suggestion.subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: context.sp(11), color: textMuted),
        ),
        trailing: suggestion.quickActionLabel != null
            ? TextButton(
                onPressed: suggestion.onQuickAction,
                style: TextButton.styleFrom(
                  backgroundColor: textMain,
                  foregroundColor: pillFg,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(11),
                    vertical: context.dp(5),
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(context.dp(18)),
                  ),
                ),
                child: Text(
                  suggestion.quickActionLabel!,
                  style: TextStyle(
                    fontSize: context.sp(11),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatStorageBytes(suggestion.reclaimableBytes),
                    style: TextStyle(
                      fontSize: context.sp(12),
                      fontWeight: FontWeight.w700,
                      color: textMain,
                    ),
                  ),
                  SizedBox(width: context.dp(4)),
                  huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedArrowRight01,
                    size: context.dp(15),
                    color: textMuted,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildStorageBreakdownTile({
    required _CategoryMeta meta,
    required StorageScanBucket bucket,
    required Color swatchColor,
    required bool isDark,
    required Color textMain,
    required Color textMuted,
    required bool showDivider,
  }) {
    final subtitleText = bucket.count == 0
        ? 'No files stored'
        : '${bucket.count} ${bucket.count == 1 ? 'file' : 'files'} • Largest ${formatStorageBytes(bucket.largestFileSize)}';

    return Container(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
            )
          : null,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(3),
        ),
        onTap: () => _openCategoryPage(meta),
        leading: Container(
          padding: EdgeInsets.all(context.dp(8)),
          decoration: BoxDecoration(
            color: swatchColor.withValues(alpha: isDark ? 0.16 : 0.10),
            shape: BoxShape.circle,
            border: Border.all(
              color: swatchColor.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: huge.HugeIcon(
            icon: meta.icon,
            color: textMain,
            size: context.dp(17),
          ),
        ),
        title: Text(
          meta.title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: context.sp(13),
            color: textMain,
          ),
        ),
        subtitle: Text(
          subtitleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: context.sp(11), color: textMuted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatStorageBytes(bucket.size),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: textMain,
                fontSize: context.sp(13),
              ),
            ),
            SizedBox(width: context.dp(5)),
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedArrowRight01,
              size: context.dp(15),
              color: textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required bool value,
    required bool isDark,
    required Color textMain,
    required Color textMuted,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.dividerColor(isDark)),
        ),
      ),
      child: SwitchListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(2),
        ),
        secondary: Container(
          padding: EdgeInsets.all(context.dp(7)),
          decoration: BoxDecoration(
            color: AppColors.elevatedSurface(isDark),
            shape: BoxShape.circle,
          ),
          child: huge.HugeIcon(
            icon: icon,
            color: textMain,
            size: context.dp(18),
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: context.sp(13),
            color: textMain,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: context.sp(11), color: textMuted),
        ),
        value: value,
        onChanged: onChanged,
        activeThumbColor: isDark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
        activeTrackColor: textMain,
        inactiveThumbColor: textMuted,
        inactiveTrackColor: AppColors.elevatedSurface(isDark),
      ),
    );
  }

  Widget _buildActionTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDark,
    required Color textColor,
    required Color textMuted,
    bool showChevron = false,
    bool showDivider = true,
  }) {
    return Container(
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
            )
          : null,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(3),
        ),
        leading: Container(
          padding: EdgeInsets.all(context.dp(7)),
          decoration: BoxDecoration(
            color: textColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: huge.HugeIcon(
            icon: icon,
            color: textColor,
            size: context.dp(18),
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: context.sp(13),
            color: textColor,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: context.sp(11), color: textMuted),
        ),
        trailing: showChevron
            ? huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedArrowRight01,
                size: context.dp(15),
                color: textMuted,
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}
