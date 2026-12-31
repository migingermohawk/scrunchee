import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/main.dart' show appBuildNumber;
import 'package:scrunchee/screens/settings/about_screen.dart';
import 'package:scrunchee/theme/mono_theme.dart';

void main() {
  Future<void> pump(WidgetTester tester, {required String platformBuildNumber}) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    PackageInfo.setMockInitialValues(
      appName: 'Scrunchee',
      packageName: 'com.scrunchee',
      version: '1.0.0',
      buildNumber: platformBuildNumber,
      buildSignature: '',
    );
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(theme: monoTheme(dark: true), home: AboutScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  // The embedded number is 0 unless the tests run with --dart-define=APP_BUILD_NUMBER.
  testWidgets('Windows gives no build number, so the embedded one is shown', (tester) async {
    await pump(tester, platformBuildNumber: '');
    final version = appBuildNumber > 0 ? '1.0.0+$appBuildNumber' : '1.0.0';
    expect(find.text(t.about.versionLabel(version: version)), findsOneWidget);
  });

  testWidgets("a platform's own build number is kept", (tester) async {
    await pump(tester, platformBuildNumber: '2448');
    expect(find.text(t.about.versionLabel(version: '1.0.0+2448')), findsOneWidget);
  });
}
