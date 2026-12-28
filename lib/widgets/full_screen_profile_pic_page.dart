import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:cuqter/utils/responsive.dart';

class FullScreenProfilePicPage extends StatelessWidget {
  final String imageUrl;
  final String heroTag;

  const FullScreenProfilePicPage({
    super.key,
    required this.imageUrl,
    required this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(
            child: Hero(
              tag: heroTag,
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child:
                    (kIsWeb ||
                        imageUrl.startsWith('http') ||
                        imageUrl.startsWith('blob:') ||
                        imageUrl.startsWith('data:'))
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                      )
                    : (!kIsWeb &&
                          (imageUrl.startsWith('/') ||
                              imageUrl.contains(':\\') ||
                              imageUrl.contains(':/')))
                    ? Image.file(
                        File(imageUrl),
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                      )
                    : Image.asset(
                        imageUrl,
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                      ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.all(context.dp(12)),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xCC18181B),
                  borderRadius: BorderRadius.circular(context.dp(12)),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new,
                    color: Colors.white,
                    size: context.dp(18),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
