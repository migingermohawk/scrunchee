import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/utils/media_image_helper.dart';
import 'package:scrunchee/widgets/optimized_media_image.dart';

void main() {
  testWidgets('network images use decode resize without disk cache resize', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 160,
          height: 90,
          child: OptimizedMediaImage.thumb(
            imagePath: 'https://example.invalid/episode-thumb.jpg',
            width: 160,
            height: 90,
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    final resizeProvider = image.image as ResizeImage;
    final cachedProvider = resizeProvider.imageProvider as CachedNetworkImageProvider;

    expect(resizeProvider.height, isNotNull);
    expect(cachedProvider.maxHeight, isNull);
    expect(cachedProvider.maxWidth, isNull);
  });

  testWidgets('failed image placeholders keep explicit dimensions in loose layouts', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OptimizedMediaImage(
                  client: null,
                  imagePath: 'https://example.invalid/broken-actor-image.jpg',
                  width: 96,
                  height: 96,
                  imageType: ImageType.avatar,
                  fallbackIcon: Symbols.person_rounded,
                ),
                const SizedBox(height: 8),
                const Text('Actor Name'),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byIcon(Symbols.person_rounded), findsOneWidget);

    final placeholder = find.descendant(of: find.byType(OptimizedMediaImage), matching: find.byType(Container));
    expect(placeholder, findsOneWidget);
    expect(tester.getSize(placeholder), const Size(96, 96));
  });

  group('a prefetch builds the same image as the tile (SP-04)', () {
    const posterUrl = 'https://jf.example/Items/item-1/Images/Primary?tag=abc&api_key=token';

    testWidgets('the probe reports the box the picture is painted in, sized by layout', (tester) async {
      final boxes = <ImageType, Size>{};
      await tester.pumpWidget(
        MaterialApp(
          home: ArtworkBoxProbe(
            onBox: (type, box) => boxes[type] = box,
            child: const Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 174,
                height: 248,
                child: OptimizedMediaImage.poster(
                  imagePath: posterUrl,
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
          ),
        ),
      );

      expect(boxes, {ImageType.poster: const Size(174, 248)});
    });

    testWidgets('networkImage with that box equals the provider the tile paints', (tester) async {
      final boxes = <ImageType, Size>{};
      late double dpr;
      await tester.pumpWidget(
        MaterialApp(
          home: ArtworkBoxProbe(
            onBox: (type, box) => boxes[type] = box,
            child: Align(
              alignment: Alignment.topLeft,
              child: Builder(
                builder: (context) {
                  dpr = MediaImageHelper.effectiveDevicePixelRatio(context);
                  return const SizedBox(
                    width: 174,
                    height: 248,
                    child: OptimizedMediaImage.poster(
                      imagePath: posterUrl,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      final painted = tester.widget<Image>(find.byType(Image)).image;
      final box = boxes[ImageType.poster]!;
      final prefetch = OptimizedMediaImage.networkImage(
        client: null,
        imagePath: posterUrl,
        width: box.width,
        height: box.height,
        devicePixelRatio: dpr,
      );

      // Equal providers share one decoded-image cache entry; equal inner providers share one
      // disk-cache file.
      expect(prefetch!.provider, painted);
      final inner = (prefetch.provider as ResizeImage).imageProvider as CachedNetworkImageProvider;
      final paintedInner = (painted as ResizeImage).imageProvider as CachedNetworkImageProvider;
      expect(inner.cacheKey, paintedInner.cacheKey);
      expect(inner.url, paintedInner.url);
    });

    test('networkImage returns null when there is nothing to fetch', () {
      expect(
        OptimizedMediaImage.networkImage(client: null, imagePath: '', width: 100, height: 150, devicePixelRatio: 1),
        isNull,
      );
    });
  });
}
