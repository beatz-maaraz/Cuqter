import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:url_launcher/url_launcher.dart';

/// Serialized payload for a shared phone contact message (`type: 'contact'`).
class SharedContactPayload {
  final String name;
  final String phone;

  const SharedContactPayload({required this.name, required this.phone});

  Map<String, dynamic> toJson() => {'name': name.trim(), 'phone': phone.trim()};

  String toJsonString() => jsonEncode(toJson());

  static SharedContactPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final name = decoded['name']?.toString().trim() ?? '';
        final phone = decoded['phone']?.toString().trim() ?? '';
        if (name.isEmpty && phone.isEmpty) return null;
        return SharedContactPayload(
          name: name.isNotEmpty ? name : phone,
          phone: phone,
        );
      }
    } catch (_) {
      // Fallback for plain text "Name|Phone" legacy/manual payloads.
      final parts = trimmed.split('|');
      if (parts.length >= 2) {
        return SharedContactPayload(
          name: parts[0].trim(),
          phone: parts[1].trim(),
        );
      }
    }
    return null;
  }

  String get displayLabel => name.isNotEmpty ? name : phone;
}

/// Serialized payload for a shared Cuqter app user message (`type: 'user'`).
class SharedUserPayload {
  final String uid;
  final String name;
  final String username;
  final String bio;
  final String profilepic;

  const SharedUserPayload({
    required this.uid,
    required this.name,
    required this.username,
    this.bio = '',
    this.profilepic = '',
  });

  Map<String, dynamic> toJson() => {
    'uid': uid.trim(),
    'name': name.trim(),
    'username': username.trim(),
    'bio': bio.trim(),
    'profilepic': profilepic.trim(),
  };

  String toJsonString() => jsonEncode(toJson());

  static SharedUserPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        final uid = decoded['uid']?.toString().trim() ?? '';
        final name = decoded['name']?.toString().trim() ?? '';
        final username = decoded['username']?.toString().trim() ?? '';
        if (uid.isEmpty && name.isEmpty && username.isEmpty) return null;
        return SharedUserPayload(
          uid: uid,
          name: name.isNotEmpty
              ? name
              : (username.isNotEmpty ? username : 'Cuqter User'),
          username: username,
          bio: decoded['bio']?.toString().trim() ?? '',
          profilepic: decoded['profilepic']?.toString().trim() ?? '',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  String get displayLabel => username.isNotEmpty ? '@$username' : name;
}

/// Chat bubble card displaying a shared phone contact with phone number,
/// quick Copy action, and Call action (`tel:`).
class SharedContactBubbleCard extends StatelessWidget {
  final SharedContactPayload contact;
  final bool isMe;
  final String timeText;
  final bool isRead;

  const SharedContactBubbleCard({
    super.key,
    required this.contact,
    required this.isMe,
    required this.timeText,
    required this.isRead,
  });

  Future<void> _callNumber(BuildContext context) async {
    final cleaned = contact.phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else if (context.mounted) {
        showCustomSnackBar(
          context,
          'Unable to open dialer on this device',
          type: SnackBarType.info,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showCustomSnackBar(
          context,
          'Unable to open dialer on this device',
          type: SnackBarType.info,
        );
      }
    }
  }

