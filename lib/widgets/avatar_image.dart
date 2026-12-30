import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/widgets.dart';

/// A person's picture from the network, decoded at the size it is shown.
///
/// Jellyfin, Trakt and Scrob send profile pictures at full size; decoded as
/// they come, a 28-pixel comment avatar can hold a full-size picture in
/// memory, which adds up on 2 GB TV boxes (E7 review). [diameter] is the
/// size on screen in logical pixels.
ImageProvider avatarImageProvider(BuildContext context, String url, {required double diameter}) {
  final pixels = (diameter * MediaQuery.devicePixelRatioOf(context)).ceil();
  return ResizeImage(CachedNetworkImageProvider(url), width: pixels, height: pixels, policy: ResizeImagePolicy.fit);
}
