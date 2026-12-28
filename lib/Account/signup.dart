import 'dart:ui';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/services/profile_image_service.dart';
import 'package:cuqter/utils/picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cuqter/Screen/media/camera_screen.dart';
import 'package:cuqter/media.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Account/login.dart';
import 'package:cuqter/Screen/home/post_login_loading_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/google_logo_icon.dart';

class Sighuppage extends StatefulWidget {
  const Sighuppage({super.key});

  @override
  State<Sighuppage> createState() => _SighuppageState();
}

class _SighuppageState extends State<Sighuppage> {
  TextEditingController nameController = TextEditingController();
  TextEditingController usernameController = TextEditingController();
  TextEditingController emailController = TextEditingController();
  TextEditingController passwordController = TextEditingController();
  bool isPasswordVisible = false;
  int _currentStep = 0;
  int _stepDirection = 1;

  String _selectedProfilePic = '';
  String? _cloudinaryPublicId;
  bool _isLoading = false;

  @override
  void dispose() {
    nameController.dispose();
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> signUpUser() async {
    final String usernameRaw = usernameController.text;
    if (nameController.text.trim().isEmpty ||
        usernameRaw.trim().isEmpty ||
        emailController.text.trim().isEmpty ||
        passwordController.text.trim().isEmpty) {
      showSnackBar('Please enter all the fields', context);
      return;
    }

    if (usernameRaw.contains(' ')) {
      showSnackBar('Spaces are not allowed in username', context);
      return;
    }

    final RegExp usernameRegex = RegExp(r'^[a-zA-Z0-9._]+$');
    if (!usernameRegex.hasMatch(usernameRaw.trim())) {
      showSnackBar(
        'Username can only contain letters, numbers, underscores, and dots',
        context,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    String res = await AuthMethod().signUpUser(
      name: nameController.text.trim(),
      username: usernameController.text.trim(),
      email: emailController.text.trim(),
      password: passwordController.text.trim(),
      profilepic: _selectedProfilePic,
      cloudinaryPublicId: _cloudinaryPublicId,
    );

    if (res == 'success') {
      // Cache details locally for instant loading
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'cached_profile_name',
          nameController.text.trim(),
        );
        await prefs.setString(
          'cached_profile_username',
          usernameController.text.trim(),
        );
        await prefs.setString('cached_profile_bio', '');
        await prefs.setString('cached_profile_pic', _selectedProfilePic);
        if (_cloudinaryPublicId != null) {
          await prefs.setString(
            'cached_cloudinary_public_id',
            _cloudinaryPublicId!,
          );
        }
      } catch (e) {
        debugPrint('Error caching signup details: $e');
      }

      if (mounted) {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) {
          SessionService().recordLoginSession(currentUser.uid);
        }
        showSnackBar('Account created successfully', context);
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (context) => const PostLoginLoadingScreen(),
          ),
          (route) => false,
        );
      }
    } else {
      if (mounted) {
        showSnackBar(res, context);
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void signUpWithGoogle() async {
    setState(() {
      _isLoading = true;
    });

    String res = await AuthMethod().signInWithGoogle();

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
      if (res == 'success') {
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null) {
          SessionService().recordLoginSession(currentUser.uid);
        }
        showSnackBar('Account connected with Google successfully', context);
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (context) => const PostLoginLoadingScreen(),
          ),
          (route) => false,
        );
      } else if (res != 'cancelled') {
        showSnackBar(res, context);
      }
    }
  }

  void _removeProfilePicture() {
    setState(() {
      _selectedProfilePic = '';
      if (_cloudinaryPublicId != null) {
        CloudinaryService.deleteMedia(_cloudinaryPublicId!);
        _cloudinaryPublicId = null;
      }
    });
    showSnackBar('Profile picture removed', context);
  }

  Widget _buildChooseOptionItem(
    BuildContext sheetContext, {
    required dynamic icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final textPrimary = AppColors.textMain(isDark);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: sheetContext.dp(50),
              height: sheetContext.dp(50),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurface(isDark),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.modalBorder(isDark),
                  width: 1.2,
                ),
              ),
              child: Center(
                child: huge.HugeIcon(
                  icon: icon,
                  color: textPrimary,
                  size: sheetContext.dp(22),
                ),
              ),
            ),
            SizedBox(height: sheetContext.dp(6)),
            Text(
              label,
              style: TextStyle(
                fontSize: sheetContext.sp(12),
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
          ],
        ),
      ),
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
        // Mobile own native gallery / Google Photos / Files app
        final XFile? file = await ProfileImageService.pickImage(
          ImageSource.gallery,
        );
        pickedPath = file?.path;
      } else {
        // Internal App Gallery (AssetManagerScreen)
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final sheetHeight = (MediaQuery.sizeOf(context).height * 0.78).clamp(
          360.0,
          700.0,
        );
        final result = await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: AppColors.modalScrim(isDark),
          constraints: const BoxConstraints(maxWidth: 680),
          builder: (context) => SizedBox(
            height: sheetHeight,
            child: const AssetManagerScreen(
              isPicker: true,
              onlyImages: true,
              initialTab: 'Images',
            ),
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
        includeThumbnail: false,
      );
      if (processed == null || !mounted) return;

      setState(() {
        _isLoading = true;
      });

      final uploadResult = await CloudinaryService.uploadImage(
        processed.fullBytes,
      );
      if (uploadResult != null) {
        final String newUrl = uploadResult['url']!;
        final String newPublicId = uploadResult['public_id']!;
        String? oldPublicId = _cloudinaryPublicId;

        setState(() {
          _selectedProfilePic = newUrl;
          _cloudinaryPublicId = newPublicId;
        });

        // Delete old picture if it existed
        if (oldPublicId != null && oldPublicId.isNotEmpty) {
          await CloudinaryService.deleteMedia(oldPublicId);
        }

        if (mounted) {
          showSnackBar('Profile picture uploaded successfully!', context);
        }
      } else {
        if (mounted) {
          showSnackBar('Failed to upload image to Cloudinary.', context);
        }
      }
    } on ProfileImageException catch (e) {
      if (mounted) {
        showSnackBar(e.message, context);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar('Error: $e', context);
      }
    } finally {
      await processed?.cleanup();
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showProfilePicPicker() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBounds = Responsive.dialogConstraints(
      context,
      maxWidth: 520,
      maxHeightFraction: 0.75,
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      constraints: BoxConstraints(maxWidth: dialogBounds.maxWidth),
      isScrollControlled: true,
      builder: (sheetContext) {
        final sheetDark = Theme.of(sheetContext).brightness == Brightness.dark;
        final textPrimary = AppColors.textMain(sheetDark);
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: dialogBounds,
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.modalSurface(sheetDark),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(sheetContext.dp(24)),
                ),
                border: Border.all(
                  color: AppColors.modalBorder(sheetDark),
                  width: 1.25,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: sheetDark ? 0.55 : 0.18,
                    ),
                    blurRadius: 24,
                    spreadRadius: 1,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              padding: EdgeInsets.fromLTRB(
                sheetContext.dp(20),
                sheetContext.dp(10),
                sheetContext.dp(20),
                sheetContext.dp(20),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: sheetContext.dp(36),
                        height: sheetContext.dp(4),
                        decoration: BoxDecoration(
                          color: AppColors.dividerColor(sheetDark),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    SizedBox(height: sheetContext.dp(12)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Choose photo',
                          style: TextStyle(
                            fontSize: sheetContext.sp(18),
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        if (_selectedProfilePic.isNotEmpty)
                          IconButton(
                            tooltip: 'Remove profile picture',
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _removeProfilePicture();
                            },
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedDelete02,
                              color: AppColors.errorFailed,
                              size: sheetContext.dp(20),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: sheetContext.dp(16)),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        spacing: sheetContext.dp(20),
                        runSpacing: sheetContext.dp(14),
                        children: [
                          _buildChooseOptionItem(
                            sheetContext,
                            icon: huge.HugeIcons.strokeRoundedCamera01,
                            label: 'Camera',
                            isDark: sheetDark,
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _pickAndUploadCustomImage(ImageSource.camera);
                            },
                          ),
                          _buildChooseOptionItem(
                            sheetContext,
                            icon: huge.HugeIcons.strokeRoundedImage01,
                            label: 'Gallery',
                            isDark: sheetDark,
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _pickAndUploadCustomImage(ImageSource.gallery);
                            },
                          ),
                          _buildChooseOptionItem(
                            sheetContext,
                            icon: huge.HugeIcons.strokeRoundedFolder01,
                            label: 'Other',
                            isDark: sheetDark,
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _pickAndUploadCustomImage(
                                ImageSource.gallery,
                                isNativePicker: true,
                              );
                            },
                          ),
                        ],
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

  void _nextStep() {
    if (_currentStep == 0) {
      final email = emailController.text.trim();
      final password = passwordController.text.trim();
      if (email.isEmpty || password.isEmpty) {
        showSnackBar('Please enter your email and password', context);
        return;
      }
      if (!email.contains('@') || !email.contains('.')) {
        showSnackBar('Please enter a valid email address', context);
        return;
      }
      if (password.length < 6) {
        showSnackBar('Password must be at least 6 characters', context);
        return;
      }

      // Auto-suggest username from email prefix before '@'
      if (email.contains('@')) {
        final emailPrefix = email
            .split('@')
            .first
            .trim()
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-zA-Z0-9._]'), '');
        if (emailPrefix.isNotEmpty && usernameController.text.trim().isEmpty) {
          usernameController.text = emailPrefix;
        }
      }

      HapticFeedback.selectionClick();
      setState(() {
        _stepDirection = 1;
        _currentStep = 1;
      });
    } else if (_currentStep == 1) {
      final username = usernameController.text.trim();
      if (username.isEmpty) {
        showSnackBar('Please choose a username', context);
        return;
      }
      if (username.contains(' ')) {
        showSnackBar('Spaces are not allowed in username', context);
        return;
      }
      final RegExp usernameRegex = RegExp(r'^[a-zA-Z0-9._]+$');
      if (!usernameRegex.hasMatch(username)) {
        showSnackBar(
          'Username can only contain letters, numbers, underscores, and dots',
          context,
        );
        return;
      }
      HapticFeedback.selectionClick();
      setState(() {
        _stepDirection = 1;
        _currentStep = 2;
      });
    } else if (_currentStep == 2) {
      if (nameController.text.trim().isEmpty) {
        showSnackBar('Please enter your name', context);
        return;
      }
      HapticFeedback.selectionClick();
      signUpUser();
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      HapticFeedback.selectionClick();
      setState(() {
        _stepDirection = -1;
        _currentStep--;
      });
    }
  }

  List<String> _getUsernameSuggestions() {
    final email = emailController.text.trim();
    if (!email.contains('@')) return [];
    final prefix = email
        .split('@')
        .first
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._]'), '');
    if (prefix.isEmpty) return [];

    final suggestions = <String>{prefix};
    if (prefix.contains('.')) {
      suggestions.add(prefix.replaceAll('.', ''));
      suggestions.add(prefix.replaceAll('.', '_'));
    } else {
      suggestions.add('${prefix}_');
      suggestions.add('${prefix}1');
    }
    return suggestions.take(3).toList();
  }

  InputDecoration _buildInputDecoration(
    BuildContext context, {
    required bool isDark,
    required IconData prefixIcon,
    required String hintText,
    Widget? suffixIcon,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textSecondary = AppColors.textMuted(isDark);
    final borderColor = AppColors.dividerColor(isDark);
    return InputDecoration(
      prefixIcon: Icon(prefixIcon, size: context.dp(20), color: textSecondary),
      prefixIconConstraints: BoxConstraints(
        minWidth: context.dp(42),
        minHeight: context.dp(40),
      ),
      suffixIcon: suffixIcon,
      suffixIconConstraints: BoxConstraints(
        minWidth: context.dp(42),
        minHeight: context.dp(40),
      ),
      hintText: hintText,
      hintStyle: TextStyle(
        fontSize: context.sp(14),
        color: textSecondary.withValues(alpha: 0.65),
      ),
      filled: true,
      fillColor: AppColors.elevatedSurface(isDark),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(16),
        vertical: context.dp(13),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(context.dp(24)),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(context.dp(24)),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(context.dp(24)),
        borderSide: BorderSide(color: colorScheme.primary, width: 1.4),
      ),
    );
  }

  Widget _buildStepContent(BuildContext context, bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;
    final textPrimary = AppColors.textMain(isDark);
    final textSecondary = AppColors.textMuted(isDark);
    final borderColor = AppColors.dividerColor(isDark);
    final fieldFill = AppColors.elevatedSurface(isDark);

    switch (_currentStep) {
      case 0:
        return KeyedSubtree(
          key: const ValueKey(0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'EMAIL',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: textSecondary,
                ),
              ),
              SizedBox(height: context.dp(6)),
              TextField(
                controller: emailController,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                style: TextStyle(
                  color: textPrimary,
                  fontSize: context.sp(14.5),
                ),
                decoration: _buildInputDecoration(
                  context,
                  isDark: isDark,
                  prefixIcon: Icons.mail_outline_rounded,
                  hintText: 'hello@example.com',
                ),
              ),
              SizedBox(height: context.dp(16)),
              Text(
                'PASSWORD',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: textSecondary,
                ),
              ),
              SizedBox(height: context.dp(6)),
              TextField(
                controller: passwordController,
                obscureText: !isPasswordVisible,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) {
                  if (!_isLoading) _nextStep();
                },
                style: TextStyle(
                  color: textPrimary,
                  fontSize: context.sp(14.5),
                ),
                decoration: _buildInputDecoration(
                  context,
                  isDark: isDark,
                  prefixIcon: Icons.lock_outline_rounded,
                  hintText: '••••••••',
                  suffixIcon: IconButton(
                    icon: Icon(
                      isPasswordVisible
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: context.dp(20),
                      color: textSecondary,
                    ),
                    onPressed: () {
                      setState(() {
                        isPasswordVisible = !isPasswordVisible;
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
        );

      case 1:
        return KeyedSubtree(
          key: const ValueKey(1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'USERNAME',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: textSecondary,
                ),
              ),
              SizedBox(height: context.dp(6)),
              TextField(
                controller: usernameController,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newUsername],
                onSubmitted: (_) => _nextStep(),
                style: TextStyle(
                  color: textPrimary,
                  fontSize: context.sp(14.5),
                ),
                decoration: _buildInputDecoration(
                  context,
                  isDark: isDark,
                  prefixIcon: Icons.alternate_email_rounded,
                  hintText: 'johndoe',
                ),
              ),
              Builder(
                builder: (context) {
                  final suggestions = _getUsernameSuggestions();
                  if (suggestions.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: EdgeInsets.only(top: context.dp(10)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: context.dp(13),
                              color: textPrimary,
                            ),
                            SizedBox(width: context.dp(4)),
                            Flexible(
                              child: Text(
                                'Suggested from your email:',
                                style: TextStyle(
                                  fontSize: context.sp(11),
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: context.dp(6)),
                        Wrap(
                          spacing: context.dp(8),
                          runSpacing: context.dp(6),
                          children: suggestions.map((sug) {
                            final isSelected =
                                usernameController.text.trim() == sug;
                            return MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  setState(() {
                                    usernameController.text = sug;
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(10),
                                    vertical: context.dp(5),
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? colorScheme.primary
                                        : fieldFill,
                                    borderRadius: BorderRadius.circular(
                                      context.dp(16),
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? colorScheme.primary
                                          : borderColor,
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    '@$sug',
                                    style: TextStyle(
                                      fontSize: context.sp(12),
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? colorScheme.onPrimary
                                          : textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  );
                },
              ),
              SizedBox(height: context.dp(10)),
              Text(
                'Your friends will use this username to find and chat with you.',
                style: TextStyle(
                  fontSize: context.sp(12),
                  color: textSecondary,
                ),
              ),
            ],
          ),
        );

      case 2:
      default:
        return KeyedSubtree(
          key: const ValueKey(2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showProfilePicPicker,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          padding: EdgeInsets.all(context.dp(2.5)),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colorScheme.primary,
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: context.dp(42),
                            backgroundColor: fieldFill,
                            backgroundImage: _selectedProfilePic.isNotEmpty
                                ? (_selectedProfilePic.startsWith('http')
                                      ? ResizeImage(
                                          CachedNetworkImageProvider(
                                            _selectedProfilePic,
                                          ),
                                          width: 256,
                                          height: 256,
                                        )
                                      : AssetImage(_selectedProfilePic)
                                            as ImageProvider)
                                : null,
                            onBackgroundImageError:
                                _selectedProfilePic.isNotEmpty
                                ? (_, _) {}
                                : null,
                            child: _selectedProfilePic.isEmpty
                                ? Icon(
                                    Icons.person,
                                    size: context.dp(42),
                                    color: textSecondary,
                                  )
                                : null,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: context.dp(2),
                          child: Container(
                            padding: EdgeInsets.all(context.dp(6)),
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.surfaceCard(isDark),
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.camera_alt_rounded,
                              size: context.dp(14),
                              color: colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(height: context.dp(8)),
              Center(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showProfilePicPicker,
                    child: Text(
                      _selectedProfilePic.isNotEmpty
                          ? 'Change profile photo'
                          : 'Tap to choose profile photo',
                      style: TextStyle(
                        fontSize: context.sp(12),
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: context.dp(18)),
              Text(
                'FULL NAME',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: textSecondary,
                ),
              ),
              SizedBox(height: context.dp(6)),
              TextField(
                controller: nameController,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.name],
                onSubmitted: (_) {
                  if (!_isLoading) _nextStep();
                },
                style: TextStyle(
                  color: textPrimary,
                  fontSize: context.sp(14.5),
                ),
                decoration: _buildInputDecoration(
                  context,
                  isDark: isDark,
                  prefixIcon: Icons.person_outline_rounded,
                  hintText: 'John Doe',
                ),
              ),
            ],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final textPrimary = AppColors.textMain(isDark);
    final textSecondary = AppColors.textMuted(isDark);
    final borderColor = AppColors.dividerColor(isDark);
    final fieldFill = AppColors.elevatedSurface(isDark);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: context.clampedTextScaler()),
      child: Scaffold(
        backgroundColor: AppColors.primaryBg(isDark),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const ClampingScrollPhysics(
                    parent: RangeMaintainingScrollPhysics(),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(16),
                    vertical: context.dp(20),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                          (viewportConstraints.maxHeight - context.dp(40))
                              .clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Brand Header
                            Container(
                              padding: EdgeInsets.all(context.dp(10)),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.2,
                                ),
                              ),
                              child: Image.asset(
                                'assets/icon/icon.png',
                                height: context.dp(46),
                                width: context.dp(46),
                                filterQuality: FilterQuality.high,
                                errorBuilder: (context, error, stackTrace) =>
                                    Icon(
                                      Icons.chat_bubble_rounded,
                                      size: context.dp(34),
                                      color: colorScheme.primary,
                                    ),
                              ),
                            ),
                            SizedBox(height: context.dp(10)),
                            Text(
                              'Cuqter',
                              style: TextStyle(
                                fontSize: context.sp(28),
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                                letterSpacing: -0.5,
                              ),
                            ),
                            SizedBox(height: context.dp(4)),
                            Text(
                              'Create your new account',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(13.5),
                                fontWeight: FontWeight.w500,
                                color: textSecondary,
                              ),
                            ),
                            SizedBox(height: context.dp(20)),

                            // Monochrome Card
                            RepaintBoundary(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceCard(isDark),
                                  borderRadius: BorderRadius.circular(
                                    context.dp(22),
                                  ),
                                  border: Border.all(
                                    color: borderColor,
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.45 : 0.07,
                                      ),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                padding: EdgeInsets.all(context.dp(20)),
                                child: AutofillGroup(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Step Indicator Bar
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: List.generate(
                                          3,
                                          (index) => AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 240,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            margin: EdgeInsets.symmetric(
                                              horizontal: context.dp(4),
                                            ),
                                            width: _currentStep == index
                                                ? context.dp(26)
                                                : context.dp(8),
                                            height: context.dp(7),
                                            decoration: BoxDecoration(
                                              color: _currentStep == index
                                                  ? colorScheme.primary
                                                  : (_currentStep > index
                                                        ? textSecondary
                                                              .withValues(
                                                                alpha: 0.65,
                                                              )
                                                        : borderColor),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(4),
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: context.dp(10)),
                                      Center(
                                        child: Text(
                                          _currentStep == 0
                                              ? 'Step 1 of 3: Account Credentials'
                                              : _currentStep == 1
                                              ? 'Step 2 of 3: Choose Username'
                                              : 'Step 3 of 3: Profile Details',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(12),
                                            fontWeight: FontWeight.w600,
                                            color: textSecondary,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: context.dp(18)),

                                      // Dynamic Step Form with directional slide + fade
                                      AnimatedSize(
                                        duration: const Duration(
                                          milliseconds: 240,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        child: ClipRect(
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 240,
                                            ),
                                            switchInCurve: Curves.easeOutCubic,
                                            switchOutCurve: Curves.easeInCubic,
                                            transitionBuilder:
                                                (child, animation) {
                                                  final isIncoming =
                                                      child.key ==
                                                      ValueKey(_currentStep);
                                                  final beginOffset = isIncoming
                                                      ? Offset(
                                                          0.14 * _stepDirection,
                                                          0,
                                                        )
                                                      : Offset(
                                                          -0.14 *
                                                              _stepDirection,
                                                          0,
                                                        );
                                                  return FadeTransition(
                                                    opacity: animation,
                                                    child: SlideTransition(
                                                      position: Tween<Offset>(
                                                        begin: beginOffset,
                                                        end: Offset.zero,
                                                      ).animate(animation),
                                                      child: child,
                                                    ),
                                                  );
                                                },
                                            child: _buildStepContent(
                                              context,
                                              isDark,
                                            ),
                                          ),
                                        ),
                                      ),

                                      SizedBox(height: context.dp(20)),

                                      // Navigation Buttons (Back & Next/Create)
                                      Row(
                                        children: [
                                          if (_currentStep > 0) ...[
                                            Expanded(
                                              child: SizedBox(
                                                height: context.dp(46),
                                                child: OutlinedButton(
                                                  onPressed: _isLoading
                                                      ? null
                                                      : _previousStep,
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor:
                                                        textPrimary,
                                                    side: BorderSide(
                                                      color: borderColor,
                                                      width: 1.2,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            context.dp(24),
                                                          ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'Back',
                                                    style: TextStyle(
                                                      color: textPrimary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: context.sp(
                                                        14.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: context.dp(10)),
                                          ],
                                          Expanded(
                                            flex: _currentStep > 0 ? 2 : 1,
                                            child: SizedBox(
                                              height: context.dp(46),
                                              child: ElevatedButton(
                                                onPressed: _isLoading
                                                    ? null
                                                    : _nextStep,
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      colorScheme.primary,
                                                  foregroundColor:
                                                      colorScheme.onPrimary,
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          context.dp(24),
                                                        ),
                                                  ),
                                                ),
                                                child: _isLoading
                                                    ? SizedBox(
                                                        height: context.dp(20),
                                                        width: context.dp(20),
                                                        child:
                                                            CircularProgressIndicator(
                                                              color: colorScheme
                                                                  .onPrimary,
                                                              strokeWidth: 2.2,
                                                            ),
                                                      )
                                                    : Text(
                                                        _currentStep == 2
                                                            ? 'Create Account'
                                                            : 'Next',
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            15.5,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),

                                      if (_currentStep == 0) ...[
                                        SizedBox(height: context.dp(20)),
                                        // Divider
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Container(
                                                height: 1,
                                                color: borderColor,
                                              ),
                                            ),
                                            Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: context.dp(12),
                                              ),
                                              child: Text(
                                                'OR CONTINUE WITH',
                                                style: TextStyle(
                                                  fontSize: context.sp(10),
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 1.2,
                                                  color: textSecondary,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Container(
                                                height: 1,
                                                color: borderColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                        SizedBox(height: context.dp(16)),

                                        // Google Sign Up
                                        SizedBox(
                                          width: double.infinity,
                                          height: context.dp(46),
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: textPrimary,
                                              backgroundColor:
                                                  AppColors.primaryBg(isDark),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(24),
                                                    ),
                                              ),
                                              side: BorderSide(
                                                color: borderColor,
                                                width: 1.2,
                                              ),
                                            ),
                                            onPressed: _isLoading
                                                ? null
                                                : signUpWithGoogle,
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                GoogleLogoIcon(
                                                  size: context.dp(18),
                                                ),
                                                SizedBox(width: context.dp(10)),
                                                Flexible(
                                                  child: Text(
                                                    'Continue with Google',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: context.sp(
                                                        14.5,
                                                      ),
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: context.dp(20)),

                            // Footer Link
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Already have an account? ',
                                  style: TextStyle(
                                    color: textSecondary,
                                    fontSize: context.sp(13.5),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      if (Navigator.canPop(context)) {
                                        Navigator.pop(context);
                                      } else {
                                        Navigator.pushReplacement(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const Loginpage(),
                                          ),
                                        );
                                      }
                                    },
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: context.dp(4),
                                        vertical: context.dp(4),
                                      ),
                                      child: Text(
                                        'Login',
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.underline,
                                          fontSize: context.sp(13.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