  void _copyNumber(BuildContext context) {
    if (contact.phone.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: contact.phone.trim()));
    showCustomSnackBar(
      context,
      'Copied ${contact.phone.trim()}',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final textMain = isMe
        ? (isDark ? AppColors.darkTextPrimary : Colors.white)
        : AppColors.textMain(isDark);
    final textMuted = isMe
        ? (isDark
              ? AppColors.darkTextSecondary
              : Colors.white.withValues(alpha: 0.78))
        : AppColors.textMuted(isDark);
    final surface = isMe
        ? (isDark
              ? const Color(0xFF1C1C20)
              : Colors.white.withValues(alpha: 0.14))
        : AppColors.elevatedSurface(isDark);
    final border = isMe
        ? Colors.white.withValues(alpha: isDark ? 0.14 : 0.24)
        : AppColors.dividerColor(isDark);
    final initials = contact.displayLabel.isNotEmpty
        ? contact.displayLabel[0].toUpperCase()
        : '#';

    return Container(
      constraints: BoxConstraints(
        minWidth: context.dp(208),
        maxWidth: (MediaQuery.sizeOf(context).width * 0.68).clamp(216.0, 276.0),
      ),
      padding: EdgeInsets.all(context.dp(10)),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(context.dp(14)),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: context.dp(20),
                backgroundColor: isMe
                    ? Colors.white.withValues(alpha: 0.16)
                    : AppColors.surfaceCard(isDark),
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: context.sp(15),
                    fontWeight: FontWeight.w700,
                    color: textMain,
                  ),
                ),
              ),
              SizedBox(width: context.dp(10)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(14),
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: context.dp(12.5),
                          color: textMuted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            contact.phone.isNotEmpty
                                ? contact.phone
                                : 'No phone number',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(12.5),
                              color: textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (contact.phone.isNotEmpty) ...[
            SizedBox(height: context.dp(10)),
            Row(
              children: [
                Expanded(
                  child: _CardActionButton(
                    icon: Icons.copy_rounded,
                    label: 'Copy',
                    textColor: textMain,
                    borderColor: border,
                    onTap: () => _copyNumber(context),
                  ),
                ),
                SizedBox(width: context.dp(8)),
                Expanded(
                  child: _CardActionButton(
                    icon: Icons.call_rounded,
                    label: 'Call',
                    textColor: textMain,
                    borderColor: border,
                    onTap: () => _callNumber(context),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: context.dp(6)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Contact',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w600,
                  color: textMuted,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeText,
                    style: TextStyle(
                      fontSize: context.sp(10.5),
                      color: textMuted,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      isRead ? Icons.done_all_rounded : Icons.done_rounded,
                      size: context.dp(13.5),
                      color: isRead ? colorScheme.primary : textMuted,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Chat bubble card displaying a shared Cuqter app user account with a
/// tap-to-view-profile action.
class SharedUserBubbleCard extends StatelessWidget {
  final SharedUserPayload user;
  final bool isMe;
  final String timeText;
  final bool isRead;
  final VoidCallback onViewProfile;

  const SharedUserBubbleCard({
    super.key,
    required this.user,
    required this.isMe,
    required this.timeText,
    required this.isRead,
    required this.onViewProfile,
  });

  ImageProvider? _resolveAvatar() {
    if (user.profilepic.isEmpty) return null;
    if (user.profilepic.startsWith('http')) {
      return ResizeImage(
        CachedNetworkImageProvider(user.profilepic),
        width: 128,
        height: 128,
      );
    }
    return AssetImage(user.profilepic);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final textMain = isMe
        ? (isDark ? AppColors.darkTextPrimary : Colors.white)
        : AppColors.textMain(isDark);
    final textMuted = isMe
        ? (isDark
              ? AppColors.darkTextSecondary
              : Colors.white.withValues(alpha: 0.78))
        : AppColors.textMuted(isDark);
    final surface = isMe
        ? (isDark
              ? const Color(0xFF1C1C20)
              : Colors.white.withValues(alpha: 0.14))
        : AppColors.elevatedSurface(isDark);
    final border = isMe
        ? Colors.white.withValues(alpha: isDark ? 0.14 : 0.24)
        : AppColors.dividerColor(isDark);
    final initials = user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U';

    return Container(
      constraints: BoxConstraints(
        minWidth: context.dp(208),
        maxWidth: (MediaQuery.sizeOf(context).width * 0.68).clamp(216.0, 276.0),
      ),
      padding: EdgeInsets.all(context.dp(10)),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(context.dp(14)),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: context.dp(20),
                backgroundColor: isMe
                    ? Colors.white.withValues(alpha: 0.16)
                    : AppColors.surfaceCard(isDark),
                backgroundImage: _resolveAvatar(),
                onBackgroundImageError: user.profilepic.isNotEmpty
                    ? (_, _) {}
                    : null,
                child: user.profilepic.isEmpty
                    ? Text(
                        initials,
                        style: TextStyle(
                          fontSize: context.sp(15),
                          fontWeight: FontWeight.w700,
                          color: textMain,
                        ),
                      )
                    : null,
              ),
              SizedBox(width: context.dp(10)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(14),
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    if (user.username.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@${user.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(12),
                          color: textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: context.dp(10)),
          _CardActionButton(
            icon: Icons.person_outline_rounded,
            label: 'View Profile',
            textColor: textMain,
            borderColor: border,
            onTap: onViewProfile,
          ),
          SizedBox(height: context.dp(6)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Cuqter User',
                style: TextStyle(
                  fontSize: context.sp(10.5),
                  fontWeight: FontWeight.w600,
                  color: textMuted,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeText,
                    style: TextStyle(
                      fontSize: context.sp(10.5),
                      color: textMuted,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      isRead ? Icons.done_all_rounded : Icons.done_rounded,
                      size: context.dp(13.5),
                      color: isRead ? colorScheme.primary : textMuted,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color textColor;
  final Color borderColor;
  final VoidCallback onTap;

  const _CardActionButton({
    required this.icon,
    required this.label,
    required this.textColor,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.dp(10)),
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: context.dp(7),
            horizontal: context.dp(10),
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(context.dp(10)),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: context.dp(14), color: textColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: context.sp(12),
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet allowing the user to pick a mobile device contact (with
/// runtime permission handling & search) or manually enter a name + phone
/// number to share inside a chat thread.
class ShareContactBottomSheet extends StatefulWidget {
  final ValueChanged<SharedContactPayload> onSend;

  const ShareContactBottomSheet({super.key, required this.onSend});

  @override
  State<ShareContactBottomSheet> createState() =>
      _ShareContactBottomSheetState();
}

enum _ContactPermissionState {
  loading,
  granted,
  denied,
  permanentlyDenied,
  unsupported,
}

class _ShareContactBottomSheetState extends State<ShareContactBottomSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  bool _manualMode = false;
  _ContactPermissionState _permState = _ContactPermissionState.loading;
  List<fc.Contact> _deviceContacts = const [];
  String _searchQuery = '';
  String? _errorText;

  bool get _supportsNativeContacts =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_supportsNativeContacts) {
      _checkAndLoadContacts(requestIfNeeded: true);
    } else {
      _manualMode = true;
      _permState = _ContactPermissionState.unsupported;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkAndLoadContacts({bool requestIfNeeded = false}) async {
    if (!_supportsNativeContacts) return;
    setState(() => _permState = _ContactPermissionState.loading);

    try {
      var status = await ph.Permission.contacts.status;
      if (!status.isGranted && requestIfNeeded && !status.isPermanentlyDenied) {
        status = await ph.Permission.contacts.request();
      }

      if (!mounted) return;
      if (status.isPermanentlyDenied) {
        setState(() => _permState = _ContactPermissionState.permanentlyDenied);
        return;
      }
      if (!status.isGranted) {
        setState(() => _permState = _ContactPermissionState.denied);
        return;
      }

      final all = await fc.FlutterContacts.getAll(
        properties: {fc.ContactProperty.name, fc.ContactProperty.phone},
      );
      final withPhones =
          all
              .where((c) => c.phones.any((p) => p.number.trim().isNotEmpty))
              .toList()
            ..sort(
              (a, b) => (a.displayName ?? '').toLowerCase().compareTo(
                (b.displayName ?? '').toLowerCase(),
              ),
            );

      if (!mounted) return;
      setState(() {
        _deviceContacts = withPhones;
        _permState = _ContactPermissionState.granted;
      });
    } catch (e) {
      debugPrint('Error loading device contacts: $e');
      if (!mounted) return;
      setState(() => _permState = _ContactPermissionState.denied);
    }
  }

  void _sendContact(String name, String phone) {
    Navigator.pop(context);
    widget.onSend(SharedContactPayload(name: name.trim(), phone: phone.trim()));
  }

  Future<void> _handleDeviceContactTap(fc.Contact contact) async {
    final name = (contact.displayName ?? '').trim().isNotEmpty
        ? contact.displayName!.trim()
        : contact.phones.first.number.trim();
    final numbers = contact.phones
        .map((p) => p.number.trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();
    if (numbers.isEmpty) return;

    if (numbers.length == 1) {
      _sendContact(name, numbers.first);
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(20)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(context.dp(16)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose number for $name',
                style: TextStyle(
                  fontSize: context.sp(15.5),
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              SizedBox(height: context.dp(10)),
              for (final number in numbers)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(context.dp(12)),
                  ),
                  leading: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedCall02,
                    color: fg,
                    size: context.dp(18),
                  ),
                  title: Text(number, style: TextStyle(color: fg)),
                  subtitle: Text(
                    'Tap to share',
                    style: TextStyle(color: muted, fontSize: context.sp(12)),
                  ),
                  onTap: () => Navigator.pop(sheetCtx, number),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      _sendContact(name, chosen);
    }
  }

  void _submitManual() {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Please enter a contact name');
      return;
    }
    if (phone.isEmpty || phone.replaceAll(RegExp(r'[^0-9]'), '').length < 5) {
      setState(() => _errorText = 'Please enter a valid phone number');
      return;
    }
    _sendContact(name, phone);
  }

  Widget _buildModeToggle(
    bool isDark,
    Color textMain,
    Color textMuted,
    Color elevated,
    Color divider,
  ) {
    Widget tab(String label, bool isManual) {
      final selected = _manualMode == isManual;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _manualMode = isManual),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(vertical: context.dp(8)),
            decoration: BoxDecoration(
              color: selected ? textMain : Colors.transparent,
              borderRadius: BorderRadius.circular(context.dp(10)),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.sp(12.5),
                fontWeight: FontWeight.w700,
                color: selected
                    ? (isDark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground)
                    : textMuted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(context.dp(3)),
      decoration: BoxDecoration(
        color: elevated,
        borderRadius: BorderRadius.circular(context.dp(12)),
        border: Border.all(color: divider),
      ),
      child: Row(children: [tab('Phone Contacts', false), tab('Manual', true)]),
    );
  }

  Widget _buildDeviceContactsTab(
    bool isDark,
    Color textMain,
    Color textMuted,
    Color elevated,
    Color divider,
  ) {
    if (_permState == _ContactPermissionState.loading) {
      return SizedBox(
        height: context.dp(200),
        child: Center(child: CircularProgressIndicator(color: textMain)),
      );
    }

    if (_permState == _ContactPermissionState.denied ||
        _permState == _ContactPermissionState.permanentlyDenied) {
      final permanent = _permState == _ContactPermissionState.permanentlyDenied;
      return Padding(
        padding: EdgeInsets.symmetric(vertical: context.dp(22)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: context.dp(52),
              height: context.dp(52),
              decoration: BoxDecoration(
                color: elevated,
                shape: BoxShape.circle,
                border: Border.all(color: divider),
              ),
              child: Center(
                child: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedContactBook,
                  size: context.dp(24),
                  color: textMain,
                ),
              ),
            ),
            SizedBox(height: context.dp(12)),
            Text(
              permanent
                  ? 'Contacts Permission Blocked'
                  : 'Allow Contacts Access',
              style: TextStyle(
                fontSize: context.sp(15.5),
                fontWeight: FontWeight.w700,
                color: textMain,
              ),
            ),
            SizedBox(height: context.dp(6)),
            Text(
              permanent
                  ? 'Enable Contacts permission in your device settings to pick and share phone contacts.'
                  : 'Grant access to your phone contacts so you can search and share them in chat.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.sp(12.5),
                color: textMuted,
                height: 1.4,
              ),
            ),
            SizedBox(height: context.dp(16)),
            FilledButton(
              onPressed: () {
                if (permanent) {
                  ph.openAppSettings();
                } else {
                  _checkAndLoadContacts(requestIfNeeded: true);
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: textMain,
                foregroundColor: isDark
                    ? AppColors.darkBackground
                    : AppColors.lightBackground,
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(22),
                  vertical: context.dp(11),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(context.dp(12)),
                ),
              ),
              child: Text(
                permanent ? 'Open Settings' : 'Allow Access',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }

    final query = _searchQuery.trim().toLowerCase();
    final queryDigits = query.replaceAll(RegExp(r'\D'), '');
    final filtered = query.isEmpty
        ? _deviceContacts
        : _deviceContacts.where((c) {
            final name = (c.displayName ?? '').toLowerCase();
            if (name.contains(query)) return true;
            if (queryDigits.isNotEmpty) {
              return c.phones.any(
                (p) => p.number
                    .replaceAll(RegExp(r'\D'), '')
                    .contains(queryDigits),
              );
            }
            return false;
          }).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _searchQuery = v),
          style: TextStyle(color: textMain, fontSize: context.sp(14)),
          decoration: InputDecoration(
            hintText: 'Search phone contacts...',
            hintStyle: TextStyle(color: textMuted, fontSize: context.sp(13.5)),
            prefixIcon: Padding(
              padding: EdgeInsets.all(context.dp(12)),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedSearch01,
                size: context.dp(18),
                color: textMuted,
              ),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCancel01,
                      size: context.dp(16),
                      color: textMuted,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: elevated,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
          ),
        ),
        SizedBox(height: context.dp(10)),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.42,
          ),
          child: filtered.isEmpty
              ? Padding(
                  padding: EdgeInsets.symmetric(vertical: context.dp(28)),
                  child: Text(
                    _deviceContacts.isEmpty
                        ? 'No contacts with phone numbers found'
                        : 'No matching contacts',
                    style: TextStyle(
                      color: textMuted,
                      fontSize: context.sp(13),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (_, index) {
                    final contact = filtered[index];
                    final name = (contact.displayName ?? '').trim().isNotEmpty
                        ? contact.displayName!.trim()
                        : contact.phones.first.number.trim();
                    final phone = contact.phones.first.number.trim();
                    final initial = name.isNotEmpty
                        ? name[0].toUpperCase()
                        : '?';

                    return ListTile(
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: context.dp(6),
                        vertical: context.dp(2),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(12)),
                      ),
                      leading: CircleAvatar(
                        radius: context.dp(20),
                        backgroundColor: elevated,
                        child: Text(
                          initial,
                          style: TextStyle(
                            color: textMain,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textMain,
                          fontSize: context.sp(14),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        contact.phones.length > 1
                            ? '$phone · +${contact.phones.length - 1} more'
                            : phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textMuted,
                          fontSize: context.sp(12),
                        ),
                      ),
                      trailing: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedSent,
                        color: textMuted,
                        size: context.dp(17),
                      ),
                      onTap: () => _handleDeviceContactTap(contact),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildManualForm(
    bool isDark,
    Color textMain,
    Color textMuted,
    Color elevated,
    Color divider,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameController,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          style: TextStyle(color: textMain, fontSize: context.sp(14.5)),
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          decoration: InputDecoration(
            labelText: 'Contact name',
            hintText: 'e.g. Arun Kumar',
            prefixIcon: Padding(
              padding: EdgeInsets.all(context.dp(12)),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedUser,
                color: textMuted,
                size: context.dp(19),
              ),
            ),
            filled: true,
            fillColor: elevated,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
          ),
        ),
        SizedBox(height: context.dp(12)),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          style: TextStyle(color: textMain, fontSize: context.sp(14.5)),
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          onSubmitted: (_) => _submitManual(),
          decoration: InputDecoration(
            labelText: 'Phone number',
            hintText: 'e.g. +91 98765 43210',
            prefixIcon: Padding(
              padding: EdgeInsets.all(context.dp(12)),
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedCall02,
                color: textMuted,
                size: context.dp(19),
              ),
            ),
            filled: true,
            fillColor: elevated,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
          ),
        ),
        if (_errorText != null) ...[
          SizedBox(height: context.dp(8)),
          Text(
            _errorText!,
            style: TextStyle(
              fontSize: context.sp(12.5),
              color: AppColors.errorFailed,
            ),
          ),
        ],
        SizedBox(height: context.dp(18)),
        SizedBox(
          height: context.dp(46),
          child: FilledButton.icon(
            onPressed: _submitManual,
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedSent,
              size: context.dp(18),
              color: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
            ),
            label: const Text(
              'Send Contact',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: textMain,
              foregroundColor: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(14)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final surface = AppColors.modalSurface(isDark);
    final border = AppColors.modalBorder(isDark);
    final elevated = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: border, width: 1.25),
        ),
        padding: EdgeInsets.fromLTRB(
          context.dp(20),
          context.dp(12),
          context.dp(20),
          context.dp(20) + MediaQuery.paddingOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(height: context.dp(16)),
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(context.dp(8)),
                    decoration: BoxDecoration(
                      color: elevated,
                      borderRadius: BorderRadius.circular(context.dp(12)),
                    ),
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedContactBook,
                      size: context.dp(20),
                      color: textMain,
                    ),
                  ),
                  SizedBox(width: context.dp(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Share Contact',
                          style: TextStyle(
                            fontSize: context.sp(17),
                            fontWeight: FontWeight.w800,
                            color: textMain,
                          ),
                        ),
                        Text(
                          _manualMode
                              ? 'Enter a name and phone number'
                              : 'Pick from your phone contacts',
                          style: TextStyle(
                            fontSize: context.sp(12.5),
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_supportsNativeContacts) ...[
                SizedBox(height: context.dp(14)),
                _buildModeToggle(
                  isDark,
                  textMain,
                  textMuted,
                  elevated,
                  divider,
                ),
              ],
              SizedBox(height: context.dp(14)),
              if (_manualMode)
                _buildManualForm(isDark, textMain, textMuted, elevated, divider)
              else
                _buildDeviceContactsTab(
                  isDark,
                  textMain,
                  textMuted,
                  elevated,
                  divider,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet listing Cuqter app user accounts so the sender can pick and
/// share an account card directly in the chat thread.
class ShareUserBottomSheet extends StatefulWidget {
  final String currentUserId;
  final ValueChanged<SharedUserPayload> onUserSelected;

  const ShareUserBottomSheet({
    super.key,
    required this.currentUserId,
    required this.onUserSelected,
  });

  @override
  State<ShareUserBottomSheet> createState() => _ShareUserBottomSheetState();
}

class _ShareUserBottomSheetState extends State<ShareUserBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final Stream<DocumentSnapshot> _currentUserStream;
  late final Stream<QuerySnapshot> _usersStream;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _currentUserStream = _firestore
        .collection('users')
        .doc(widget.currentUserId)
        .snapshots();
    _usersStream = _firestore.collection('users').snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final surface = AppColors.modalSurface(isDark);
    final border = AppColors.modalBorder(isDark);
    final elevated = AppColors.elevatedSurface(isDark);

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.72,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: border, width: 1.25),
      ),
      padding: EdgeInsets.fromLTRB(
        context.dp(16),
        context.dp(12),
        context.dp(16),
        MediaQuery.paddingOf(context).bottom + context.dp(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.dividerColor(isDark),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          SizedBox(height: context.dp(14)),
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(context.dp(8)),
                decoration: BoxDecoration(
                  color: elevated,
                  borderRadius: BorderRadius.circular(context.dp(12)),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: context.dp(20),
                  color: textMain,
                ),
              ),
              SizedBox(width: context.dp(12)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Share User Account',
                      style: TextStyle(
                        fontSize: context.sp(17),
                        fontWeight: FontWeight.w800,
                        color: textMain,
                      ),
                    ),
                    Text(
                      'Select a Cuqter account to send',
                      style: TextStyle(
                        fontSize: context.sp(12.5),
                        color: textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: context.dp(14)),
          TextField(
            controller: _searchController,
            style: TextStyle(color: textMain, fontSize: context.sp(14)),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search by name or @username...',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: textMuted,
                size: context.dp(20),
              ),
              filled: true,
              fillColor: elevated,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(context.dp(16)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          SizedBox(height: context.dp(12)),
          Expanded(
            child: StreamBuilder<DocumentSnapshot>(
              stream: _currentUserStream,
              builder: (context, meSnapshot) {
                final myData = meSnapshot.data?.data() as Map<String, dynamic>?;
                final myContacts = (myData?['contacts'] as List<dynamic>? ?? [])
                    .whereType<String>()
                    .toSet();

                return StreamBuilder<QuerySnapshot>(
                  stream: _usersStream,
                  builder: (context, usersSnapshot) {
                    if (usersSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final docs = usersSnapshot.data?.docs ?? [];
                    final filtered = docs.where((doc) {
                      if (doc.id == widget.currentUserId) return false;
                      final data = doc.data() as Map<String, dynamic>?;
                      if (data == null) return false;
                      final name = data['name']?.toString().trim() ?? '';
                      final username =
                          data['username']?.toString().trim() ?? '';
                      if (name.isEmpty && username.isEmpty) return false;

                      final isFriend = myContacts.contains(doc.id);
                      final isPrivate =
                          data['isPrivate'] == true ||
                          data['privacy_is_private'] == true;
                      if (isPrivate && !isFriend) return false;

                      if (_query.isEmpty) return isFriend;
                      return name.toLowerCase().contains(_query) ||
                          username.toLowerCase().contains(_query);
                    }).toList();

                    if (filtered.isEmpty) {
                      return Center(
                        child: Text(
                          _query.isEmpty
                              ? 'Search to find a Cuqter account'
                              : 'No users found',
                          style: TextStyle(
                            fontSize: context.sp(14),
                            color: textMuted,
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: context.dp(58),
                        color: AppColors.dividerColor(isDark),
                      ),
                      itemBuilder: (context, index) {
                        final doc = filtered[index];
                        final data = doc.data() as Map<String, dynamic>;
                        final payload = SharedUserPayload(
                          uid: doc.id,
                          name: data['name']?.toString() ?? 'Cuqter User',
                          username: data['username']?.toString() ?? '',
                          bio: data['bio']?.toString() ?? '',
                          profilepic: data['profilepic']?.toString() ?? '',
                        );
                        final initials = payload.name.isNotEmpty
                            ? payload.name[0].toUpperCase()
                            : 'U';

                        return InkWell(
                          borderRadius: BorderRadius.circular(context.dp(12)),
                          onTap: () {
                            Navigator.pop(context);
                            widget.onUserSelected(payload);
                          },
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: context.dp(10),
                              horizontal: context.dp(4),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: context.dp(20),
                                  backgroundColor: elevated,
                                  backgroundImage: payload.profilepic.isNotEmpty
                                      ? (payload.profilepic.startsWith('http')
                                                ? ResizeImage(
                                                    CachedNetworkImageProvider(
                                                      payload.profilepic,
                                                    ),
                                                    width: 120,
                                                    height: 120,
                                                  )
                                                : AssetImage(
                                                    payload.profilepic,
                                                  ))
                                            as ImageProvider
                                      : null,
                                  child: payload.profilepic.isEmpty
                                      ? Text(
                                          initials,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: textMain,
                                          ),
                                        )
                                      : null,
                                ),
                                SizedBox(width: context.dp(12)),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        payload.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(14.5),
                                          fontWeight: FontWeight.w600,
                                          color: textMain,
                                        ),
                                      ),
                                      if (payload.username.isNotEmpty)
                                        Text(
                                          '@${payload.username}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: context.sp(12.5),
                                            color: textMuted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                huge.HugeIcon(
                                  icon: huge.HugeIcons.strokeRoundedSent,
                                  size: context.dp(18),
                                  color: textMuted,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
