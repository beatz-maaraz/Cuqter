import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:cuqter/Screen/media/full_screen_video_page.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

/// Storage category types used across the breakdown and suggestion screens.
enum StorageCategoryType {
  photos,
  videos,
  audio,
  documents,
  cache,
  largeFiles,
  oldFiles,
}

/// Immutable file entry produced by the background storage scanner.
class StorageFileItem {
  final String path;
  final String name;
  final int size;
  final DateTime modifiedAt;
  final StorageCategoryType category;

  const StorageFileItem({
    required this.path,
    required this.name,
    required this.size,
    required this.modifiedAt,
    required this.category,
  });

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  bool get isImage {
    if (category == StorageCategoryType.photos) return true;
    const imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic'};
    return imageExts.contains(extension);
  }

  bool get isVideo {
    if (category == StorageCategoryType.videos) return true;
    const videoExts = {'mp4', 'mov', 'mkv', 'webm', 'avi', 'm4v'};
    return videoExts.contains(extension);
  }

  bool get isAudio {
    if (category == StorageCategoryType.audio) return true;
    const audioExts = {'m4a', 'mp3', 'aac', 'wav', 'ogg', 'opus', 'flac'};
    return audioExts.contains(extension);
  }
}

/// Aggregated statistics and file entries for one scanned folder.
class StorageScanBucket {
  final int size;
  final int count;
  final int largestFileSize;
  final String? folderPath;
  final List<StorageFileItem> files;

  const StorageScanBucket({
    required this.size,
    required this.count,
    this.largestFileSize = 0,
    this.folderPath,
    this.files = const [],
  });

  static const empty = StorageScanBucket(size: 0, count: 0);
}

/// Input specification for a directory scan task.
class StorageScanTarget {
  final StorageCategoryType category;
  final String? path;

  const StorageScanTarget({required this.category, required this.path});
}

/// Formats raw byte counts into human-readable units.
String formatStorageBytes(int bytes, {int decimals = 1}) {
  if (bytes <= 0) return '0 B';
  const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
  final i = ((math.log(bytes) / math.log(1024)).floor()).clamp(
    0,
    suffixes.length - 1,
  );
  final value = bytes / math.pow(1024, i);
  return '${value.toStringAsFixed(i == 0 ? 0 : decimals)} ${suffixes[i]}';
}

