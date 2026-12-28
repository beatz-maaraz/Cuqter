import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Holds the compressed JPEG profile photo (and optional thumbnail) produced by
/// [ProfileImageService]. Call [cleanup] in a `finally` block after uploading
/// to remove temporary files.
class ProcessedProfileImage {
  final File? fullFile;
  final File? thumbnailFile;
  final Uint8List fullBytes;
  final Uint8List? thumbnailBytes;
  final List<File> _tempFiles;

  ProcessedProfileImage({
    required this.fullFile,
    required this.fullBytes,
    this.thumbnailFile,
    this.thumbnailBytes,
    List<File> tempFiles = const [],
  }) : _tempFiles = tempFiles;

  /// Deletes temporary files created during cropping/compression.
  Future<void> cleanup() async {
    if (kIsWeb) return;
    for (final file in _tempFiles) {
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }
}

/// Result of uploading a profile or group picture to Cloudinary.
class ProfileImageUploadResult {
  final String url;
  final String publicId;
  final String? thumbnailUrl;
  final String? thumbnailPublicId;

  const ProfileImageUploadResult({
    required this.url,
    required this.publicId,
    this.thumbnailUrl,
    this.thumbnailPublicId,
  });
}

/// User-friendly error thrown when permission is denied or upload fails.
class ProfileImageException implements Exception {
  final String message;
  const ProfileImageException(this.message);

  @override
  String toString() => message;
}

/// Shared service for WhatsApp-style 1:1 square cropping, JPEG compression,
/// and Cloudinary upload for both **User Profile** and **Group Profile** photos.
class ProfileImageService {
  ProfileImageService._();

  static final ImagePicker _picker = ImagePicker();

  /// WhatsApp-balanced defaults (~40–100 KB JPEG output).
  static const int fullMaxDimension = 640;
  static const int fullQuality = 78;
  static const int thumbnailMaxDimension = 150;
  static const int thumbnailQuality = 72;

  /// Picks an image from [source] (Gallery or Camera).
  /// Returns `null` if the user cancels.
  /// Throws [ProfileImageException] if permission is denied.
  static Future<XFile?> pickImage(ImageSource source) async {
    try {
      return await _picker.pickImage(source: source, imageQuality: 100);
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      if (code.contains('denied') || code.contains('access')) {
        throw ProfileImageException(
          source == ImageSource.camera
              ? 'Camera permission denied. Please allow camera access in Settings.'
              : 'Photo library permission denied. Please allow access in Settings.',
        );
      }
      throw ProfileImageException(e.message ?? 'Could not open image picker.');
    }
  }

  /// Opens the native 1:1 locked square/circle crop UI styled to match Cuqter's
  /// monochrome theme. Returns `null` if the user cancels cropping.
  static Future<CroppedFile?> cropSquare(
    BuildContext context,
    String sourcePath, {
    String title = 'Crop Profile Photo',
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final toolbarBg = AppColors.primaryBg(isDark);
    final fg = AppColors.textMain(isDark);
    final cardBg = AppColors.surfaceCard(isDark);

    try {
      return await ImageCropper().cropImage(
        sourcePath: sourcePath,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 92,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: title,
            toolbarColor: toolbarBg,
            toolbarWidgetColor: fg,
            backgroundColor: toolbarBg,
            activeControlsWidgetColor: fg,
            dimmedLayerColor: Colors.black.withValues(alpha: 0.72),
            cropFrameColor: fg,
            cropGridColor: fg.withValues(alpha: 0.35),
            statusBarLight: !isDark,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
            hideBottomControls: false,
            showCropGrid: true,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: title,
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            aspectRatioPickerButtonHidden: true,
            rotateButtonsHidden: false,
            cropStyle: CropStyle.circle,
            doneButtonTitle: 'Done',
            cancelButtonTitle: 'Cancel',
          ),
          WebUiSettings(
            context: context,
            presentStyle: WebPresentStyle.dialog,
            size: const CropperSize(width: 420, height: 420),
            viewMode: WebViewMode.mode_1,
            dragMode: WebDragMode.move,
            initialAspectRatio: 1,
            customDialogBuilder: (cropper, initCropper, crop, rotate, scale) {
              return _WebCropperDialog(
                title: title,
                cardBg: cardBg,
                fg: fg,
                cropper: cropper,
                initCropper: initCropper,
                crop: crop,
              );
            },
          ),
        ],
      );
    } on PlatformException catch (e) {
      throw ProfileImageException(e.message ?? 'Failed to crop image.');
    }
  }

