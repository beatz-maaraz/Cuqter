import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuqter/services/local_storage_service.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/media/camera_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

// Model for assets matching Figma prototype
class AppAsset {
  final String id;
  final String imageUrl; // Can be file path or network URL
  final String title;
  final String
  category; // 'Favorites', 'Camera', 'Download', 'Screenshot', 'More'
  final String type; // 'image' or 'video'
  final DateTime date;
  final String size;
  bool isFavorite;
  final String duration; // e.g. "0:15" if video

  AppAsset({
    required this.id,
    required this.imageUrl,
    required this.title,
    required this.category,
    required this.type,
    required this.date,
    required this.size,
    this.isFavorite = false,
    this.duration = '',
  });
}

// Lightweight stateless widget to render video placeholders in the grid
class VideoThumbnailWidget extends StatelessWidget {
  final String videoPath;
  const VideoThumbnailWidget({super.key, required this.videoPath});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff1e293b), Color(0xff0f172a)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(Icons.videocam_rounded, color: Colors.white38, size: 28),
      ),
    );
  }
}

class AssetManagerScreen extends StatefulWidget {
  final String initialTab; // 'All', 'Images', 'Videos'
  final String
  initialCategory; // 'Favorites', 'Camera', 'Download', 'Screenshot', 'More'
  final bool isPicker;
  final bool onlyImages;
  final ValueChanged<AppAsset?>? onAssetSelected;
  final String? title;

  const AssetManagerScreen({
    super.key,
    this.initialTab = 'All',
    this.initialCategory = 'All',
    this.isPicker = false,
    this.onlyImages = false,
    this.onAssetSelected,
    this.title,
  });

  @override
  State<AssetManagerScreen> createState() => _AssetManagerScreenState();
}

class _AssetManagerScreenState extends State<AssetManagerScreen> {
  late String _selectedTab;
  late String _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearchVisible = false;
  String _searchQuery = '';

  // Selection mode variables
  bool _isSelectionMode = false;
  final Set<String> _selectedAssetIds = {};
  List<AppAsset> _assets = [];
  bool _isLoading = false;