/// Formats a file modification timestamp into a concise relative or calendar label.
String formatStorageAge(DateTime modifiedAt) {
  final diff = DateTime.now().difference(modifiedAt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  return DateFormat('dd MMM yyyy').format(modifiedAt);
}

/// Scans all requested folders off the main UI isolate so large media folders
/// never drop frames during calculation.
Future<Map<StorageCategoryType, StorageScanBucket>> scanAllStorageBuckets(
  List<StorageScanTarget> targets,
) async {
  if (kIsWeb) {
    return {for (final target in targets) target.category: StorageScanBucket.empty};
  }

  final rawTargets = targets
      .map((t) => (categoryIndex: t.category.index, path: t.path))
      .toList(growable: false);

  final rawResults = await Isolate.run(() {
    final results =
        <
          int,
          ({
            int size,
            int count,
            int largest,
            String? path,
            List<({String path, String name, int size, int modifiedMs})> files,
          })
        >{};

    for (final target in rawTargets) {
      final path = target.path;
      if (path == null || path.isEmpty) {
        results[target.categoryIndex] = (
          size: 0,
          count: 0,
          largest: 0,
          path: path,
          files: const [],
        );
        continue;
      }

      int totalSize = 0;
      int fileCount = 0;
      int largest = 0;
      final collected =
          <({String path, String name, int size, int modifiedMs})>[];

      try {
        final dir = Directory(path);
        if (dir.existsSync()) {
          for (final entity in dir.listSync(
            recursive: true,
            followLinks: false,
          )) {
            if (entity is File) {
              try {
                final stat = entity.statSync();
                final size = stat.size;
                totalSize += size;
                fileCount++;
                if (size > largest) largest = size;

                final filePath = entity.path;
                final sepIdx = math.max(
                  filePath.lastIndexOf('/'),
                  filePath.lastIndexOf('\\'),
                );
                final name = sepIdx >= 0 && sepIdx < filePath.length - 1
                    ? filePath.substring(sepIdx + 1)
                    : filePath;

                collected.add((
                  path: filePath,
                  name: name,
                  size: size,
                  modifiedMs: stat.modified.millisecondsSinceEpoch,
                ));
              } catch (_) {
                // Skip unreadable or transient files.
              }
            }
          }
        }
      } catch (_) {
        // Skip inaccessible directories.
      }

      collected.sort((a, b) => b.size.compareTo(a.size));

      results[target.categoryIndex] = (
        size: totalSize,
        count: fileCount,
        largest: largest,
        path: path,
        files: collected,
      );
    }

    return results;
  });

  final buckets = <StorageCategoryType, StorageScanBucket>{};
  for (final target in targets) {
    final category = target.category;
    final raw = rawResults[category.index];
    if (raw == null) {
      buckets[category] = StorageScanBucket.empty;
      continue;
    }

    buckets[category] = StorageScanBucket(
      size: raw.size,
      count: raw.count,
      largestFileSize: raw.largest,
      folderPath: raw.path,
      files: raw.files
          .map(
            (f) => StorageFileItem(
              path: f.path,
              name: f.name,
              size: f.size,
              modifiedAt: DateTime.fromMillisecondsSinceEpoch(f.modifiedMs),
              category: category,
            ),
          )
          .toList(growable: false),
    );
  }
  return buckets;
}

enum _FileSortOrder { largest, newest, oldest, name }

enum _FileQuickFilter { all, large, older }

/// Dedicated page for inspecting, previewing, sorting, and deleting locally
/// stored or cached files of a specific type or cleanup suggestion.
class StorageCategoryFilesPage extends StatefulWidget {
  final String title;
  final String subtitle;
  final StorageCategoryType category;
  final List<StorageFileItem> initialFiles;
  final int totalAppBytes;
  final String? folderPath;
  final List<List<dynamic>> icon;

  const StorageCategoryFilesPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.initialFiles,
    required this.totalAppBytes,
    required this.icon,
    this.folderPath,
  });

  @override
  State<StorageCategoryFilesPage> createState() =>
      _StorageCategoryFilesPageState();
}

class _StorageCategoryFilesPageState extends State<StorageCategoryFilesPage> {
  static const int _largeThresholdBytes = 5 * 1024 * 1024;
  static const int _oldThresholdDays = 30;

  late List<StorageFileItem> _allFiles;
  List<StorageFileItem> _visibleFiles = const [];
  final Set<String> _selectedPaths = <String>{};

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _FileSortOrder _sortOrder = _FileSortOrder.largest;
  _FileQuickFilter _quickFilter = _FileQuickFilter.all;
  bool _isGridView = false;
  bool _isDeleting = false;
  bool _hasMutated = false;

