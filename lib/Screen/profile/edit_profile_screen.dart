import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/media/camera_screen.dart';
import 'package:cuqter/media.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/services/profile_image_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EditProfileScreen extends StatefulWidget {
  final String initialName;
  final String initialUsername;
  final String initialBio;
  final String initialProfilePic;
  final String? initialCloudinaryPublicId;

  const EditProfileScreen({
    super.key,
    required this.initialName,
    required this.initialUsername,
    required this.initialBio,
    required this.initialProfilePic,
    this.initialCloudinaryPublicId,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _bioController;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  bool _isCheckingUsername = false;
  bool? _isUsernameAvailable;
  String? _usernameErrorText;
  Timer? _debounceTimer;

  late String _selectedProfilePic;
  String? _currentCloudinaryPublicId;
  late final String _currentUsername;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _usernameController = TextEditingController(text: widget.initialUsername);
    _bioController = TextEditingController(text: widget.initialBio);

    _selectedProfilePic = widget.initialProfilePic;
    _currentCloudinaryPublicId = widget.initialCloudinaryPublicId;
    _currentUsername = widget.initialUsername;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _bioController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  bool get _hasUnsavedChanges {
    return _nameController.text.trim() != widget.initialName ||
        _usernameController.text.trim().toLowerCase() !=
            widget.initialUsername.toLowerCase() ||
        _bioController.text.trim() != widget.initialBio ||
        _selectedProfilePic != widget.initialProfilePic;
  }

  void _onUsernameChanged(String val) {
    setState(() {});
    if (_debounceTimer?.isActive ?? false) {
      _debounceTimer?.cancel();
    }

    if (val.contains(' ')) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = null;
        _usernameErrorText = 'Spaces are not allowed';
      });
      return;
    }

    final trimmed = val.trim().toLowerCase();
    if (trimmed.isEmpty) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = null;
        _usernameErrorText = 'Username cannot be empty';
      });
      return;
    }

    final regExp = RegExp(r'^[a-zA-Z0-9._]+$');
    if (!regExp.hasMatch(trimmed)) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = null;
        _usernameErrorText = 'Only letters, numbers, underscores, and dots';
      });
      return;
    }

    if (trimmed == _currentUsername.toLowerCase()) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = true;
        _usernameErrorText = null;
      });
      return;
    }

    setState(() {
      _isCheckingUsername = true;
      _isUsernameAvailable = null;
      _usernameErrorText = null;
    });

    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      try {
        final query = await _firestore
            .collection('users')
            .where('username', isEqualTo: trimmed)
            .get();

        if (!mounted) return;
        if (_usernameController.text.trim().toLowerCase() != trimmed) {
          return;
        }

        setState(() {
          _isCheckingUsername = false;
          if (query.docs.isNotEmpty) {
            _isUsernameAvailable = false;
            _usernameErrorText = 'Username is already taken';
          } else {
            _isUsernameAvailable = true;
            _usernameErrorText = null;
          }
        });
      } catch (e) {
        if (!mounted) return;
        if (_usernameController.text.trim().toLowerCase() != trimmed) {
          return;
        }
        setState(() {
          _isCheckingUsername = false;
          _usernameErrorText = 'Error checking username';
        });
      }
    });
  }

  Future<void> _saveProfile() async {
    final newUsername = _usernameController.text.trim().toLowerCase();
    final newName = _nameController.text.trim();
    final newBio = _bioController.text.trim();

    final isNameChanged = newName != widget.initialName;
    final isUsernameChanged =
        newUsername != widget.initialUsername.toLowerCase();
    final isBioChanged = newBio != widget.initialBio;
    final isPhotoChanged = _selectedProfilePic != widget.initialProfilePic;

    if (!isNameChanged &&
        !isUsernameChanged &&
        !isBioChanged &&
        !isPhotoChanged) {
      _showSnackBar('No changes to save.', type: SnackBarType.info);
      Navigator.pop(context, false);
      return;
    }

    if (newName.isEmpty) {
      _showSnackBar('Name cannot be empty', isError: true);
      return;
    }

    if (isUsernameChanged &&
        (newUsername.isEmpty ||
            _usernameErrorText != null ||
            _isUsernameAvailable == false)) {
      _showSnackBar(
        _usernameErrorText ?? 'Please enter a valid username',
        isError: true,
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final user = _auth.currentUser;
      if (user == null) throw 'User not authenticated';

      if (isUsernameChanged) {
        final result = await _firestore
            .collection('users')
            .where('username', isEqualTo: newUsername)
            .get();
        if (result.docs.isNotEmpty) {
          throw 'Username is already taken';
        }
      }

      final userUpdates = <String, dynamic>{};
      if (isNameChanged) userUpdates['name'] = newName;
      if (isUsernameChanged) userUpdates['username'] = newUsername;
      if (isBioChanged) userUpdates['bio'] = newBio;
      if (isPhotoChanged) {
        userUpdates['profilepic'] = _selectedProfilePic;
        userUpdates['cloudinary_public_id'] = _currentCloudinaryPublicId;
      }

      if (userUpdates.isNotEmpty) {
        await _firestore.collection('users').doc(user.uid).update(userUpdates);
      }

      final statusUpdates = <String, dynamic>{};
      if (isPhotoChanged) statusUpdates['profilePic'] = _selectedProfilePic;
      if (isUsernameChanged) statusUpdates['username'] = newUsername;

      if (statusUpdates.isNotEmpty) {
        final batch = _firestore.batch();
        final statusesSnapshot = await _firestore
            .collection('statuses')
            .where('uid', isEqualTo: user.uid)
            .get();
        for (final doc in statusesSnapshot.docs) {
          batch.update(doc.reference, statusUpdates);
        }
        await batch.commit();
      }

      final prefs = await SharedPreferences.getInstance();
      if (isNameChanged) await prefs.setString('cached_profile_name', newName);
      if (isUsernameChanged) {
        await prefs.setString('cached_profile_username', newUsername);
      }
      if (isBioChanged) await prefs.setString('cached_profile_bio', newBio);
      if (isPhotoChanged) {
        await prefs.setString('cached_profile_pic', _selectedProfilePic);
        if (_currentCloudinaryPublicId != null) {
          await prefs.setString(
            'cached_cloudinary_public_id',
            _currentCloudinaryPublicId!,
          );
        } else {
          await prefs.remove('cached_cloudinary_public_id');
        }

        if (widget.initialCloudinaryPublicId != null &&
            widget.initialCloudinaryPublicId!.isNotEmpty &&
            widget.initialCloudinaryPublicId != _currentCloudinaryPublicId) {
          await CloudinaryService.deleteMedia(
            widget.initialCloudinaryPublicId!,
          );
        }
      }

      if (mounted) {
        _showSnackBar('Profile updated successfully!');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Failed to update profile: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _showSnackBar(
    String message, {
    bool isError = false,
    SnackBarType? type,
  }) {
    showCustomSnackBar(context, message, isError: isError, type: type);
  }

  void _removeProfilePicture() {
    setState(() {
      _selectedProfilePic = '';
      _currentCloudinaryPublicId = null;
    });
    _showSnackBar(
      'Photo removed from preview. Tap Save Changes to apply.',
      type: SnackBarType.info,
    );
  }

  Future<void> _pickAndUploadCustomImage(
    ImageSource source, {
    bool isNativePicker = false,
  }) async {
    ProcessedProfileImage? processed;
    try {
      String? pickedPath;
      if (source == ImageSource.camera) {
        final result = await Navigator.push<Map<String, dynamic>>(
          context,
          MaterialPageRoute(builder: (context) => const CustomCameraScreen()),
        );
        if (result != null && result['file'] != null) {
          pickedPath = (result['file'] as XFile).path;
        }
      } else if (isNativePicker) {
        final file = await ProfileImageService.pickImage(ImageSource.gallery);
        pickedPath = file?.path;
      } else {
        final result = await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => const AssetManagerScreen(
            isPicker: true,
            onlyImages: true,
            initialTab: 'Images',
          ),
        );
        if (result != null && result is AppAsset) {
          pickedPath = result.imageUrl;
        }
      }

      if (pickedPath == null || !mounted) return;

      processed = await ProfileImageService.cropAndCompressPath(
        context,
        pickedPath,
        cropTitle: 'Crop Profile Photo',
        includeThumbnail: true,
      );
      if (processed == null || !mounted) return;

      setState(() {
        _isUploadingPhoto = true;
      });

      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        final uploadResult = await ProfileImageService.uploadUserProfileImage(
          uid: uid,
          image: processed,
          previousUrl: _selectedProfilePic,
          updateFirestore: false,
        );
        if (!mounted) return;
        setState(() {
          _selectedProfilePic = uploadResult.url;
          _currentCloudinaryPublicId = uploadResult.publicId;
        });
        _showSnackBar('Photo ready! Tap Save Changes to apply.');
      } else {
        final uploadResult = await CloudinaryService.uploadImage(
          processed.fullBytes,
        );
        if (!mounted) return;
        if (uploadResult != null) {
          setState(() {
            _selectedProfilePic = uploadResult['url']!;
            _currentCloudinaryPublicId = uploadResult['public_id']!;
          });
          _showSnackBar('Photo ready! Tap Save Changes to apply.');
        } else {
          _showSnackBar('Failed to upload image to Cloudinary.', isError: true);
        }
      }
    } on ProfileImageException catch (e) {
      if (mounted) {
        _showSnackBar(e.message, isError: true);
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Error selecting photo: $e', isError: true);
      }
    } finally {
      await processed?.cleanup();
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  void _showProfilePicPicker() {
    if (_isUploadingPhoto || _isSaving) return;
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Profile Photo',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (_selectedProfilePic.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _removeProfilePicture();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.error,
                        ),
                        icon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedDelete02,
                          color: colorScheme.error,
                          size: 18,
                        ),
                        label: const Text(
                          'Remove',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _PhotoSourceOption(
                        icon: huge.HugeIcons.strokeRoundedCamera01,
                        label: 'Camera',
                        color: colorScheme.primary,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _pickAndUploadCustomImage(ImageSource.camera);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PhotoSourceOption(
                        icon: huge.HugeIcons.strokeRoundedImage01,
                        label: 'Gallery',
                        color: colorScheme.secondary,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _pickAndUploadCustomImage(ImageSource.gallery);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PhotoSourceOption(
                        icon: huge.HugeIcons.strokeRoundedFolder01,
                        label: 'Files',
                        color: colorScheme.tertiary,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _pickAndUploadCustomImage(
                            ImageSource.gallery,
                            isNativePicker: true,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirmDiscardChanges() async {
    if (!_hasUnsavedChanges) return true;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final shouldDiscard = await showDialog<bool>(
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
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        title: Text(
          'Discard changes?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.w800,
            color: AppColors.textMain(isDark),
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            child: Text(
              'You have unsaved profile edits. Leaving now will discard them.',
              style: TextStyle(
                fontSize: context.sp(13.5),
                color: AppColors.textMuted(isDark),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return shouldDiscard ?? false;
  }

  ImageProvider? _resolveImageProvider(String path) {
    if (path.isEmpty) return null;
    if (path.startsWith('http')) {
      return CachedNetworkImageProvider(path);
    }
    return AssetImage(path);
  }

  InputDecoration _buildInputDecoration({
    required ColorScheme colorScheme,
    required String hintText,
    required dynamic prefixIcon,
    Widget? suffixIcon,
    String? errorText,
    String? helperText,
    Color? helperColor,
    Color? borderColorOverride,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 16,
    ),
  }) {
    final defaultBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color:
            borderColorOverride ??
            colorScheme.outlineVariant.withValues(alpha: 0.8),
      ),
    );

    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: colorScheme.surfaceContainer,
      contentPadding: contentPadding,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 14, right: 10),
        child: huge.HugeIcon(
          icon: prefixIcon,
          color: colorScheme.primary,
          size: 19,
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      suffixIcon: suffixIcon,
      errorText: errorText,
      helperText: helperText,
      helperStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: helperColor ?? colorScheme.onSurfaceVariant,
      ),
      border: defaultBorder,
      enabledBorder: defaultBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: borderColorOverride ?? colorScheme.primary,
          width: 1.6,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colorScheme.error, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colorScheme.error, width: 1.8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final isUsernameValid =
        _usernameErrorText == null &&
        _usernameController.text.trim().isNotEmpty &&
        !(_isUsernameAvailable == false &&
            _usernameController.text.trim().toLowerCase() !=
                _currentUsername.toLowerCase());

    final isSaveDisabled =
        _isSaving ||
        _isUploadingPhoto ||
        _isCheckingUsername ||
        !_hasUnsavedChanges ||
        _nameController.text.trim().isEmpty ||
        !isUsernameValid;

    final currentName = _nameController.text.trim();
    final initials = currentName.isNotEmpty
        ? currentName[0].toUpperCase()
        : '?';

    final showAvailableHelper =
        _usernameErrorText == null &&
        _isUsernameAvailable == true &&
        _usernameController.text.trim().toLowerCase() !=
            _currentUsername.toLowerCase();

    return PopScope(
      canPop: !_hasUnsavedChanges || _isSaving,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final discard = await _confirmDiscardChanges();
        if (discard && mounted) {
          navigator.pop(false);
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () async {
              if (_isSaving) return;
              if (!_hasUnsavedChanges) {
                Navigator.pop(context, false);
                return;
              }
              final navigator = Navigator.of(context);
              final discard = await _confirmDiscardChanges();
              if (discard && mounted) {
                navigator.pop(false);
              }
            },
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                shape: BoxShape.circle,
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                color: colorScheme.onSurface,
                size: 18,
              ),
            ),
          ),
          title: Text(
            'Edit Profile',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(
              parent: RangeMaintainingScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              context.dp(16),
              context.dp(10),
              context.dp(16),
              context.dp(24),
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Avatar Card
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 24,
                        horizontal: 20,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: isDark ? 0.45 : 0.85,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              GestureDetector(
                                onTap: _isUploadingPhoto
                                    ? null
                                    : () {
                                        if (_selectedProfilePic.isNotEmpty) {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  FullScreenProfilePicPage(
                                                    imageUrl:
                                                        _selectedProfilePic,
                                                    heroTag:
                                                        'edit_profile_avatar_hero',
                                                  ),
                                            ),
                                          );
                                        } else {
                                          _showProfilePicPicker();
                                        }
                                      },
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                      width: 2.5,
                                    ),
                                  ),
                                  child: Hero(
                                    tag: 'edit_profile_avatar_hero',
                                    child: CircleAvatar(
                                      radius: 52,
                                      backgroundColor:
                                          colorScheme.primaryContainer,
                                      backgroundImage: _resolveImageProvider(
                                        _selectedProfilePic,
                                      ),
                                      child: _selectedProfilePic.isEmpty
                                          ? Text(
                                              initials,
                                              style: TextStyle(
                                                fontSize: 34,
                                                fontWeight: FontWeight.w800,
                                                color: colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                              if (_isUploadingPhoto)
                                Container(
                                  width: 110,
                                  height: 110,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black.withValues(alpha: 0.45),
                                  ),
                                  child: const Center(
                                    child: SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.8,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Material(
                                  color: colorScheme.primary,
                                  shape: CircleBorder(
                                    side: BorderSide(
                                      color: colorScheme.surfaceContainer,
                                      width: 3,
                                    ),
                                  ),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _isUploadingPhoto
                                        ? null
                                        : _showProfilePicPicker,
                                    child: Tooltip(
                                      message: 'Change profile photo',
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Icon(
                                          Icons.camera_alt_rounded,
                                          size: 16,
                                          color: colorScheme.onPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _isUploadingPhoto
                                    ? null
                                    : _showProfilePicPicker,
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: huge.HugeIcon(
                                  icon: huge.HugeIcons.strokeRoundedCamera01,
                                  color: colorScheme.onSecondaryContainer,
                                  size: 17,
                                ),
                                label: Text(
                                  _isUploadingPhoto
                                      ? 'Uploading...'
                                      : 'Change Photo',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (_selectedProfilePic.isNotEmpty)
                                OutlinedButton.icon(
                                  onPressed: _isUploadingPhoto
                                      ? null
                                      : _removeProfilePicture,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colorScheme.error,
                                    side: BorderSide(
                                      color: colorScheme.error.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: huge.HugeIcon(
                                    icon: huge.HugeIcons.strokeRoundedDelete02,
                                    color: colorScheme.error,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Remove',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Full Name Field
                    _buildSectionHeader(
                      'FULL NAME',
                      huge.HugeIcons.strokeRoundedUser,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameController,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      maxLength: 50,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: _buildInputDecoration(
                        colorScheme: colorScheme,
                        hintText: 'Enter your full name',
                        prefixIcon: huge.HugeIcons.strokeRoundedUser,
                        errorText: _nameController.text.trim().isEmpty
                            ? 'Name cannot be empty'
                            : null,
                        suffixIcon: _nameController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear name',
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () {
                                  _nameController.clear();
                                  setState(() {});
                                },
                              )
                            : null,
                      ).copyWith(counterText: ''),
                    ),

                    const SizedBox(height: 20),

                    // Username Field
                    _buildSectionHeader(
                      'USERNAME',
                      huge.HugeIcons.strokeRoundedAt,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _usernameController,
                      onChanged: _onUsernameChanged,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: _buildInputDecoration(
                        colorScheme: colorScheme,
                        hintText: 'username',
                        prefixIcon: huge.HugeIcons.strokeRoundedAt,
                        errorText: _usernameErrorText,
                        helperText: showAvailableHelper
                            ? 'Username is available'
                            : 'Letters, numbers, underscores, and dots',
                        helperColor: showAvailableHelper
                            ? AppColors.onlineSuccess
                            : colorScheme.onSurfaceVariant,
                        borderColorOverride: showAvailableHelper
                            ? AppColors.onlineSuccess
                            : null,
                        suffixIcon: _isCheckingUsername
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: Padding(
                                  padding: EdgeInsets.all(14),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : (_isUsernameAvailable == true
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.onlineSuccess,
                                      size: 20,
                                    )
                                  : (_isUsernameAvailable == false ||
                                            _usernameErrorText != null
                                        ? Icon(
                                            Icons.error_outline_rounded,
                                            color: colorScheme.error,
                                            size: 20,
                                          )
                                        : null)),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Bio Field
                    _buildSectionHeader(
                      'BIO',
                      huge.HugeIcons.strokeRoundedEdit02,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bioController,
                      onChanged: (_) => setState(() {}),
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 150,
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(fontSize: 14.5, height: 1.45),
                      decoration: _buildInputDecoration(
                        colorScheme: colorScheme,
                        hintText: 'Tell friends a little about yourself...',
                        prefixIcon: huge.HugeIcons.strokeRoundedEdit02,
                        contentPadding: const EdgeInsets.fromLTRB(
                          16,
                          16,
                          16,
                          14,
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),

                    // Primary Save CTA
                    SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        onPressed: isSaveDisabled ? null : _saveProfile,
                        icon: _isSaving
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 20),
                        label: Text(
                          _isSaving ? 'Saving...' : 'Save Changes',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, dynamic icon) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: [
          huge.HugeIcon(icon: icon, color: colorScheme.primary, size: 15),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurfaceVariant,
              letterSpacing: 0.9,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoSourceOption extends StatelessWidget {
  final dynamic icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PhotoSourceOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: huge.HugeIcon(icon: icon, color: color, size: 22),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
