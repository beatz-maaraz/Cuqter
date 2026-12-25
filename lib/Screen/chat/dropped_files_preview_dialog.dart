import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cross_file/cross_file.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

enum DroppedFileType { image, video, audio, document }

DroppedFileType getDroppedFileType(String nameOrPath) {
  final ext = nameOrPath.split('.').last.toLowerCase();
  if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'].contains(ext)) {
    return DroppedFileType.image;
  }
  if (['mp4', 'mov', 'mkv', 'avi', 'webm', 'flv', '3gp'].contains(ext)) {
    return DroppedFileType.video;
  }
  if (['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac'].contains(ext)) {
    return DroppedFileType.audio;
  }
  return DroppedFileType.document;
}

String formatDroppedFileSize(int bytes) {
  if (bytes <= 0) return '0 B';
  const suffixes = ['B', 'KB', 'MB', 'GB'];
  var i = (bytes > 0) ? (bytes / 1024).floor().toString().length ~/ 3 : 0;
  if (i >= suffixes.length) i = suffixes.length - 1;
  double size = bytes / (1 << (10 * i));
  return '${size.toStringAsFixed(1)} ${suffixes[i]}';
}

/// A compact preview modal matching WhatsApp Desktop's attachment preview.
class DroppedFilesPreviewDialog extends StatefulWidget {
  final List<XFile> files;
  final String contactName;
  final void Function(List<XFile> files, String caption) onSend;

  const DroppedFilesPreviewDialog({
    super.key,
    required this.files,
    required this.contactName,
    required this.onSend,
  });

  @override
  State<DroppedFilesPreviewDialog> createState() =>
      _DroppedFilesPreviewDialogState();
}

class _DroppedFilesPreviewDialogState extends State<DroppedFilesPreviewDialog> {
  late List<XFile> _files;
  int _selectedIndex = 0;
  final TextEditingController _captionController = TextEditingController();
  final Map<String, Uint8List> _bytesCache = {};
  final Map<String, int> _sizeCache = {};
  bool _isLoadingCurrent = false;