  /// Compresses an image file to WhatsApp-quality JPEG:
  /// - Auto-corrects EXIF orientation
  /// - Strips unnecessary EXIF/metadata (`keepExif: false`)
  /// - Max dimensions: [maxSize]x[maxSize]
  /// - Quality: [quality] (default 78%)
  static Future<({File file, Uint8List bytes})> compressToJpeg(
    String sourcePath, {
    int maxSize = fullMaxDimension,
    int quality = fullQuality,
    String suffix = 'full',
  }) async {
    final tempDir = await getTemporaryDirectory();
    final targetPath =
        '${tempDir.path}/cuqter_profile_${suffix}_${DateTime.now().microsecondsSinceEpoch}.jpg';

    final XFile? compressed = await FlutterImageCompress.compressAndGetFile(
      sourcePath,
      targetPath,
      minWidth: maxSize,
      minHeight: maxSize,
      quality: quality,
      format: CompressFormat.jpeg,
      autoCorrectionAngle: true,
      keepExif: false,
    );

    if (compressed == null) {
      throw const ProfileImageException('Could not compress selected image.');
    }

    final file = File(compressed.path);
    final bytes = await file.readAsBytes();
    return (file: file, bytes: bytes);
  }

  /// Compresses raw image bytes (web-safe fallback) to WhatsApp-quality JPEG.
  static Future<Uint8List> compressBytesToJpeg(
    Uint8List sourceBytes, {
    int maxSize = fullMaxDimension,
    int quality = fullQuality,
  }) async {
    final compressed = await FlutterImageCompress.compressWithList(
      sourceBytes,
      minWidth: maxSize,
      minHeight: maxSize,
      quality: quality,
      format: CompressFormat.jpeg,
      autoCorrectionAngle: true,
      keepExif: false,
    );
    return Uint8List.fromList(compressed);
  }

  /// Full flow from [ImageSource]: pick → 1:1 crop → compress (640px + optional
  /// 150px thumbnail). Returns `null` if the user cancels picking or cropping.
  static Future<ProcessedProfileImage?> pickCropAndCompress(
    BuildContext context, {
    required ImageSource source,
    String cropTitle = 'Crop Profile Photo',
    bool includeThumbnail = true,
  }) async {
    final picked = await pickImage(source);
    if (picked == null || !context.mounted) return null;

    return cropAndCompressPath(
      context,
      picked.path,
      cropTitle: cropTitle,
      includeThumbnail: includeThumbnail,
    );
  }

  /// Crops and compresses an already-selected local image file path (ideal for
  /// integrating with `CustomCameraScreen` or `AssetManagerScreen`).
  /// Returns `null` if the user cancels cropping.
  static Future<ProcessedProfileImage?> cropAndCompressPath(
    BuildContext context,
    String sourcePath, {
    String cropTitle = 'Crop Profile Photo',
    bool includeThumbnail = true,
  }) async {
    final cropped = await cropSquare(context, sourcePath, title: cropTitle);
    if (cropped == null) return null;

    if (kIsWeb) {
      final rawBytes = await cropped.readAsBytes();
      final fullBytes = await compressBytesToJpeg(rawBytes);
      final thumbBytes = includeThumbnail
          ? await compressBytesToJpeg(
              rawBytes,
              maxSize: thumbnailMaxDimension,
              quality: thumbnailQuality,
            )
          : null;
      return ProcessedProfileImage(
        fullFile: null,
        fullBytes: fullBytes,
        thumbnailBytes: thumbBytes,
      );
    }

    final tempFiles = <File>[File(cropped.path)];
    final full = await compressToJpeg(
      cropped.path,
      maxSize: fullMaxDimension,
      quality: fullQuality,
      suffix: 'full',
    );
    tempFiles.add(full.file);

    File? thumbFile;
    Uint8List? thumbBytes;
    if (includeThumbnail) {
      final thumb = await compressToJpeg(
        cropped.path,
        maxSize: thumbnailMaxDimension,
        quality: thumbnailQuality,
        suffix: 'thumb',
      );
      thumbFile = thumb.file;
      thumbBytes = thumb.bytes;
      tempFiles.add(thumb.file);
    }

    return ProcessedProfileImage(
      fullFile: full.file,
      fullBytes: full.bytes,
      thumbnailFile: thumbFile,
      thumbnailBytes: thumbBytes,
      tempFiles: tempFiles,
    );
  }

