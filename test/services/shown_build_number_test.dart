import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/main.dart';

void main() {
  test('Windows reports no build number, so the embedded one is shown', () {
    expect(shownBuildNumber('', embedded: 448), '448');
  });

  test("a platform's own number is kept: Android's says which kind of APK it is", () {
    expect(shownBuildNumber('2448', embedded: 448), '2448');
  });

  test('empty when neither is known (a build made without the number)', () {
    expect(shownBuildNumber('', embedded: 0), '');
  });
}