  // Folder Selection State (WhatsApp style)
  String? _selectedSubFolder;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _selectedCategory = widget.initialCategory;
    _searchController.addListener(_onSearchChanged);
    _loadStorageAssets();
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text.trim().toLowerCase();
    });
  }

  void _onCategorySelected(String category) {
    setState(() {
      _selectedSubFolder =
          null; // Always reset selected folder when changing categories
      if (_selectedCategory == category) {
        _selectedCategory = 'All';
      } else {
        _selectedCategory = category;
      }
    });
  }

  Map<String, List<AppAsset>> _getFoldersFromAssets(List<AppAsset> assetList) {
    final Map<String, List<AppAsset>> folderGroups = {};
    for (var asset in assetList) {
      if (asset.imageUrl.startsWith('http')) {
        continue;
      }
      final file = File(asset.id);
      final folderPath = file.parent.path;
      folderGroups.putIfAbsent(folderPath, () => []).add(asset);
    }
    return folderGroups;
  }

  Widget _buildFolderListView(Map<String, List<AppAsset>> folders) {
    final colorScheme = Theme.of(context).colorScheme;
    final folderList = folders.entries.toList();
    folderList.sort((a, b) {
      if (a.value.isEmpty) return 1;
      if (b.value.isEmpty) return -1;
      return b.value.first.date.compareTo(a.value.first.date);
    });

    if (folderList.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.dp(24)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.folder_off_rounded,
                size: context.dp(54),
                color: colorScheme.onSurface.withValues(alpha: 0.2),
              ),
              SizedBox(height: context.dp(12)),
              Text(
                'No folders containing media found',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: context.sp(15),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(14),
        vertical: context.dp(10),
      ),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: context.dp(132),
        crossAxisSpacing: context.dp(10),
        mainAxisSpacing: context.dp(12),
        childAspectRatio: 0.82,
      ),
      itemCount: folderList.length,
      itemBuilder: (context, index) {
        final entry = folderList[index];
        final folderPath = entry.key;
        final assets = entry.value;
        final folderName = folderPath.split(Platform.pathSeparator).last;
        final newestAsset = assets.first;
        final isVideo = newestAsset.type == 'video';
        final isDark = Theme.of(context).brightness == Brightness.dark;

        final totalCount = assets.length;
        final subtitle = '$totalCount item${totalCount == 1 ? '' : 's'}';

        return InkWell(
          onTap: () {
            setState(() {
              _selectedSubFolder = folderPath;
            });
          },
          borderRadius: BorderRadius.circular(context.dp(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(context.dp(12)),
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      newestAsset.imageUrl.startsWith('http')
                          ? Image.network(
                              newestAsset.imageUrl,
                              cacheWidth: 260,
                              filterQuality: FilterQuality.low,
                              gaplessPlayback: true,
                              fit: BoxFit.cover,
                            )
                          : Image.file(
                              File(newestAsset.imageUrl),
                              cacheWidth: 260,
                              filterQuality: FilterQuality.low,
                              gaplessPlayback: true,
                              fit: BoxFit.cover,
                            ),
                      if (isVideo)
                        Container(
                          color: Colors.black26,
                          child: Center(
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: context.dp(24),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: context.dp(5)),
              Text(
                folderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(12.5),
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(11),
                  color: colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSelectedFolderView(
    String folderPath,
    List<AppAsset> folderAssets,
  ) {
    final folderName = folderPath.split(Platform.pathSeparator).last;
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = colorScheme.onSurface;
    final subtitleColor = colorScheme.onSurface.withValues(alpha: 0.55);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Column(
        key: ValueKey<String>(folderPath),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(14),
              vertical: context.dp(6),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                    color: colorScheme.primary,
                    size: context.dp(22),
                  ),
                  onPressed: () {
                    setState(() {
                      _selectedSubFolder = null;
                    });
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                SizedBox(width: context.dp(10)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        folderName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(15),
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      Text(
                        '${folderAssets.length} items',
                        style: TextStyle(
                          fontSize: context.sp(11.5),
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Scrollbar(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      context.dp(14),
                      0,
                      context.dp(14),
                      context.dp(20),
                    ),
                    sliver: _buildAssetSliverGrid(folderAssets),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Load actual files asynchronously and concurrently using parallel futures
  Future<void> _loadStorageAssets() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }
    try {
      final List<AppAsset> loadedAssets = [];
      final Set<String> seenIds = {};

      // Load favorites list once from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final favoritePaths = prefs.getStringList('media_favorites') ?? [];
      final favoriteSet = favoritePaths.toSet();

      if (!kIsWeb) {
        // Request permissions on Android in parallel
        if (Platform.isAndroid) {
          final storageGranted = await Permission.storage.isGranted;
          final photosGranted = await Permission.photos.isGranted;
          final videosGranted = await Permission.videos.isGranted;

          if (!storageGranted && !photosGranted && !videosGranted) {
            await [
              Permission.storage,
              Permission.photos,
              Permission.videos,
            ].request();
          }
        }

        // List of folders to scan with their mapped categories
        final List<Map<String, String>> foldersToScan = [];

        // Helper to scan subfolders of a directory
        Future<void> addFolderAndSubfolders(
          String parentPath,
          String defaultCategory,
        ) async {
          final parentDir = Directory(parentPath);
          if (await parentDir.exists()) {
            foldersToScan.add({
              'path': parentPath,
              'category': defaultCategory,
            });
            try {
              await for (final entity
                  in parentDir
                      .list(recursive: false, followLinks: false)
                      .handleError((e) {
                        debugPrint(
                          'Error listing parent directory $parentPath: $e',
                        );
                      })) {
                if (entity is Directory) {
                  final name = entity.path.split(Platform.pathSeparator).last;
                  if (!name.startsWith('.')) {
                    foldersToScan.add({
                      'path': entity.path,
                      'category': defaultCategory,
                    });
                  }
                }
              }
            } catch (e) {
              debugPrint('Error traversing parent directory $parentPath: $e');
            }
          }
        }

        // 1. App-specific local storage folders
        final localImagePath = await LocalStorageService.getLocalFolderPath(
          'image',
        );
        if (localImagePath != null) {
          foldersToScan.add({'path': localImagePath, 'category': 'Camera'});
        }
        final localVideoPath = await LocalStorageService.getLocalFolderPath(
          'video',
        );
        if (localVideoPath != null) {
          foldersToScan.add({'path': localVideoPath, 'category': 'Camera'});
        }
        final localDocPath = await LocalStorageService.getLocalFolderPath(
          'document',
        );
        if (localDocPath != null) {
          foldersToScan.add({'path': localDocPath, 'category': 'Download'});
        }

        // 2. Public phone storage folders (Android only, if permission granted)
        if (Platform.isAndroid &&
            (await Permission.storage.isGranted ||
                await Permission.photos.isGranted ||
                await Permission.videos.isGranted)) {
          await addFolderAndSubfolders('/storage/emulated/0/DCIM', 'Camera');
          await addFolderAndSubfolders('/storage/emulated/0/Pictures', 'More');
          await addFolderAndSubfolders(
            '/storage/emulated/0/Download',
            'Download',
          );
        }

        // 3. Windows user profile media folders
        if (Platform.isWindows) {
          final userProfile = Platform.environment['USERPROFILE'];
          if (userProfile != null) {
            await addFolderAndSubfolders('$userProfile\\Pictures', 'Camera');
            await addFolderAndSubfolders('$userProfile\\Downloads', 'Download');
            await addFolderAndSubfolders('$userProfile\\Videos', 'More');
          }
        }

        // Scan all folders in parallel (concurrently) using Future.wait
        final scanFutures = foldersToScan.map((folder) {
          return _scanFolder(
            folder['path']!,
            folder['category']!,
            loadedAssets,
            seenIds,
            favoriteSet,
          );
        });
        await Future.wait(scanFutures);
      }

      // 3. For any saved favorite paths that might not be in the scanned folders,
      // add them to the assets list if they exist on disk
      final favoriteFutures = favoritePaths.map((path) async {
        if (!seenIds.contains(path)) {
          final file = File(path);
          if (await file.exists()) {
            final filename = path.split(Platform.pathSeparator).last;
            final stat = await file.stat();
            final nameLower = filename.toLowerCase();
            final isVideo =
                nameLower.endsWith('.mp4') ||
                nameLower.endsWith('.mov') ||
                nameLower.endsWith('.avi') ||
                nameLower.endsWith('.mkv') ||
                nameLower.endsWith('.3gp');

            return AppAsset(
              id: path,
              imageUrl: path,
              title: filename,
              category: 'Favorites',
              type: isVideo ? 'video' : 'image',
              date: stat.modified,
              size: '${(stat.size / (1024 * 1024)).toStringAsFixed(2)} MB',
              duration: isVideo ? '0:00' : '',
              isFavorite: true,
            );
          }
        }
        return null;
      });

      final favoriteResults = await Future.wait(favoriteFutures);
      for (var asset in favoriteResults) {
        if (asset != null && seenIds.add(asset.id)) {
          loadedAssets.add(asset);
        }
      }

      // Sort assets by date descending (newest first)
      loadedAssets.sort((a, b) => b.date.compareTo(a.date));

      if (mounted) {
        setState(() {
          _assets = loadedAssets;
        });
      }
    } catch (e) {
      debugPrint('Error loading storage assets: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Scan folder concurrently loading metadata stats in parallel
  Future<void> _scanFolder(
    String path,
    String category,
    List<AppAsset> loadedAssets,
    Set<String> seenIds,
    Set<String> favoritePaths,
  ) async {
    try {
      final dir = Directory(path);
      if (await dir.exists()) {
        final List<File> candidateFiles = [];
        await for (final entity in dir.list(
          recursive: false,
          followLinks: false,
        )) {
          if (entity is File) {
            final filename = entity.path.split(Platform.pathSeparator).last;
            if (filename.startsWith('.')) continue;

            final nameLower = filename.toLowerCase();
            final isImage =
                nameLower.endsWith('.jpg') ||
                nameLower.endsWith('.jpeg') ||
                nameLower.endsWith('.png') ||
                nameLower.endsWith('.gif') ||
                nameLower.endsWith('.webp');
            final isVideo =
                nameLower.endsWith('.mp4') ||
                nameLower.endsWith('.mov') ||
                nameLower.endsWith('.avi') ||
                nameLower.endsWith('.mkv') ||
                nameLower.endsWith('.3gp');

            if (isImage || isVideo) {
              candidateFiles.add(entity);
            }
          }
        }

        if (candidateFiles.isNotEmpty) {
          final stats = await Future.wait(candidateFiles.map((f) => f.stat()));

          // Determine category dynamically based on path name
          String dynamicCategory = category;
          final folderNameLower = path
              .split(Platform.pathSeparator)
              .last
              .toLowerCase();
          if (folderNameLower.contains('screenshot')) {
            dynamicCategory = 'Screenshot';
          } else if (folderNameLower.contains('camera')) {
            dynamicCategory = 'Camera';
          } else if (folderNameLower.contains('download')) {
            dynamicCategory = 'Download';
          }

          for (int i = 0; i < candidateFiles.length; i++) {
            final file = candidateFiles[i];
            if (!seenIds.add(file.path)) continue;

            final stat = stats[i];
            final filename = file.path.split(Platform.pathSeparator).last;
            final nameLower = filename.toLowerCase();
            final isVideo =
                nameLower.endsWith('.mp4') ||
                nameLower.endsWith('.mov') ||
                nameLower.endsWith('.avi') ||
                nameLower.endsWith('.mkv') ||
                nameLower.endsWith('.3gp');

            final isFav = favoritePaths.contains(file.path);

            loadedAssets.add(
              AppAsset(
                id: file.path,
                imageUrl: file.path,
                title: filename,
                category: dynamicCategory,
                type: isVideo ? 'video' : 'image',
                date: stat.modified,
                size: '${(stat.size / (1024 * 1024)).toStringAsFixed(2)} MB',
                duration: isVideo ? '0:00' : '',
                isFavorite: isFav,
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Error scanning folder $path: $e');
    }
  }

  // Persist favorite changes to SharedPreferences
  Future<void> _persistFavorite(String path, bool isFav) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('media_favorites') ?? [];
      if (isFav) {
        if (!list.contains(path)) {
          list.add(path);
        }
      } else {
        list.remove(path);
      }
      await prefs.setStringList('media_favorites', list);
    } catch (e) {
      debugPrint('Error persisting favorite: $e');
    }
  }

  // Real capture and add asset flow
  void _pickAndAddAsset() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (context) => const CustomCameraScreen()),
    );

    if (result == null || result['file'] == null) return;
    final XFile media = result['file'] as XFile;
    final String type = result['type'] as String? ?? '';

    String name = media.name;
    bool isVideoFile =
        type == 'video' ||
        (media.mimeType != null && media.mimeType!.startsWith('video/'));
    if (!isVideoFile) {
      final nameLower = name.toLowerCase();
      isVideoFile =
          nameLower.endsWith('.mp4') ||
          nameLower.endsWith('.mov') ||
          nameLower.endsWith('.avi') ||
          nameLower.endsWith('.mkv');
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final fileBytes = await media.readAsBytes();
      final savedPath = await LocalStorageService.saveFileLocally(
        name,
        fileBytes,
        isVideoFile ? 'video' : 'image',
      );

      if (savedPath != null) {
        await _loadStorageAssets();

        if (widget.isPicker) {
          final newAsset = _assets.firstWhere(
            (a) => a.id == savedPath,
            orElse: () => _assets.first,
          );
          if (widget.onAssetSelected != null) {
            widget.onAssetSelected!(newAsset);
          } else {
            if (!mounted) return;
            Navigator.pop(context, newAsset);
          }
        } else {
          if (!mounted) return;
          showCustomSnackBar(
            context,
            'Added new ${isVideoFile ? 'video' : 'image'} to local storage!',
            type: SnackBarType.success,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Failed to save file: $e',
        type: SnackBarType.error,
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  List<AppAsset> get _filteredAssets {
    return _assets.where((asset) {
      // 1. Filter by search query
      if (_searchQuery.isNotEmpty &&
          !asset.title.toLowerCase().contains(_searchQuery)) {
        return false;
      }

      // 2. Filter by tabs (All, Images, Videos)
      if (_selectedTab == 'Images' && asset.type != 'image') return false;
      if (_selectedTab == 'Videos' && asset.type != 'video') return false;

      // 3. Filter by category
      if (_selectedCategory == 'Favorites' && !asset.isFavorite) return false;
      if (_selectedCategory != 'All' &&
          _selectedCategory != 'Favorites' &&
          _selectedCategory != 'More' &&
          asset.category != _selectedCategory) {
        return false;
      }

      return true;
    }).toList();
  }

  // Group assets dynamically by date
  Map<String, List<AppAsset>> _groupAssetsByDate(List<AppAsset> assetList) {
    final Map<String, List<AppAsset>> groups = {};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    for (var asset in assetList) {
      final assetDate = DateTime(
        asset.date.year,
        asset.date.month,
        asset.date.day,
      );
      String header;
      if (assetDate == today) {
        header = 'Recent';
      } else if (assetDate == yesterday) {
        header = 'Yesterday';
      } else {
        header = _formatDateHeader(asset.date);
      }
      groups.putIfAbsent(header, () => []).add(asset);
    }
    return groups;
  }

  String _formatDateHeader(DateTime date) {
    final months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Widget _buildContent(
    List<AppAsset> filtered,
    Map<String, List<AppAsset>> grouped,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitleColor = colorScheme.onSurface.withValues(alpha: 0.55);

    if (_selectedCategory == 'More') {
      return SizedBox(
        key: ValueKey('folder_view_${_selectedSubFolder ?? ""}'),
        child: _selectedSubFolder == null
            ? _buildFolderListView(_getFoldersFromAssets(filtered))
            : _buildSelectedFolderView(
                _selectedSubFolder!,
                _getFoldersFromAssets(filtered)[_selectedSubFolder] ?? [],
              ),
      );
    }

    if (_isLoading) {
      return Center(
        key: ValueKey('loading_${_selectedTab}_$_selectedCategory'),
        child: CircularProgressIndicator(color: colorScheme.primary),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        key: ValueKey('empty_${_selectedTab}_$_selectedCategory'),
        child: Padding(
          padding: EdgeInsets.all(context.dp(24)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.image_not_supported_outlined,
                size: context.dp(54),
                color: colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.25 : 0.2,
                ),
              ),
              SizedBox(height: context.dp(12)),
              Text(
                'No assets found in storage',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: subtitleColor,
                  fontSize: context.sp(15),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final slivers = <Widget>[];
    for (final entry in grouped.entries) {
      slivers.add(
        SliverToBoxAdapter(child: _buildGridSectionHeader(entry.key)),
      );
      slivers.add(_buildAssetSliverGrid(entry.value));
      slivers.add(SliverToBoxAdapter(child: SizedBox(height: context.dp(10))));
    }

    return Scrollbar(
      key: ValueKey('grid_view_${_selectedTab}_$_selectedCategory'),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              context.dp(14),
              0,
              context.dp(14),
              context.dp(20),
            ),
            sliver: SliverMainAxisGroup(slivers: slivers),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredAssets;
    final grouped = _groupAssetsByDate(filtered);
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final surfaceColor = widget.isPicker
        ? AppColors.modalSurface(isDark)
        : colorScheme.surface;
    final borderColor = AppColors.dividerColor(isDark);
    final textColor = colorScheme.onSurface;

    final bodyContent = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isPicker)
            Center(
              child: Container(
                margin: EdgeInsets.only(
                  top: context.dp(8),
                  bottom: context.dp(2),
                ),
                width: context.dp(36),
                height: context.dp(4),
                decoration: BoxDecoration(
                  color: colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          // Header Row (Centered Title without overlapping action icons)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(8),
              vertical: context.dp(6),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedCancel01,
                    color: textColor,
                    size: context.dp(20),
                  ),
                  onPressed: () {
                    if (_isSelectionMode) {
                      setState(() {
                        _isSelectionMode = false;
                        _selectedAssetIds.clear();
                      });
                    } else if (_selectedCategory != 'All' ||
                        _selectedSubFolder != null) {
                      setState(() {
                        _selectedCategory = 'All';
                        _selectedSubFolder = null;
                      });
                    } else {
                      if (widget.onAssetSelected != null) {
                        widget.onAssetSelected!(null);
                      } else {
                        if (!mounted) return;
                        Navigator.pop(context);
                      }
                    }
                  },
                ),
                Expanded(
                  child: Text(
                    _isSelectionMode
                        ? '${_selectedAssetIds.length} Selected'
                        : (widget.title ??
                              (widget.isPicker
                                  ? 'Select Photo'
                                  : 'AssetManager')),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(18),
                      fontWeight: FontWeight.bold,
                      color: textColor,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                if (_isSelectionMode)
                  IconButton(
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedDelete01,
                      color: colorScheme.error,
                      size: context.dp(20),
                    ),
                    onPressed: _showBulkDeleteConfirmation,
                  )
                else
                  IconButton(
                    tooltip: _isSearchVisible ? 'Close search' : 'Search',
                    icon: huge.HugeIcon(
                      icon: _isSearchVisible
                          ? huge.HugeIcons.strokeRoundedCancel01
                          : huge.HugeIcons.strokeRoundedSearch01,
                      color: textColor,
                      size: context.dp(20),
                    ),
                    onPressed: () {
                      setState(() {
                        _isSearchVisible = !_isSearchVisible;
                        if (_isSearchVisible) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _searchFocusNode.requestFocus();
                          });
                        } else {
                          _searchController.clear();
                          _searchFocusNode.unfocus();
                        }
                      });
                    },
                  ),
              ],
            ),
          ),

          // Collapsible Search Bar (revealed by tapping the top-right search icon)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: _isSearchVisible
                ? Padding(
                    padding: EdgeInsets.fromLTRB(
                      context.dp(14),
                      0,
                      context.dp(14),
                      context.dp(10),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(
                          alpha: isDark ? 0.5 : 0.65,
                        ),
                        borderRadius: BorderRadius.circular(context.dp(22)),
                        border: Border.all(color: borderColor, width: 1.0),
                      ),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        textAlignVertical: TextAlignVertical.center,
                        style: TextStyle(
                          color: textColor,
                          fontSize: context.sp(14),
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Search assets...',
                          hintStyle: TextStyle(
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.45,
                            ),
                            fontSize: context.sp(14),
                          ),
                          prefixIcon: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: context.dp(12),
                            ),
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedSearch01,
                              size: context.dp(18),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          prefixIconConstraints: BoxConstraints(
                            minWidth: context.dp(40),
                            minHeight: context.dp(40),
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: huge.HugeIcon(
                                    icon: huge.HugeIcons.strokeRoundedCancel01,
                                    size: context.dp(16),
                                    color: colorScheme.onSurface.withValues(
                                      alpha: 0.55,
                                    ),
                                  ),
                                  onPressed: () => _searchController.clear(),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            vertical: context.dp(10),
                            horizontal: context.dp(8),
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),

          // Tabs Selector: All, Images, Videos
          if (!widget.onlyImages)
            Center(
              child: Container(
                height: context.dp(36),
                constraints: BoxConstraints(maxWidth: context.dp(240)),
                padding: EdgeInsets.all(context.dp(3)),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: isDark ? 0.5 : 0.65,
                  ),
                  borderRadius: BorderRadius.circular(context.dp(22)),
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Stack(
                  children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      alignment: _selectedTab == 'All'
                          ? Alignment.centerLeft
                          : (_selectedTab == 'Images'
                                ? Alignment.center
                                : Alignment.centerRight),
                      child: FractionallySizedBox(
                        widthFactor: 1 / 3,
                        heightFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(context.dp(20)),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: ['All', 'Images', 'Videos'].map((tab) {
                        final isSelected = _selectedTab == tab;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() {
                                _selectedTab = tab;
                              });
                            },
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 180),
                                style: TextStyle(
                                  color: isSelected
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurface.withValues(
                                          alpha: 0.6,
                                        ),
                                  fontWeight: FontWeight.bold,
                                  fontSize: context.sp(12.5),
                                ),
                                child: Text(
                                  tab,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: context.clampedTextScaler(
                                    maxScale: 1.15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(height: context.dp(12)),

          // Categories strip (wrap-content height, never clips on large text)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: context.dp(12)),
            child: Row(
              children: [
                _buildCategoryCard(
                  'Favorites',
                  huge.HugeIcons.strokeRoundedFavourite,
                ),
                _buildCategoryCard(
                  'Camera',
                  huge.HugeIcons.strokeRoundedCamera01,
                ),
                _buildCategoryCard(
                  'Download',
                  huge.HugeIcons.strokeRoundedDownload01,
                ),
                _buildCategoryCard(
                  'Screenshot',
                  huge.HugeIcons.strokeRoundedRecord,
                ),
                _buildCategoryCard(
                  'More',
                  huge.HugeIcons.strokeRoundedFolder01,
                ),
              ],
            ),
          ),
          SizedBox(height: context.dp(8)),

          // Asset Content with lazy SliverGrid scrolling
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _buildContent(filtered, grouped),
            ),
          ),
        ],
      ),
    );

    final modalBody = Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: widget.isPicker
            ? BorderRadius.vertical(top: Radius.circular(context.dp(22)))
            : BorderRadius.zero,
        border: widget.isPicker
            ? Border(
                top: BorderSide(color: AppColors.modalBorder(isDark), width: 1),
              )
            : null,
      ),
      child: widget.isPicker
          ? bodyContent
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: bodyContent,
              ),
            ),
    );

    final scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      body: modalBody,

      // Bulk Actions Bar (Shown when items are selected)
      bottomNavigationBar: _isSelectionMode
          ? SafeArea(
              child: Container(
                margin: EdgeInsets.fromLTRB(
                  context.dp(14),
                  0,
                  context.dp(14),
                  context.dp(12),
                ),
                padding: EdgeInsets.symmetric(vertical: context.dp(10)),
                decoration: BoxDecoration(
                  color: AppColors.modalSurface(isDark),
                  borderRadius: BorderRadius.circular(context.dp(20)),
                  border: Border.all(
                    color: AppColors.modalBorder(isDark),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.4 : 0.14,
                      ),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildBulkActionItem(
                      icon: huge.HugeIcons.strokeRoundedFavourite,
                      label: 'Favorite',
                      color: colorScheme.onSurface,
                      onTap: () async {
                        bool allFavorites = true;
                        for (var asset in _assets) {
                          if (_selectedAssetIds.contains(asset.id) &&
                              !asset.isFavorite) {
                            allFavorites = false;
                            break;
                          }
                        }

                        final newState = !allFavorites;

                        for (var asset in _assets) {
                          if (_selectedAssetIds.contains(asset.id)) {
                            if (mounted) {
                              setState(() {
                                asset.isFavorite = newState;
                              });
                            }
                            await _persistFavorite(asset.id, newState);
                          }
                        }
                        if (mounted) {
                          setState(() {
                            _isSelectionMode = false;
                            _selectedAssetIds.clear();
                          });
                        }
                        if (!mounted || !context.mounted) return;
                        showCustomSnackBar(
                          context,
                          newState
                              ? 'Added to Favorites'
                              : 'Removed from Favorites',
                          type: SnackBarType.info,
                        );
                      },
                    ),
                    _buildBulkActionItem(
                      icon: huge.HugeIcons.strokeRoundedDelete01,
                      label: 'Delete',
                      color: colorScheme.error,
                      onTap: _showBulkDeleteConfirmation,
                    ),
                  ],
                ),
              ),
            )
          : null,

      // FAB to trigger system camera or gallery selection
      floatingActionButton: !_isSelectionMode
          ? FloatingActionButton(
              onPressed: _pickAndAddAsset,
              backgroundColor: colorScheme.primary,
              shape: const CircleBorder(),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedCamera01,
                color: colorScheme.onPrimary,
                size: context.dp(22),
              ),
            )
          : null,
    );

    if (widget.isPicker) {
      return ClipRRect(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        child: scaffold,
      );
    }
    return scaffold;
  }

  // Category card builder with monochrome styling & toggling
  Widget _buildCategoryCard(String category, dynamic icon) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected = _selectedCategory == category;

    final containerColor = isSelected
        ? colorScheme.primary
        : colorScheme.onSurface.withValues(alpha: 0.06);
    final iconColor = isSelected
        ? colorScheme.onPrimary
        : colorScheme.onSurface.withValues(alpha: 0.7);
    final circleOuter = context.dp(50);
    final circleInner = context.dp(42);

    return GestureDetector(
      onTap: () => _onCategorySelected(category),
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: context.dp(6)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: circleOuter,
              height: circleOuter,
              decoration: BoxDecoration(
                color: isSelected ? Colors.transparent : containerColor,
                shape: BoxShape.circle,
                border: isSelected
                    ? Border.all(color: colorScheme.primary, width: 2)
                    : null,
              ),
              child: Center(
                child: Container(
                  width: circleInner,
                  height: circleInner,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primary
                        : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: icon is IconData
                        ? Icon(icon, color: iconColor, size: context.dp(20))
                        : huge.HugeIcon(
                            icon: icon,
                            color: iconColor,
                            size: context.dp(20),
                          ),
                  ),
                ),
              ),
            ),
            SizedBox(height: context.dp(5)),
            Text(
              category,
              textScaler: context.clampedTextScaler(maxScale: 1.15),
              style: TextStyle(
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurface.withValues(alpha: 0.8),
                fontSize: context.sp(11.5),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGridSectionHeader(String title) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.dp(8)),
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(14.5),
          fontWeight: FontWeight.bold,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }

  Widget _buildAssetSliverGrid(List<AppAsset> assetList) {
    final colorScheme = Theme.of(context).colorScheme;

    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: context.dp(118),
        crossAxisSpacing: context.dp(6),
        mainAxisSpacing: context.dp(6),
        childAspectRatio: 1.0,
      ),
      itemCount: assetList.length,
      itemBuilder: (context, index) {
        final asset = assetList[index];
        final isSelected = _selectedAssetIds.contains(asset.id);

        return GestureDetector(
          onTap: () {
            if (widget.isPicker) {
              if (widget.onAssetSelected != null) {
                widget.onAssetSelected!(asset);
              } else {
                if (!mounted) return;
                Navigator.pop(context, asset);
              }
            } else if (_isSelectionMode) {
              setState(() {
                if (isSelected) {
                  _selectedAssetIds.remove(asset.id);
                  if (_selectedAssetIds.isEmpty) {
                    _isSelectionMode = false;
                  }
                } else {
                  _selectedAssetIds.add(asset.id);
                }
              });
            } else {
              _openAssetPreview(asset);
            }
          },
          onLongPress: () {
            if (widget.isPicker) {
              _openAssetPreview(asset);
            } else {
              setState(() {
                _isSelectionMode = true;
                _selectedAssetIds.add(asset.id);
              });
            }
          },
          child: Hero(
            tag: 'asset_${asset.id}',
            child: Stack(
              children: [
                // Render image or video thumbnail
                Positioned.fill(
                  child: AnimatedScale(
                    scale: isSelected ? 0.92 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeInOut,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(context.dp(10)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: asset.type == 'video'
                          ? VideoThumbnailWidget(videoPath: asset.imageUrl)
                          : (asset.imageUrl.startsWith('http')
                                ? Image.network(
                                    asset.imageUrl,
                                    cacheWidth: 240,
                                    filterQuality: FilterQuality.low,
                                    gaplessPlayback: true,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                              color: colorScheme
                                                  .surfaceContainerHighest,
                                              child: const Icon(
                                                Icons.broken_image,
                                                color: Colors.grey,
                                              ),
                                            ),
                                  )
                                : Image.file(
                                    File(asset.imageUrl),
                                    cacheWidth: 240,
                                    filterQuality: FilterQuality.low,
                                    gaplessPlayback: true,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                              color: colorScheme
                                                  .surfaceContainerHighest,
                                              child: const Icon(
                                                Icons.broken_image,
                                                color: Colors.grey,
                                              ),
                                            ),
                                  )),
                    ),
                  ),
                ),

                // Video Icon Overlay
                if (asset.type == 'video')
                  Positioned.fill(
                    child: AnimatedScale(
                      scale: isSelected ? 0.92 : 1.0,
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeInOut,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(context.dp(10)),
                        ),
                        child: Center(
                          child: Container(
                            padding: EdgeInsets.all(context.dp(5)),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.black,
                              size: context.dp(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // Selection overlay
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeInOut,
                    decoration: BoxDecoration(
                      color: _isSelectionMode
                          ? (isSelected
                                ? colorScheme.primary.withValues(alpha: 0.22)
                                : Colors.black.withValues(alpha: 0.1))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(context.dp(10)),
                      border: _isSelectionMode && isSelected
                          ? Border.all(color: colorScheme.primary, width: 2.5)
                          : Border.all(color: Colors.transparent, width: 0),
                    ),
                  ),
                ),

                // Favorite Indicator
                if (asset.isFavorite)
                  Positioned(
                    bottom: context.dp(5),
                    right: context.dp(5),
                    child: Container(
                      padding: EdgeInsets.all(context.dp(3.5)),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.favorite_rounded,
                        color: Colors.redAccent,
                        size: context.dp(13),
                      ),
                    ),
                  ),

                // Checkmark bubble
                Positioned(
                  top: context.dp(5),
                  right: context.dp(5),
                  child: AnimatedScale(
                    scale: (_isSelectionMode && isSelected) ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutBack,
                    child: AnimatedOpacity(
                      opacity: (_isSelectionMode && isSelected) ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 140),
                      child: Container(
                        padding: EdgeInsets.all(context.dp(3)),
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check,
                          color: colorScheme.onPrimary,
                          size: context.dp(13),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAssetPreview(AppAsset asset) async {
    final result = await Navigator.push<AppAsset>(
      context,
      MaterialPageRoute(
        builder: (_) => FullScreenAssetPreview(
          asset: asset,
          isPicker: widget.isPicker,
          onFavoriteChanged: (val) async {
            setState(() {
              asset.isFavorite = val;
            });
            await _persistFavorite(asset.id, val);
          },
          onDelete: () async {
            try {
              if (!kIsWeb) {
                await File(asset.id).delete();
              }
              setState(() {
                _assets.removeWhere((item) => item.id == asset.id);
              });
              if (!mounted) return;
              Navigator.pop(context);
              showCustomSnackBar(
                context,
                'Asset deleted',
                type: SnackBarType.info,
              );
            } catch (e) {
              if (!mounted) return;
              showCustomSnackBar(
                context,
                'Failed to delete asset: $e',
                type: SnackBarType.error,
              );
            }
          },
        ),
      ),
    );

    if (result != null) {
      if (widget.onAssetSelected != null) {
        widget.onAssetSelected!(result);
      } else {
        if (!mounted) return;
        Navigator.pop(context, result);
      }
    }
  }

  void _showBulkDeleteConfirmation() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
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
          'Delete assets?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 360),
          child: Text(
            'Are you sure you want to delete ${_selectedAssetIds.length} assets? This action cannot be undone.',
            style: TextStyle(fontSize: context.sp(13.5)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
            },
            child: Text(
              'Cancel',
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.65),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () async {
              try {
                for (var id in _selectedAssetIds) {
                  if (!kIsWeb) {
                    await File(id).delete();
                  }
                }
                if (mounted) {
                  setState(() {
                    _assets.removeWhere(
                      (asset) => _selectedAssetIds.contains(asset.id),
                    );
                    _isSelectionMode = false;
                    _selectedAssetIds.clear();
                  });
                }
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (!mounted) return;
                showCustomSnackBar(
                  context,
                  'Selected assets deleted',
                  type: SnackBarType.info,
                );
              } catch (e) {
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (!mounted) return;
                showCustomSnackBar(
                  context,
                  'Failed to delete files: $e',
                  type: SnackBarType.error,
                );
              }
            },
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBulkActionItem({
    required dynamic icon,
    required String label,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.dp(12)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(16),
          vertical: context.dp(4),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            huge.HugeIcon(icon: icon, color: color, size: context.dp(22)),
            SizedBox(height: context.dp(3)),
            Text(
              label,
              textScaler: context.clampedTextScaler(maxScale: 1.15),
              style: TextStyle(
                color: color,
                fontSize: context.sp(11),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FullScreenAssetPreview extends StatefulWidget {
  final AppAsset asset;
  final ValueChanged<bool> onFavoriteChanged;
  final VoidCallback onDelete;
  final bool isPicker;

  const FullScreenAssetPreview({
    super.key,
    required this.asset,
    required this.onFavoriteChanged,
    required this.onDelete,
    this.isPicker = false,
  });

  @override
  State<FullScreenAssetPreview> createState() => _FullScreenAssetPreviewState();
}

class _FullScreenAssetPreviewState extends State<FullScreenAssetPreview> {
  late bool _isFavorite;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.asset.isFavorite;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () {
            if (!mounted) return;
            Navigator.pop(context);
          },
        ),
        actions: [
          if (widget.isPicker)
            TextButton(
              onPressed: () {
                if (!mounted) return;
                Navigator.pop(context, widget.asset);
              },
              child: const Text(
                'SELECT',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          if (!widget.isPicker) ...[
            IconButton(
              icon: Icon(
                _isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: _isFavorite ? Colors.redAccent : Colors.white,
              ),
              onPressed: () {
                setState(() {
                  _isFavorite = !_isFavorite;
                  widget.onFavoriteChanged(_isFavorite);
                });
              },
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
              ),
              onPressed: _showDeleteConfirm,
            ),
          ],
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, color: Colors.white),
            onPressed: _showDetailsSheet,
          ),
        ],
      ),
      body: Center(
        child: Hero(
          tag: 'asset_${widget.asset.id}',
          child: InteractiveViewer(
            panEnabled: true,
            minScale: 0.5,
            maxScale: 4.0,
            child: widget.asset.type == 'video'
                ? VideoPlayerPreview(videoPath: widget.asset.imageUrl)
                : (widget.asset.imageUrl.startsWith('http')
                      ? Image.network(
                          widget.asset.imageUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.broken_image,
                                color: Colors.white54,
                                size: 64,
                              ),
                        )
                      : Image.file(
                          File(widget.asset.imageUrl),
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.broken_image,
                                color: Colors.white54,
                                size: 64,
                              ),
                        )),
          ),
        ),
      ),
    );
  }

  void _showDeleteConfirm() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => AlertDialog(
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
          'Delete asset?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 360),
          child: Text(
            'Are you sure you want to delete this asset? This action cannot be undone.',
            style: TextStyle(fontSize: context.sp(13.5)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (!mounted) return;
              Navigator.pop(context);
            },
            child: Text(
              'Cancel',
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.65),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () {
              if (!mounted) return;
              Navigator.pop(context);
              widget.onDelete();
            },
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showDetailsSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(
            context,
            maxWidth: 540,
            maxHeightFraction: 0.75,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(20),
              vertical: context.dp(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Asset Information',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: context.sp(17),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: context.dp(14)),
                _buildDetailRow('Name', widget.asset.title),
                _buildDetailRow('Type', widget.asset.type.toUpperCase()),
                _buildDetailRow('Category', widget.asset.category),
                _buildDetailRow('Size', widget.asset.size),
                _buildDetailRow(
                  'Date Added',
                  '${widget.asset.date.day}/${widget.asset.date.month}/${widget.asset.date.year}',
                ),
                SizedBox(height: context.dp(6)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.dp(6)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: colorScheme.onSurface.withValues(alpha: 0.55),
              fontSize: context.sp(13),
            ),
          ),
          SizedBox(width: context.dp(12)),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: colorScheme.onSurface,
                fontSize: context.sp(13),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Stateful helper widget to play video inside full screen preview
class VideoPlayerPreview extends StatefulWidget {
  final String videoPath;
  const VideoPlayerPreview({super.key, required this.videoPath});

  @override
  State<VideoPlayerPreview> createState() => _VideoPlayerPreviewState();
}

class _VideoPlayerPreviewState extends State<VideoPlayerPreview> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initializeController();
  }

  void _initializeController() async {
    if (widget.videoPath.startsWith('http')) {
      _controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoPath),
      );
    } else {
      _controller = VideoPlayerController.file(File(widget.videoPath));
    }

    try {
      await _controller!.initialize();
      _controller!.play();
      _controller!.setLooping(true);
      if (context.mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('Error initializing preview controller: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitialized && _controller != null) {
      return Center(
        child: AspectRatio(
          aspectRatio: _controller!.value.aspectRatio,
          child: VideoPlayer(_controller!),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator(color: Colors.white));
  }
}
