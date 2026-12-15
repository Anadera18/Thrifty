import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Displays product and seller photos reliably across both mobile (cached) and
/// Flutter Web (`Image.network`), showing a neutral shimmer while loading and
/// reserving [fallback] strictly for missing or unreadable images.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.imageUrl,
    required this.fallback,
    this.fit = BoxFit.cover,
  });

  final String imageUrl;
  final Widget fallback;
  final BoxFit fit;

  Widget _loadingBox() {
    return Container(
      color: const Color(0xFFE7EFF1),
      alignment: Alignment.center,
      child: const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Color(0xFF0E7490),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return Image.network(
        imageUrl,
        fit: fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return _loadingBox();
        },
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: fit,
      placeholder: (context, url) => _loadingBox(),
      errorWidget: (context, url, error) => fallback,
    );
  }
}
