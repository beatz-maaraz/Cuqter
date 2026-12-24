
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

void showSnackBar(
  String content,
  dynamic context, {
  bool isError = false,
  SnackBarType? type,
  Duration duration = const Duration(seconds: 3),
}) {
  if (context is BuildContext) {
    if (!context.mounted) return;

    bool isErr = isError;
    if (!isErr && type == null) {
      final lower = content.toLowerCase();
      if (lower.contains('error') ||
          lower.contains('failed') ||
          lower.contains('fail') ||
          lower.contains('not allowed') ||
          lower.contains('invalid') ||
          lower.contains('please enter') ||
          lower.contains('must be')) {
        isErr = true;
      }
    }

    showCustomSnackBar(
      context,
      content,
      isError: isErr,
      type: type,
      duration: duration,
    );
  }
}
