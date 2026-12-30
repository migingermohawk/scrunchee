import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/screens/discover_screen.dart';

void main() {
  test('the desktop hero grows with the window, from 1x at 900 px to 2x', () {
    expect(desktopHeroScale(720), 1.0);
    expect(desktopHeroScale(900), 1.0);
    expect(desktopHeroScale(1080), closeTo(1.2, 0.001));
    expect(desktopHeroScale(1440), closeTo(1.6, 0.001));
    expect(desktopHeroScale(2160), 2.0);
  });
}
