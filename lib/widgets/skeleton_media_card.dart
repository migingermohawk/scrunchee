import 'package:flutter/widgets.dart';

import '../theme/mono_tokens.dart';
import 'media_card.dart';

/// Placeholder that mirrors the poster + title + subtitle layout of a real
/// media card. Rendered in a sparse grid while items for that slot are in
/// flight. Not focusable — dpad navigation skips over these.
///
/// Poster corner radius reads the same per-preset token the real card uses
/// (BACKLOG-C11, Feature 31) so there's no visible "pop" in shape once the
/// real card loads in — not worth the same treatment for the elevation
/// shadow too, a loading placeholder is too transient for it to matter.
class SkeletonMediaCard extends StatelessWidget {
  const SkeletonMediaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final radius = tokens(context).radiusSm;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: const SkeletonLoader(child: SizedBox.expand()),
            ),
          ),
          SizedBox(height: 4),
          SkeletonLoader(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            child: SizedBox(height: 13, width: double.infinity),
          ),
          SizedBox(height: 3),
          FractionallySizedBox(
            alignment: .centerLeft,
            widthFactor: 0.6,
            child: SkeletonLoader(borderRadius: BorderRadius.all(Radius.circular(4)), child: SizedBox(height: 11)),
          ),
        ],
      ),
    );
  }
}