  @override
  void initState() {
    super.initState();
    _files = List<XFile>.from(widget.files);
    _loadFileBytes(_selectedIndex);
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _loadFileBytes(int index) async {
    if (index < 0 || index >= _files.length) return;
    final file = _files[index];
    if (_bytesCache.containsKey(file.path) && _sizeCache.containsKey(file.path)) {
      return;
    }

    if (mounted) setState(() => _isLoadingCurrent = true);
    try {
      final bytes = await file.readAsBytes();
      final len = await file.length();
      _bytesCache[file.path] = bytes;
      _sizeCache[file.path] = len;
    } catch (_) {}
    if (mounted) setState(() => _isLoadingCurrent = false);
  }

  void _onSelectFile(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
    });
    _loadFileBytes(index);
  }

  void _onRemoveFile(int index) {
    setState(() {
      _files.removeAt(index);
      if (_selectedIndex >= _files.length) {
        _selectedIndex = _files.length - 1;
      }
    });
    if (_files.isEmpty) {
      Navigator.pop(context);
    } else {
      _loadFileBytes(_selectedIndex);
    }
  }

  void _handleSend() {
    if (_files.isEmpty) return;
    final caption = _captionController.text.trim();
    Navigator.pop(context);
    widget.onSend(_files, caption);
  }

  @override
  Widget build(BuildContext context) {
    if (_files.isEmpty) {
      return const SizedBox.shrink();
    }

    final currentFile = _files[_selectedIndex];
    final fileType = getDroppedFileType(currentFile.name);
    final fileSize = _sizeCache[currentFile.path] ?? 0;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = colorScheme.primary;
    final mutedText = colorScheme.onSurface.withValues(alpha: 0.6);

    return Dialog(
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.dp(20)),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      insetPadding: EdgeInsets.symmetric(
        horizontal: context.dp(16),
        vertical: context.dp(20),
      ),
      child: ConstrainedBox(
        constraints: Responsive.dialogConstraints(
          context,
          maxWidth: 540,
          maxHeightFraction: 0.85,
        ),
        child: Column(
          children: [
            // Header
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(8),
              ),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.dividerColor(isDark),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: mutedText,
                      size: context.dp(22),
                    ),
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.pop(context),
                  ),
                  SizedBox(width: context.dp(6)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Send to ${widget.contactName}',
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: context.sp(15),
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (_files.length > 1)
                          Text(
                            '${_selectedIndex + 1} of ${_files.length} files',
                            style: TextStyle(
                              color: mutedText,
                              fontSize: context.sp(12),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_files.length > 1)
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: colorScheme.error,
                        size: context.dp(20),
                      ),
                      tooltip: 'Remove this file',
                      onPressed: () => _onRemoveFile(_selectedIndex),
                    ),
                ],
              ),
            ),

            // Main Preview Area
            Expanded(
              child: Container(
                color: isDark
                    ? AppColors.darkBackground
                    : AppColors.lightChatListSurface,
                alignment: Alignment.center,
                padding: EdgeInsets.all(context.dp(14)),
                child: _isLoadingCurrent
                    ? Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.primary,
                        ),
                      )
                    : _buildMainPreview(currentFile, fileType, fileSize),
              ),
            ),

            // Thumbnail Carousel (if multiple files dropped)
            if (_files.length > 1)
              Container(
                height: context.dp(64),
                padding: EdgeInsets.symmetric(
                  vertical: context.dp(6),
                  horizontal: context.dp(10),
                ),
                color: isDark
                    ? AppColors.darkChatListSurface
                    : AppColors.lightSurfaceContainerHigh,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _files.length,
                  separatorBuilder: (_, _) => SizedBox(width: context.dp(8)),
                  itemBuilder: (context, index) {
                    final isSelected = index == _selectedIndex;
                    final file = _files[index];
                    final type = getDroppedFileType(file.name);
                    final bytes = _bytesCache[file.path];

                    return GestureDetector(
                      onTap: () => _onSelectFile(index),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: context.dp(50),
                        height: context.dp(50),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(context.dp(10)),
                          border: Border.all(
                            color: isSelected
                                ? primaryColor
                                : AppColors.dividerColor(isDark),
                            width: isSelected ? 2.2 : 1.0,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildThumbnailItem(file, type, bytes),
                      ),
                    );
                  },
                ),
              ),

            // Caption & Send Bar
            Container(
              padding: EdgeInsets.fromLTRB(
                context.dp(12),
                context.dp(10),
                context.dp(12),
                context.dp(12),
              ),
              color: AppColors.modalSurface(isDark),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _captionController,
                      style: TextStyle(
                        color: colorScheme.onSurface,
                        fontSize: context.sp(13.5),
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _handleSend(),
                      decoration: InputDecoration(
                        hintText: 'Add a caption...',
                        hintStyle: TextStyle(
                          color: mutedText,
                          fontSize: context.sp(13.5),
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.6),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: context.dp(14),
                          vertical: context.dp(10),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(context.dp(22)),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(10)),
                  Material(
                    color: primaryColor,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _handleSend,
                      child: Padding(
                        padding: EdgeInsets.all(context.dp(11)),
                        child: Icon(
                          Icons.send_rounded,
                          color: colorScheme.onPrimary,
                          size: context.dp(20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainPreview(
    XFile file,
    DroppedFileType type,
    int sizeBytes,
  ) {
    switch (type) {
      case DroppedFileType.image:
        final bytes = _bytesCache[file.path];
        if (bytes != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(context.dp(12)),
            child: Image.memory(
              bytes,
              cacheWidth: 1080,
              fit: BoxFit.contain,
            ),
          );
        }
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));

      case DroppedFileType.video:
        return _buildFileCard(
          icon: Icons.videocam_rounded,
          iconColor: const Color(0xFFE57373),
          fileName: file.name,
          badgeText: 'VIDEO',
          sizeText: sizeBytes > 0 ? formatDroppedFileSize(sizeBytes) : '',
        );

      case DroppedFileType.audio:
        return _buildFileCard(
          icon: Icons.audiotrack_rounded,
          iconColor: const Color(0xFFFFB74D),
          fileName: file.name,
          badgeText: 'AUDIO',
          sizeText: sizeBytes > 0 ? formatDroppedFileSize(sizeBytes) : '',
        );

      case DroppedFileType.document:
        final isPdf = file.name.toLowerCase().endsWith('.pdf');
        return _buildFileCard(
          icon: isPdf
              ? Icons.picture_as_pdf_rounded
              : Icons.insert_drive_file_rounded,
          iconColor: isPdf ? const Color(0xFFEF5350) : const Color(0xFF64B5F6),
          fileName: file.name,
          badgeText: isPdf ? 'PDF' : 'DOC',
          sizeText: sizeBytes > 0 ? formatDroppedFileSize(sizeBytes) : '',
        );
    }
  }

  Widget _buildFileCard({
    required IconData icon,
    required Color iconColor,
    required String fileName,
    required String badgeText,
    required String sizeText,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        decoration: BoxDecoration(
          color: AppColors.modalSurface(isDark),
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(
            color: AppColors.modalBorder(isDark),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: context.dp(70),
                  height: context.dp(70),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: context.dp(36),
                    color: iconColor,
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(6),
                      vertical: context.dp(2),
                    ),
                    decoration: BoxDecoration(
                      color: iconColor,
                      borderRadius: BorderRadius.circular(context.dp(6)),
                    ),
                    child: Text(
                      badgeText,
                      textScaler: context.clampedTextScaler(maxScale: 1.1),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: context.sp(9),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: context.dp(16)),
            Text(
              fileName,
              style: TextStyle(
                color: colorScheme.onSurface,
                fontSize: context.sp(14.5),
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (sizeText.isNotEmpty) ...[
              SizedBox(height: context.dp(6)),
              Text(
                sizeText,
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.55),
                  fontSize: context.sp(12.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnailItem(
    XFile file,
    DroppedFileType type,
    Uint8List? bytes,
  ) {
    if (type == DroppedFileType.image && bytes != null) {
      return Image.memory(
        bytes,
        cacheWidth: 160,
        filterQuality: FilterQuality.low,
        fit: BoxFit.cover,
      );
    }

    IconData icon;
    Color iconColor;
    switch (type) {
      case DroppedFileType.image:
        icon = Icons.image_rounded;
        iconColor = Colors.purpleAccent;
        break;
      case DroppedFileType.video:
        icon = Icons.videocam_rounded;
        iconColor = const Color(0xFFE57373);
        break;
      case DroppedFileType.audio:
        icon = Icons.audiotrack_rounded;
        iconColor = const Color(0xFFFFB74D);
        break;
      case DroppedFileType.document:
        final isPdf = file.name.toLowerCase().endsWith('.pdf');
        icon = isPdf
            ? Icons.picture_as_pdf_rounded
            : Icons.insert_drive_file_rounded;
        iconColor = isPdf ? const Color(0xFFEF5350) : const Color(0xFF64B5F6);
        break;
    }

    return Center(
      child: Icon(
        icon,
        size: context.dp(22),
        color: iconColor,
      ),
    );
  }
}
