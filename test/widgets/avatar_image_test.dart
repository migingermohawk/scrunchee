import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/avatar_image.dart';

void main() {
  testWidgets('an avatar is decoded at its size on screen, keeping its shape', (tester) async {
    late ImageProvider provider;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2.5),
        child: Builder(
          builder: (context) {
            provider = avatarImageProvider(context, 'https://example.com/a.jpg', diameter: 28);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(provider, isA<ResizeImage>());
    final resize = provider as ResizeImage;
    expect(resize.width, 70);
    expect(resize.height, 70);
    expect(resize.policy, ResizeImagePolicy.fit);
  });
}
