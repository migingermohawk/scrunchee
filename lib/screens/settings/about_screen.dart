import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../main.dart' show shownBuildNumber;
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/centred_sliver.dart';
import '../../widgets/settings_section.dart';
import '../../i18n/strings.g.dart';
import 'licenses_screen.dart';

class AboutScreen extends StatelessWidget {
  // Not const anymore — the instance field below can't be a constant
  // expression (it calls a platform channel), see that field's own doc.
  AboutScreen({super.key});

  // BACKLOG-Y33 follow-up (2026-10-04, real-device report): was
  // `static final` — evaluated exactly once per app PROCESS lifetime, not
  // once per visit to this screen. Android doesn't always fully kill and
  // relaunch the process after an in-app update install (a package replace
  // can leave the existing process warm), so this kept showing the version
  // that was running *before* the update for the rest of that session —
  // "it installs 254 but About still shows 252." A plain instance field
  // re-fetches real platform info every time this screen is navigated to,
  // which is cheap and exactly what "About" should show.
  final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final appName = t.app.title;

    return FutureBuilder<PackageInfo>(
      future: _packageInfoFuture,
      builder: (context, snapshot) {
        final info = snapshot.data;
        // Build number appended so test builds sharing a version name
        // (common mid-development, before a real version bump) are still
        // distinguishable on the About screen — otherwise there was no way
        // to confirm a freshly-installed APK had actually updated (#29).
        final buildNumber = shownBuildNumber(info?.buildNumber ?? '');
        final appVersion = info == null
            ? ''
            : buildNumber.isEmpty
            ? info.version
            : '${info.version}+$buildNumber';
        return FocusedScrollScaffold(
          maxContentWidth: settingsMaxContentWidth,
          title: Text(t.about.title),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // App Icon and Name
                  Center(
                    child: Column(
                      children: [
                        const SizedBox(height: 24),
                        Image.asset('assets/scrunchee.png', width: 80, height: 80),
                        const SizedBox(height: 16),
                        Text(appName, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: .bold)),
                        const SizedBox(height: 8),
                        Text(
                          t.about.versionLabel(version: appVersion),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          t.about.appDescription,
                          style: Theme.of(context).textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 40),

                  // Open Source Licenses
                  SettingsGroup(
                    margin: EdgeInsets.zero,
                    children: [
                      ListTile(
                        leading: const AppIcon(Symbols.description_rounded, fill: 1),
                        title: Text(t.about.openSourceLicenses),
                        subtitle: Text(t.about.viewLicensesDescription),
                        trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const LicensesScreen()));
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // TMDB's terms ask apps that use its data to say so.
                  Text(
                    t.about.tmdbAttribution,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}