  @override
  void initState() {
    super.initState();
    _allFiles = List<StorageFileItem>.from(widget.initialFiles);
    _isGridView = widget.category == StorageCategoryType.photos;
    _rebuildVisibleFiles();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isSelecting => _selectedPaths.isNotEmpty;

  int get _totalCategoryBytes =>
      _allFiles.fold<int>(0, (sum, item) => sum + item.size);

  int get _selectedBytes {
    if (_selectedPaths.isEmpty) return 0;
    int total = 0;
    for (final file in _allFiles) {
      if (_selectedPaths.contains(file.path)) {
        total += file.size;
      }
    }
    return total;
  }

  void _rebuildVisibleFiles() {
    final now = DateTime.now();
    final query = _searchQuery.trim().toLowerCase();

    final filtered = _allFiles.where((item) {
      if (query.isNotEmpty && !item.name.toLowerCase().contains(query)) {
        return false;
      }
      switch (_quickFilter) {
        case _FileQuickFilter.all:
          return true;
        case _FileQuickFilter.large:
          return item.size >= _largeThresholdBytes;
        case _FileQuickFilter.older:
          return now.difference(item.modifiedAt).inDays >= _oldThresholdDays;
      }
    }).toList();

    switch (_sortOrder) {
      case _FileSortOrder.largest:
        filtered.sort((a, b) => b.size.compareTo(a.size));
      case _FileSortOrder.newest:
        filtered.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
      case _FileSortOrder.oldest:
        filtered.sort((a, b) => a.modifiedAt.compareTo(b.modifiedAt));
      case _FileSortOrder.name:
        filtered.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    }

    _visibleFiles = filtered;
  }

  Future<void> _deleteItems(
    List<StorageFileItem> targets, {
    required String dialogTitle,
    required String dialogMessage,
  }) async {
    if (targets.isEmpty || _isDeleting) return;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => AlertDialog(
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
          dialogTitle,
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            child: Text(
              dialogMessage,
              style: TextStyle(
                fontSize: context.sp(13),
                height: 1.38,
                color: AppColors.textMuted(isDark),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted(isDark)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);

    final deletedPaths = <String>{};
    int freedBytes = 0;

    for (final item in targets) {
      try {
        final file = File(item.path);
        if (await file.exists()) {
          await file.delete();
        }
        deletedPaths.add(item.path);
        freedBytes += item.size;
      } catch (e) {
        debugPrint('Error deleting ${item.path}: $e');
      }
    }

    if (!mounted) return;

    setState(() {
      _allFiles.removeWhere((item) => deletedPaths.contains(item.path));
      _selectedPaths.removeAll(deletedPaths);
      _isDeleting = false;
      if (deletedPaths.isNotEmpty) {
        _hasMutated = true;
      }
      _rebuildVisibleFiles();
    });

    if (deletedPaths.isNotEmpty) {
      showCustomSnackBar(
        context,
        'Freed ${formatStorageBytes(freedBytes)} (${deletedPaths.length} ${deletedPaths.length == 1 ? 'file' : 'files'})',
        type: SnackBarType.success,
      );
    } else {
      showCustomSnackBar(
        context,
        'Could not delete the selected files',
        type: SnackBarType.error,
      );
    }
  }

  Future<void> _openOrPreviewFile(StorageFileItem item) async {
    if (_isSelecting) {
      _toggleSelection(item.path);
      return;
    }

    if (item.isImage) {
      _showImagePreviewDialog(item);
      return;
    }

    if (item.isVideo) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FullScreenVideoPage(videoUrl: '', localFilePath: item.path),
        ),
      );
      return;
    }

    try {
      final result = await OpenFilex.open(item.path);
      if (result.type != ResultType.done && mounted) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(item.path)], text: item.name),
        );
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Unable to open file: $e',
          type: SnackBarType.error,
        );
      }
    }
  }

  void _showImagePreviewDialog(StorageFileItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(16),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(
            context,
            maxWidth: 460,
            maxHeightFraction: 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.dp(14),
                  context.dp(12),
                  context.dp(8),
                  context.dp(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(14),
                              fontWeight: FontWeight.bold,
                              color: AppColors.textMain(isDark),
                            ),
                          ),
                          SizedBox(height: context.dp(2)),
                          Text(
                            '${formatStorageBytes(item.size)} • ${formatStorageAge(item.modifiedAt)}',
                            style: TextStyle(
                              fontSize: context.sp(11),
                              color: AppColors.textMuted(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: Icon(
                        Icons.close,
                        size: context.dp(20),
                        color: AppColors.textMuted(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(context.dp(12)),
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 4.0,
                    child: Image.file(
                      File(item.path),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Padding(
                        padding: EdgeInsets.all(context.dp(32)),
                        child: Icon(
                          Icons.broken_image_outlined,
                          size: context.dp(40),
                          color: AppColors.textMuted(isDark),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(context.dp(12)),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          SharePlus.instance.share(
                            ShareParams(
                              files: [XFile(item.path)],
                              text: item.name,
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textMain(isDark),
                          side: BorderSide(color: AppColors.dividerColor(isDark)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(context.dp(12)),
                          ),
                        ),
                        icon: Icon(Icons.share_outlined, size: context.dp(16)),
                        label: const Text('Share'),
                      ),
                    ),
                    SizedBox(width: context.dp(10)),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          _deleteItems(
                            [item],
                            dialogTitle: 'Delete file?',
                            dialogMessage:
                                'Remove "${item.name}" (${formatStorageBytes(item.size)}) from this device?',
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.error,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onError,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(context.dp(12)),
                          ),
                        ),
                        icon: Icon(Icons.delete_outline, size: context.dp(16)),
                        label: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelection(String path) {
    setState(() {
      if (_selectedPaths.contains(path)) {
        _selectedPaths.remove(path);
      } else {
        _selectedPaths.add(path);
      }
    });
  }

  void _selectAllVisible() {
    setState(() {
      if (_selectedPaths.length == _visibleFiles.length &&
          _visibleFiles.isNotEmpty) {
        _selectedPaths.clear();
      } else {
        _selectedPaths
          ..clear()
          ..addAll(_visibleFiles.map((f) => f.path));
      }
    });
  }

  List<List<dynamic>> _iconForItem(StorageFileItem item) {
    if (item.isImage) return huge.HugeIcons.strokeRoundedImage01;
    if (item.isVideo) return huge.HugeIcons.strokeRoundedVideo01;
    if (item.isAudio) return huge.HugeIcons.strokeRoundedMic01;
    if (item.category == StorageCategoryType.cache) {
      return huge.HugeIcons.strokeRoundedDatabase;
    }
    return huge.HugeIcons.strokeRoundedDocumentCode;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final dividerColor = AppColors.dividerColor(isDark);

    final sharePercent = widget.totalAppBytes > 0
        ? ((_totalCategoryBytes / widget.totalAppBytes) * 100).clamp(0.0, 100.0)
        : 0.0;
    final largestSize = _allFiles.isEmpty
        ? 0
        : _allFiles.map((f) => f.size).reduce(math.max);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _hasMutated);
        }
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              _isSelecting ? Icons.close : Icons.arrow_back_ios_new_rounded,
              size: context.dp(19),
              color: textMain,
            ),
            onPressed: () {
              if (_isSelecting) {
                setState(() => _selectedPaths.clear());
              } else {
                Navigator.pop(context, _hasMutated);
              }
            },
          ),
          title: Text(
            _isSelecting
                ? '${_selectedPaths.length} selected'
                : widget.title,
            style: TextStyle(
              fontSize: context.sp(17),
              fontWeight: FontWeight.bold,
              color: textMain,
            ),
          ),
          actions: [
            if (_allFiles.isNotEmpty) ...[
              if (_isSelecting)
                IconButton(
                  tooltip: 'Select all',
                  onPressed: _selectAllVisible,
                  icon: Icon(
                    _selectedPaths.length == _visibleFiles.length
                        ? Icons.deselect_outlined
                        : Icons.select_all_rounded,
                    size: context.dp(20),
                    color: textMain,
                  ),
                )
              else ...[
                IconButton(
                  tooltip: _isGridView ? 'List view' : 'Grid view',
                  onPressed: () => setState(() => _isGridView = !_isGridView),
                  icon: Icon(
                    _isGridView
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                    size: context.dp(20),
                    color: textMain,
                  ),
                ),
                IconButton(
                  tooltip: 'Select files',
                  onPressed: _visibleFiles.isEmpty
                      ? null
                      : () => _toggleSelection(_visibleFiles.first.path),
                  icon: Icon(
                    Icons.checklist_rounded,
                    size: context.dp(20),
                    color: textMain,
                  ),
                ),
              ],
            ],
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                _buildSummaryHeader(
                  cardBg: cardBg,
                  textMain: textMain,
                  textMuted: textMuted,
                  dividerColor: dividerColor,
                  sharePercent: sharePercent,
                  largestSize: largestSize,
                  isDark: isDark,
                ),
                _buildControlsBar(
                  cardBg: cardBg,
                  textMain: textMain,
                  textMuted: textMuted,
                  dividerColor: dividerColor,
                  isDark: isDark,
                ),
                Expanded(
                  child: _visibleFiles.isEmpty
                      ? _buildEmptyState(textMain: textMain, textMuted: textMuted)
                      : _isGridView
                      ? _buildFilesGrid(
                          cardBg: cardBg,
                          textMain: textMain,
                          textMuted: textMuted,
                          dividerColor: dividerColor,
                          isDark: isDark,
                        )
                      : _buildFilesList(
                          cardBg: cardBg,
                          textMain: textMain,
                          textMuted: textMuted,
                          dividerColor: dividerColor,
                          isDark: isDark,
                        ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: _isSelecting
            ? _buildSelectionBottomBar(
                isDark: isDark,
                cardBg: cardBg,
                textMain: textMain,
                textMuted: textMuted,
                dividerColor: dividerColor,
              )
            : null,
      ),
    );
  }

  Widget _buildSummaryHeader({
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
    required double sharePercent,
    required int largestSize,
    required bool isDark,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        context.dp(4),
        context.dp(12),
        context.dp(8),
      ),
      child: Container(
        padding: EdgeInsets.all(context.dp(12)),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(color: dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(context.dp(8)),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    shape: BoxShape.circle,
                  ),
                  child: huge.HugeIcon(
                    icon: widget.icon,
                    color: textMain,
                    size: context.dp(18),
                  ),
                ),
                SizedBox(width: context.dp(10)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatStorageBytes(_totalCategoryBytes),
                        style: TextStyle(
                          fontSize: context.sp(18),
                          fontWeight: FontWeight.w800,
                          color: textMain,
                        ),
                      ),
                      Text(
                        '${_allFiles.length} ${_allFiles.length == 1 ? 'file' : 'files'} • ${sharePercent.toStringAsFixed(1)}% of app storage${largestSize > 0 ? ' • Max ${formatStorageBytes(largestSize)}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(11),
                          color: textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_allFiles.isNotEmpty)
                  TextButton(
                    onPressed: _isDeleting
                        ? null
                        : () => _deleteItems(
                            List<StorageFileItem>.from(_allFiles),
                            dialogTitle: 'Clear ${widget.title}?',
                            dialogMessage:
                                'Delete all ${_allFiles.length} files (${formatStorageBytes(_totalCategoryBytes)}) in ${widget.title} from this device?',
                          ),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(10),
                        vertical: context.dp(6),
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Clear All',
                      style: TextStyle(
                        fontSize: context.sp(12),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.folderPath != null && widget.folderPath!.isNotEmpty) ...[
              SizedBox(height: context.dp(8)),
              InkWell(
                borderRadius: BorderRadius.circular(context.dp(8)),
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: widget.folderPath!),
                  );
                  if (mounted) {
                    showCustomSnackBar(
                      context,
                      'Folder path copied',
                      type: SnackBarType.info,
                    );
                  }
                },
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: context.dp(2)),
                  child: Row(
                    children: [
                      Icon(
                        Icons.folder_outlined,
                        size: context.dp(13),
                        color: textMuted,
                      ),
                      SizedBox(width: context.dp(6)),
                      Expanded(
                        child: Text(
                          widget.folderPath!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.sp(10.5),
                            color: textMuted,
                          ),
                        ),
                      ),
                      SizedBox(width: context.dp(6)),
                      Icon(
                        Icons.copy_rounded,
                        size: context.dp(12),
                        color: textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildControlsBar({
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
    required bool isDark,
  }) {
    final activeBg = textMain;
    final activeFg = isDark ? AppColors.darkBackground : AppColors.lightBackground;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        0,
        context.dp(12),
        context.dp(8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: context.dp(38),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) {
                      setState(() {
                        _searchQuery = value;
                        _rebuildVisibleFiles();
                      });
                    },
                    style: TextStyle(fontSize: context.sp(13), color: textMain),
                    decoration: InputDecoration(
                      hintText: 'Filter files by name...',
                      hintStyle: TextStyle(
                        fontSize: context.sp(12.5),
                        color: textMuted,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: context.dp(17),
                        color: textMuted,
                      ),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _rebuildVisibleFiles();
                                });
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                size: context.dp(16),
                                color: textMuted,
                              ),
                            ),
                      filled: true,
                      fillColor: cardBg,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        vertical: context.dp(8),
                        horizontal: context.dp(10),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(context.dp(12)),
                        borderSide: BorderSide(color: dividerColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(context.dp(12)),
                        borderSide: BorderSide(color: textMain),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: context.dp(8)),
              PopupMenuButton<_FileSortOrder>(
                color: AppColors.modalSurface(isDark),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(context.dp(14)),
                  side: BorderSide(color: AppColors.modalBorder(isDark)),
                ),
                initialValue: _sortOrder,
                onSelected: (order) {
                  setState(() {
                    _sortOrder = order;
                    _rebuildVisibleFiles();
                  });
                },
                itemBuilder: (_) => [
                  _buildSortMenuItem(_FileSortOrder.largest, 'Largest first', textMain),
                  _buildSortMenuItem(_FileSortOrder.newest, 'Newest first', textMain),
                  _buildSortMenuItem(_FileSortOrder.oldest, 'Oldest first', textMain),
                  _buildSortMenuItem(_FileSortOrder.name, 'Name (A-Z)', textMain),
                ],
                child: Container(
                  height: context.dp(38),
                  padding: EdgeInsets.symmetric(horizontal: context.dp(10)),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(context.dp(12)),
                    border: Border.all(color: dividerColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sort_rounded, size: context.dp(16), color: textMain),
                      SizedBox(width: context.dp(4)),
                      Text(
                        _sortLabel(_sortOrder),
                        style: TextStyle(
                          fontSize: context.sp(12),
                          fontWeight: FontWeight.w600,
                          color: textMain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: context.dp(8)),
          SizedBox(
            height: context.dp(30),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildFilterChip(
                  label: 'All (${_allFiles.length})',
                  selected: _quickFilter == _FileQuickFilter.all,
                  activeBg: activeBg,
                  activeFg: activeFg,
                  cardBg: cardBg,
                  textMain: textMain,
                  dividerColor: dividerColor,
                  onTap: () => setState(() {
                    _quickFilter = _FileQuickFilter.all;
                    _rebuildVisibleFiles();
                  }),
                ),
                SizedBox(width: context.dp(6)),
                _buildFilterChip(
                  label: 'Large (> 5 MB)',
                  selected: _quickFilter == _FileQuickFilter.large,
                  activeBg: activeBg,
                  activeFg: activeFg,
                  cardBg: cardBg,
                  textMain: textMain,
                  dividerColor: dividerColor,
                  onTap: () => setState(() {
                    _quickFilter = _FileQuickFilter.large;
                    _rebuildVisibleFiles();
                  }),
                ),
                SizedBox(width: context.dp(6)),
                _buildFilterChip(
                  label: 'Older (30d+)',
                  selected: _quickFilter == _FileQuickFilter.older,
                  activeBg: activeBg,
                  activeFg: activeFg,
                  cardBg: cardBg,
                  textMain: textMain,
                  dividerColor: dividerColor,
                  onTap: () => setState(() {
                    _quickFilter = _FileQuickFilter.older;
                    _rebuildVisibleFiles();
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<_FileSortOrder> _buildSortMenuItem(
    _FileSortOrder value,
    String label,
    Color textMain,
  ) {
    return PopupMenuItem<_FileSortOrder>(
      value: value,
      child: Row(
        children: [
          if (_sortOrder == value)
            Icon(Icons.check_rounded, size: context.dp(16), color: textMain)
          else
            SizedBox(width: context.dp(16)),
          SizedBox(width: context.dp(8)),
          Text(label, style: TextStyle(fontSize: context.sp(13), color: textMain)),
        ],
      ),
    );
  }

  String _sortLabel(_FileSortOrder order) {
    switch (order) {
      case _FileSortOrder.largest:
        return 'Largest';
      case _FileSortOrder.newest:
        return 'Newest';
      case _FileSortOrder.oldest:
        return 'Oldest';
      case _FileSortOrder.name:
        return 'Name';
    }
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required Color activeBg,
    required Color activeFg,
    required Color cardBg,
    required Color textMain,
    required Color dividerColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(11),
          vertical: context.dp(5),
        ),
        decoration: BoxDecoration(
          color: selected ? activeBg : cardBg,
          borderRadius: BorderRadius.circular(context.dp(20)),
          border: Border.all(color: selected ? activeBg : dividerColor),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: context.sp(11.5),
              fontWeight: FontWeight.w600,
              color: selected ? activeFg : textMain,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilesList({
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
    required bool isDark,
  }) {
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        0,
        context.dp(12),
        context.dp(20),
      ),
      itemCount: _visibleFiles.length,
      itemBuilder: (context, index) {
        final item = _visibleFiles[index];
        final isSelected = _selectedPaths.contains(item.path);

        return Padding(
          padding: EdgeInsets.only(bottom: context.dp(6)),
          child: RepaintBoundary(
            child: Material(
              color: isSelected ? AppColors.elevatedSurface(isDark) : cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(14)),
                side: BorderSide(
                  color: isSelected ? textMain : dividerColor,
                  width: isSelected ? 1.2 : 1.0,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(context.dp(14)),
                onTap: () => _openOrPreviewFile(item),
                onLongPress: () => _toggleSelection(item.path),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(10),
                    vertical: context.dp(7),
                  ),
                  child: Row(
                    children: [
                      _buildFileThumbnail(
                        item,
                        size: context.dp(42),
                        isDark: isDark,
                        textMain: textMain,
                      ),
                      SizedBox(width: context.dp(10)),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(13),
                                fontWeight: FontWeight.w600,
                                color: textMain,
                              ),
                            ),
                            SizedBox(height: context.dp(2)),
                            Text(
                              '${formatStorageBytes(item.size)} • ${formatStorageAge(item.modifiedAt)}${item.extension.isNotEmpty ? ' • ${item.extension.toUpperCase()}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(11),
                                color: textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: context.dp(6)),
                      if (_isSelecting)
                        Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: context.dp(20),
                          color: isSelected ? textMain : textMuted,
                        )
                      else
                        IconButton(
                          tooltip: 'Delete file',
                          onPressed: _isDeleting
                              ? null
                              : () => _deleteItems(
                                  [item],
                                  dialogTitle: 'Delete file?',
                                  dialogMessage:
                                      'Remove "${item.name}" (${formatStorageBytes(item.size)}) from your device?',
                                ),
                          icon: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedDelete02,
                            size: context.dp(17),
                            color: textMuted,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilesGrid({
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
    required bool isDark,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount = screenWidth >= Responsive.tabletBreakpoint ? 4 : 3;

    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        0,
        context.dp(12),
        context.dp(20),
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: context.dp(8),
        mainAxisSpacing: context.dp(8),
        childAspectRatio: 0.88,
      ),
      itemCount: _visibleFiles.length,
      itemBuilder: (context, index) {
        final item = _visibleFiles[index];
        final isSelected = _selectedPaths.contains(item.path);

        return RepaintBoundary(
          child: GestureDetector(
            onTap: () => _openOrPreviewFile(item),
            onLongPress: () => _toggleSelection(item.path),
            child: Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(context.dp(14)),
                border: Border.all(
                  color: isSelected ? textMain : dividerColor,
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.dp(13)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _buildGridMediaPreview(
                            item,
                            isDark: isDark,
                            textMain: textMain,
                          ),
                          Positioned(
                            top: context.dp(6),
                            right: context.dp(6),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(6),
                                vertical: context.dp(2),
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.68),
                                borderRadius: BorderRadius.circular(
                                  context.dp(8),
                                ),
                              ),
                              child: Text(
                                formatStorageBytes(item.size, decimals: 0),
                                style: TextStyle(
                                  fontSize: context.sp(10),
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          if (isSelected)
                            Positioned(
                              top: context.dp(6),
                              left: context.dp(6),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.black,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  size: context.dp(20),
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(7),
                        vertical: context.dp(5),
                      ),
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(10.5),
                          fontWeight: FontWeight.w600,
                          color: textMain,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFileThumbnail(
    StorageFileItem item, {
    required double size,
    required bool isDark,
    required Color textMain,
  }) {
    if (item.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(context.dp(10)),
        child: Image.file(
          File(item.path),
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: 160,
          filterQuality: FilterQuality.low,
          errorBuilder: (_, _, _) => _fallbackThumbBox(item, size, isDark, textMain),
        ),
      );
    }
    return _fallbackThumbBox(item, size, isDark, textMain);
  }

  Widget _buildGridMediaPreview(
    StorageFileItem item, {
    required bool isDark,
    required Color textMain,
  }) {
    if (item.isImage) {
      return Image.file(
        File(item.path),
        fit: BoxFit.cover,
        cacheWidth: 280,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) => Center(
          child: huge.HugeIcon(
            icon: _iconForItem(item),
            color: textMain,
            size: context.dp(24),
          ),
        ),
      );
    }
    return Container(
      color: AppColors.elevatedSurface(isDark),
      child: Center(
        child: huge.HugeIcon(
          icon: _iconForItem(item),
          color: textMain,
          size: context.dp(26),
        ),
      ),
    );
  }

  Widget _fallbackThumbBox(
    StorageFileItem item,
    double size,
    bool isDark,
    Color textMain,
  ) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.elevatedSurface(isDark),
        borderRadius: BorderRadius.circular(context.dp(10)),
      ),
      child: Center(
        child: huge.HugeIcon(
          icon: _iconForItem(item),
          color: textMain,
          size: context.dp(18),
        ),
      ),
    );
  }

  Widget _buildSelectionBottomBar({
    required bool isDark,
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
  }) {
    final selectedItems = _allFiles
        .where((f) => _selectedPaths.contains(f.path))
        .toList(growable: false);

    return SafeArea(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(10),
        ),
        decoration: BoxDecoration(
          color: AppColors.modalSurface(isDark),
          border: Border(top: BorderSide(color: dividerColor)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${selectedItems.length} selected',
                    style: TextStyle(
                      fontSize: context.sp(13),
                      fontWeight: FontWeight.bold,
                      color: textMain,
                    ),
                  ),
                  Text(
                    'Reclaim ${formatStorageBytes(_selectedBytes)}',
                    style: TextStyle(
                      fontSize: context.sp(11),
                      color: textMuted,
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              onPressed: _isDeleting
                  ? null
                  : () => _deleteItems(
                      selectedItems,
                      dialogTitle:
                          'Delete ${selectedItems.length} selected ${selectedItems.length == 1 ? 'file' : 'files'}?',
                      dialogMessage:
                          'This will free ${formatStorageBytes(_selectedBytes)} on your device.',
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
                elevation: 0,
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(14),
                  vertical: context.dp(10),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(context.dp(12)),
                ),
              ),
              icon: Icon(Icons.delete_outline, size: context.dp(17)),
              label: Text(
                'Delete',
                style: TextStyle(
                  fontSize: context.sp(13),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({required Color textMain, required Color textMuted}) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.dp(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            huge.HugeIcon(
              icon: widget.icon,
              color: textMuted,
              size: context.dp(34),
            ),
            SizedBox(height: context.dp(10)),
            Text(
              _allFiles.isEmpty
                  ? 'No files in ${widget.title}'
                  : 'No matching files',
              style: TextStyle(
                fontSize: context.sp(15),
                fontWeight: FontWeight.bold,
                color: textMain,
              ),
            ),
            SizedBox(height: context.dp(4)),
            Text(
              _allFiles.isEmpty
                  ? 'Everything here is clean.'
                  : 'Try adjusting your search or filter.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: context.sp(12), color: textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