  /// Uploads a processed **user profile picture** to Cloudinary under:
  /// `profile_images/users/{uid}/profile.jpg`
  /// (and optional `profile_thumb.jpg`), evicts [previousUrl] from cache, and
  /// optionally updates `users/{uid}` in Firestore immediately.
  static Future<ProfileImageUploadResult> uploadUserProfileImage({
    required String uid,
    required ProcessedProfileImage image,
    String? previousUrl,
    bool updateFirestore = true,
  }) async {
    final folderPath = 'profile_images/users/$uid';
    final result = await _uploadToCloudinary(
      folderPath: folderPath,
      fileName: 'profile.jpg',
      thumbnailFileName: 'profile_thumb.jpg',
      image: image,
    );

    if (previousUrl != null && previousUrl.isNotEmpty) {
      await _evictCache(previousUrl);
    }

    if (updateFirestore && uid.isNotEmpty) {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'photoUrl': result.url,
        'photoPic': result.url,
        'cloudinary_public_id': result.publicId,
        if (result.thumbnailUrl != null) 'photoThumbUrl': result.thumbnailUrl,
        'photoUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    return result;
  }

  /// Uploads a processed **group profile picture** to Cloudinary under:
  /// `profile_images/groups/{groupId}/group.jpg`
  /// (and optional `group_thumb.jpg`), evicts [previousUrl] from cache, and
  /// optionally updates `groups/{groupId}` in Firestore immediately.
  static Future<ProfileImageUploadResult> uploadGroupProfileImage({
    required String groupId,
    required ProcessedProfileImage image,
    String? previousUrl,
    bool updateFirestore = true,
  }) async {
    final folderPath = 'profile_images/groups/$groupId';
    final result = await _uploadToCloudinary(
      folderPath: folderPath,
      fileName: 'group.jpg',
      thumbnailFileName: 'group_thumb.jpg',
      image: image,
    );

    if (previousUrl != null && previousUrl.isNotEmpty) {
      await _evictCache(previousUrl);
    }

    if (updateFirestore && groupId.isNotEmpty) {
      await FirebaseFirestore.instance.collection('groups').doc(groupId).set({
        'photoUrl': result.url,
        'cloudinary_public_id': result.publicId,
        if (result.thumbnailUrl != null) 'photoThumbUrl': result.thumbnailUrl,
        'photoUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    return result;
  }

  static Future<ProfileImageUploadResult> _uploadToCloudinary({
    required String folderPath,
    required String fileName,
    required String thumbnailFileName,
    required ProcessedProfileImage image,
  }) async {
    final upload = await CloudinaryService.uploadFile(
      fileBytes: image.fullBytes,
      filePath: image.fullFile?.path,
      folderPath: folderPath,
      fileName: fileName,
      resourceType: 'image',
    );

    if (upload == null ||
        upload['url'] == null ||
        upload['public_id'] == null) {
      throw const ProfileImageException(
        'Failed to upload image. Please check your connection and try again.',
      );
    }

    final bust = DateTime.now().millisecondsSinceEpoch;
    final urlWithCacheBust = _appendCacheBust(upload['url']!, bust);

    String? thumbUrl;
    String? thumbPublicId;
    if (image.thumbnailBytes != null) {
      final thumbUpload = await CloudinaryService.uploadFile(
        fileBytes: image.thumbnailBytes,
        filePath: image.thumbnailFile?.path,
        folderPath: folderPath,
        fileName: thumbnailFileName,
        resourceType: 'image',
      );
      if (thumbUpload != null && thumbUpload['url'] != null) {
        thumbUrl = _appendCacheBust(thumbUpload['url']!, bust);
        thumbPublicId = thumbUpload['public_id'];
      }
    }

    return ProfileImageUploadResult(
      url: urlWithCacheBust,
      publicId: upload['public_id']!,
      thumbnailUrl: thumbUrl,
      thumbnailPublicId: thumbPublicId,
    );
  }

  static String _appendCacheBust(String url, int timestamp) {
    final separator = url.contains('?') ? '&' : '?';
    return '$url${separator}v=$timestamp';
  }

  static Future<void> _evictCache(String url) async {
    try {
      await CachedNetworkImage.evictFromCache(url);
    } catch (_) {}
  }
}

class _WebCropperDialog extends StatefulWidget {
  final String title;
  final Color cardBg;
  final Color fg;
  final Widget cropper;
  final void Function() initCropper;
  final Future<String?> Function() crop;

  const _WebCropperDialog({
    required this.title,
    required this.cardBg,
    required this.fg,
    required this.cropper,
    required this.initCropper,
    required this.crop,
  });

  @override
  State<_WebCropperDialog> createState() => _WebCropperDialogState();
}

class _WebCropperDialogState extends State<_WebCropperDialog> {
  bool _isCropping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.initCropper();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return AlertDialog(
      backgroundColor: widget.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        widget.title,
        style: TextStyle(
          color: widget.fg,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(width: 360, height: 360, child: widget.cropper),
      actions: [
        TextButton(
          onPressed: _isCropping ? null : () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: widget.fg)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.fg,
            foregroundColor: inverseFg,
          ),
          onPressed: _isCropping
              ? null
              : () async {
                  setState(() => _isCropping = true);
                  try {
                    final result = await widget.crop();
                    if (context.mounted) Navigator.of(context).pop(result);
                  } finally {
                    if (mounted) setState(() => _isCropping = false);
                  }
                },
          child: _isCropping
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: inverseFg,
                  ),
                )
              : const Text('Crop'),
        ),
      ],
    );
  }
}
