
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cuqter/utils/custom_snackbar.dart';

Future<Uint8List?> pickImage(ImageSource source) async {
  final ImagePicker picker = ImagePicker();

  final XFile? image = await picker.pickImage(source: source);
  if (image != null) {
    return await image.readAsBytes();
  }
  debugPrint('No image selected');
  return null;
}

Future<XFile?> pickVideoFile(ImageSource source) async {
  final ImagePicker picker = ImagePicker();

  final XFile? video = await picker.pickVideo(source: source);
  if (video != null) {
    return video;
  }
  debugPrint('No video selected');
  return null;
}

Future<XFile?> pickMediaFile() async {
  final ImagePicker picker = ImagePicker();

  final XFile? media = await picker.pickMedia();
  if (media != null) {
    return media;
  }
  debugPrint('No media selected');
  return null;
}

SnackBarType _inferSnackBarType(String message) {
  final lower = message.toLowerCase();
  if (lower.contains('error') ||
      lower.contains('fail') ||
      lower.contains('not allowed') ||
      lower.contains('invalid') ||
      lower.contains('wrong') ||
      lower.contains('cannot ') ||
      lower.contains('already exists') ||
      lower.contains('already taken') ||
      lower.contains('no user') ||
      lower.contains('only contain') ||
      lower.contains('unable') ||
      lower.contains('denied') ||
      lower.contains('timed out') ||
      lower.contains('exception') ||
      lower.contains('too weak') ||
      lower.contains('must be')) {
    return SnackBarType.error;
  }
  if (lower.startsWith('please ') ||
      lower.contains('missing ') ||
      lower.contains('required')) {
    return SnackBarType.warning;
  }
  if (lower.contains('removed') ||
      lower.contains('no changes') ||
      lower.contains('cancelled') ||
      lower.contains('coming soon')) {
    return SnackBarType.info;
  }
  return SnackBarType.success;
}

void showSnackBar(
  String content,
  dynamic context, {
  bool isError = false,
  SnackBarType? type,
  Duration duration = const Duration(seconds: 3),
}) {
  if (context is BuildContext) {
    if (!context.mounted) return;

    final resolvedType =
        type ?? (isError ? SnackBarType.error : _inferSnackBarType(content));

    showCustomSnackBar(
      context,
      content,
      isError: resolvedType == SnackBarType.error,
      type: resolvedType,
      duration: duration,
    );
  }
}
