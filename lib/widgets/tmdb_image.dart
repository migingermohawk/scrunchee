import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/image_cache_service.dart';
import '../utils/media_image_helper.dart';

/// A network image for artwork the media server doesn't resize for us (TMDB via
/// Seerr, scrob). Goes through the shared [ArtworkCacheManager] (disk cache plus
/// the global request limit) and decodes at display size instead of the file's
/// full size, so a wide backdrop doesn't hold its full bitmap in memory.
///
/// Give [width] when the image is a fixed size, or [decodeWidth] when it fills
/// a space the widget can't know yet (use the screen width for a full-bleed
/// backdrop). With neither, the image decodes at full size.
class TmdbImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final double? decodeWidth;
  final BoxFit fit;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;

  const TmdbImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.decodeWidth,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    final logicalWidth = decodeWidth ?? width;
    int? memWidth;
    if (logicalWidth != null && logicalWidth.isFinite && logicalWidth > 0) {
      memWidth = (logicalWidth * MediaImageHelper.effectiveDevicePixelRatio(context)).round().clamp(64, 2048);
    }
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: ArtworkCacheManager.instance,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memWidth,
      placeholder: placeholder,
      errorWidget: errorWidget,
    );
  }
}
