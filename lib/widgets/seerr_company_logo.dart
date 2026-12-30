import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Renders a studio/network logo the way the user asked for (2026-07-13,
/// several rounds correcting this against real screenshots): a genuine
/// **greyscale/desaturated** treatment, not a binary "force solid white"
/// or "leave in original colour" choice.
///
/// A flat `BlendMode.srcIn` white (an earlier pass here) destroys any logo
/// that isn't a pure mark-on-transparency PNG — Marvel Studios' logo is a
/// composite (an opaque red "MARVEL" block plus a separate transparent-
/// background "STUDIOS" wordmark), and forcing the whole thing solid white
/// wiped out the "MARVEL" block entirely (confirmed via real-device
/// screenshots). A luminosity-preserving greyscale conversion instead
/// keeps each pixel's own brightness/contrast (Marvel's red block becomes
/// a mid-grey block with legible lettering, not a blank rectangle), which
/// matches the user's own reference image exactly.
///
/// Greyscale alone doesn't fix a genuinely dark mark, though (a solid
/// black wordmark stays near-black, still invisible on a dark tile) — so
/// this also samples the average luminance of each logo's opaque pixels
/// and picks one of two colour matrices: a plain greyscale for marks that
/// read light/medium already, or a *brightness-inverted* greyscale
/// (`255 - luminance` per channel) for marks that are predominantly dark,
/// so those still end up legible. Analysis result is cached per URL so
/// scrolling a tile row doesn't re-fetch/re-analyse.
class SeerrCompanyLogo extends StatefulWidget {
  final String imageUrl;
  final double? height;
  final BoxFit fit;

  /// BACKLOG-AA2 follow-up (2026-10-12, user ask): streaming-platform icons
  /// are app-style squares with their own coloured background, so they stay
  /// in full colour (rounded like an app icon) instead of the greyscale
  /// treatment studio/network wordmarks need to stay readable.
  final bool fullColour;

  const SeerrCompanyLogo({
    super.key,
    required this.imageUrl,
    this.height,
    this.fit = BoxFit.contain,
    this.fullColour = false,
  });

  @override
  State<SeerrCompanyLogo> createState() => _SeerrCompanyLogoState();
}

/// Rec. 709 luma coefficients — standard perceptual greyscale weights.
const _lumaR = 0.2126;
const _lumaG = 0.7152;
const _lumaB = 0.0722;

const _greyscaleMatrix = <double>[
  _lumaR,
  _lumaG,
  _lumaB,
  0,
  0,
  _lumaR,
  _lumaG,
  _lumaB,
  0,
  0,
  _lumaR,
  _lumaG,
  _lumaB,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
];

const _invertedGreyscaleMatrix = <double>[
  -_lumaR,
  -_lumaG,
  -_lumaB,
  0,
  255,
  -_lumaR,
  -_lumaG,
  -_lumaB,
  0,
  255,
  -_lumaR,
  -_lumaG,
  -_lumaB,
  0,
  255,
  0,
  0,
  0,
  1,
  0,
];

/// Below this average opaque-pixel luminance (out of 255), a logo reads as
/// "predominantly dark" and gets the inverted matrix instead.
const _invertLuminanceThreshold = 140;

final Map<String, bool> _invertCache = {};
final Map<String, Uint8List> _bytesCache = {};

class _SeerrCompanyLogoState extends State<SeerrCompanyLogo> {
  Uint8List? _bytes;
  bool _invert = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SeerrCompanyLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) _load();
  }

  Future<void> _load() async {
    final url = widget.imageUrl;
    final cachedBytes = _bytesCache[url];
    final cachedInvert = _invertCache[url];
    if (cachedBytes != null && cachedInvert != null) {
      if (!mounted) return;
      setState(() {
        _bytes = cachedBytes;
        _invert = cachedInvert;
        _failed = false;
      });
      return;
    }

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode != 200) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      final bytes = response.bodyBytes;
      final invert = await _isPredominantlyDark(bytes);
      _bytesCache[url] = bytes;
      _invertCache[url] = invert;
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _invert = invert;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Downscales to a small analysis size first (raw RGBA of a full-size
  /// logo would be needlessly slow to walk pixel-by-pixel) then averages
  /// luminance over opaque pixels only — transparent padding around the
  /// mark shouldn't skew the result.
  static Future<bool> _isPredominantlyDark(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 32);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (byteData == null) return false;
    final pixels = byteData.buffer.asUint8List();

    var totalLuminance = 0;
    var opaqueCount = 0;
    for (var i = 0; i + 3 < pixels.length; i += 4) {
      final a = pixels[i + 3];
      if (a < 40) continue;
      opaqueCount++;
      totalLuminance += (_lumaR * pixels[i] + _lumaG * pixels[i + 1] + _lumaB * pixels[i + 2]).round();
    }
    if (opaqueCount == 0) return false;
    return (totalLuminance / opaqueCount) < _invertLuminanceThreshold;
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return _failed ? const SizedBox.shrink() : SizedBox(height: widget.height);
    }
    if (widget.fullColour) {
      return ClipRRect(
        borderRadius: BorderRadius.circular((widget.height ?? 40) * 0.2),
        child: Image.memory(bytes, height: widget.height, fit: widget.fit),
      );
    }
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(_invert ? _invertedGreyscaleMatrix : _greyscaleMatrix),
      child: Image.memory(bytes, height: widget.height, fit: widget.fit),
    );
  }
}
