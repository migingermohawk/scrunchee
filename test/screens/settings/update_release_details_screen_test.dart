import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/screens/settings/update_release_details_screen.dart';
import 'package:scrunchee/services/linux_update_installer_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';

// BACKLOG-AB32: these run on a real Linux test host (this suite's own CI/
// dev containers), so Platform.isLinux is true here without any fake —
// exercising the real non-root single-button Install flow.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
    LinuxUpdateInstallerService.debugInstallDirectoryOverride = null;
    LinuxUpdateInstallerService.debugAppImagePathOverride = null;
  });

  tearDown(() {
    LinuxUpdateInstallerService.debugInstallDirectoryOverride = null;
    LinuxUpdateInstallerService.debugAppImagePathOverride = null;
  });

  Map<String, dynamic> updateInfoWithAssets(List<Map<String, dynamic>> assets) => {
    'currentVersion': '1.0.0',
    'latestVersion': '1.2.3',
    'releaseUrl': 'https://example.com/release',
    'releaseName': 'Version 1.2.3',
    'releaseNotes': '',
    'publishedAt': '2026-01-01T00:00:00Z',
    'assets': assets,
  };

  testWidgets('shows a single Install button on Linux when a matching-arch portable .tar.gz is present', (
    tester,
  ) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: UpdateReleaseDetailsScreen(
            updateInfo: updateInfoWithAssets([
              {'name': 'scrunchee-linux-x64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/x64.tar.gz', 'size': 1},
              {
                'name': 'scrunchee-linux-x64-1.2.3.tar.gz.sha256',
                'downloadUrl': 'https://example.com/x64.tar.gz.sha256',
                'size': 1,
              },
              {'name': 'scrunchee-linux-x64-1.2.3.deb', 'downloadUrl': 'https://example.com/x64.deb', 'size': 2},
              {
                'name': 'scrunchee-android-arm64-v8a-1.2.3.apk',
                'downloadUrl': 'https://example.com/app.apk',
                'size': 3,
              },
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.update.install), findsOneWidget);
    expect(find.textContaining('Download ('), findsNothing, reason: 'no multi-format external browser links');
  });

  testWidgets('shows Install button on Linux when running as AppImage with matching-arch .AppImage asset', (
    tester,
  ) async {
    LinuxUpdateInstallerService.debugAppImagePathOverride = '/home/user/scrunchee.AppImage';

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: UpdateReleaseDetailsScreen(
            updateInfo: updateInfoWithAssets([
              {
                'name': 'scrunchee-linux-x64-1.2.3.AppImage',
                'downloadUrl': 'https://example.com/x64.AppImage',
                'size': 1,
              },
              {
                'name': 'scrunchee-linux-x64-1.2.3.AppImage.sha256',
                'downloadUrl': 'https://example.com/x64.AppImage.sha256',
                'size': 1,
              },
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.update.install), findsOneWidget);
  });

  testWidgets('Linux refuses to install a release without a .sha256 checksum', (tester) async {
    final writable = Directory.systemTemp.createTempSync('linux_ui_writable');
    addTearDown(() => writable.deleteSync(recursive: true));
    LinuxUpdateInstallerService.debugInstallDirectoryOverride = writable;

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: UpdateReleaseDetailsScreen(
            updateInfo: updateInfoWithAssets([
              {'name': 'scrunchee-linux-x64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/x64.tar.gz', 'size': 1},
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.update.install));
    await tester.pumpAndSettle();
    expect(find.text(t.update.installerNoChecksum), findsOneWidget);
  });

  testWidgets('Linux tells the user when the install folder is not writable without root', (tester) async {
    final missing = Directory('${Directory.systemTemp.path}/scrunchee_ro_${DateTime.now().microsecondsSinceEpoch}');
    LinuxUpdateInstallerService.debugInstallDirectoryOverride = missing;

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: UpdateReleaseDetailsScreen(
            updateInfo: updateInfoWithAssets([
              {'name': 'scrunchee-linux-x64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/x64.tar.gz', 'size': 1},
              {
                'name': 'scrunchee-linux-x64-1.2.3.tar.gz.sha256',
                'downloadUrl': 'https://example.com/x64.tar.gz.sha256',
                'size': 1,
              },
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.update.install));
    await tester.pumpAndSettle();
    expect(find.text(t.update.linuxNotWritable), findsOneWidget);
  });

  group('CON-01, SEC-05: Windows', () {
    setUp(() => UpdateReleaseDetailsScreen.debugActAsWindows = true);
    tearDown(() => UpdateReleaseDetailsScreen.debugActAsWindows = false);

    testWidgets('a release without a checksum offers Install but refuses to run the installer', (tester) async {
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: UpdateReleaseDetailsScreen(
              updateInfo: updateInfoWithAssets([
                {
                  'name': 'scrunchee-windows-installer-1.2.3.exe',
                  'downloadUrl': 'https://example.com/setup.exe',
                  'size': 1,
                },
              ]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(t.update.downloadInstaller), findsNothing, reason: 'no plain browser link any more');

      await tester.tap(find.text(t.update.install));
      await tester.pumpAndSettle();
      expect(find.text(t.update.installerNoChecksum), findsOneWidget);
    });
  });

  testWidgets('shows no Install button on Linux when the release has no portable Linux .tar.gz asset', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: UpdateReleaseDetailsScreen(
            updateInfo: updateInfoWithAssets([
              {
                'name': 'scrunchee-android-arm64-v8a-1.2.3.apk',
                'downloadUrl': 'https://example.com/app.apk',
                'size': 1,
              },
              {'name': 'scrunchee-linux-x64-1.2.3.deb', 'downloadUrl': 'https://example.com/x64.deb', 'size': 2},
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.update.install), findsNothing);
    expect(find.textContaining('Download ('), findsNothing);
    // Skip/View Release Page are always present regardless of platform.
    expect(find.text(t.update.skipVersion), findsOneWidget);
    expect(find.text(t.update.viewReleasePage), findsOneWidget);
  });

  group('long release notes on a phone', () {
    Widget screen(String notes) => TranslationProvider(
      child: MaterialApp(
        theme: monoTheme(dark: true),
        home: UpdateReleaseDetailsScreen(
          updateInfo: {
            ...updateInfoWithAssets([
              {'name': 'scrunchee-linux-x64-1.2.3.tar.gz', 'downloadUrl': 'https://example.com/x.tar.gz', 'size': 1},
            ]),
            'releaseNotes': notes,
          },
        ),
      ),
    );

    final longNotes = [
      '**Downloads**',
      '### New',
      for (var i = 0; i < 40; i++)
        '- Item number $i, a reasonably long line so that it wraps onto more than one row on a phone screen',
      '**A very long area heading that goes on and on for more than a phone screen is wide, with an icon in front: download**',
    ].join('\n');

    testWidgets('opens at the top, with the release name visible, not scrolled to the buttons', (tester) async {
      tester.view.physicalSize = const Size(1080, 2000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(screen(longNotes));
      await tester.pumpAndSettle();

      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.maxScrollExtent, greaterThan(0), reason: 'the notes are long enough to scroll');
      expect(scrollable.position.pixels, 0, reason: 'the page must open at the top');
      expect(find.text('Version 1.2.3').hitTestable(), findsOneWidget);
    });

    testWidgets('a long heading wraps instead of running off the screen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(screen(longNotes));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull, reason: 'no RenderFlex overflow');
    });
  });
}
