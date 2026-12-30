import 'package:flutter/material.dart';

import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_registry.dart';

/// The row that opens one [SettingsDestination]; its description is the current value where the
/// destination has one (Theme shows "System · Plum · Auto").
class SettingsDestinationTile extends StatelessWidget {
  final SettingsDestination destination;
  final FocusNode? focusNode;

  const SettingsDestinationTile({super.key, required this.destination, this.focusNode});

  @override
  Widget build(BuildContext context) {
    Widget row(BuildContext context) => SettingNavigationTile(
      focusNode: focusNode,
      icon: destination.icon,
      title: destination.title(),
      subtitle: destination.subtitle?.call(context) ?? destination.description(),
      destinationBuilder: destination.builder,
    );
    final listenable = destination.listenable?.call();
    if (listenable == null) return row(context);
    return ListenableBuilder(listenable: listenable, builder: (context, _) => row(context));
  }
}

/// One area's page: its sections, each with a description. Destinations that are not available
/// here are left out, and a section with none left is left out with them.
class SettingsAreaScreen extends StatelessWidget {
  final SettingsAreaDef area;

  const SettingsAreaScreen({super.key, required this.area});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(area.title()),
      description: area.description(),
      children: [
        for (final section in area.sections)
          if (section.destinations.any((d) => d.isAvailable(context)))
            SettingsSection(
              title: section.title(),
              description: section.description(),
              children: [
                for (final d in section.destinations)
                  if (d.isAvailable(context)) SettingsDestinationTile(destination: d),
              ],
            ),
        const SizedBox(height: 24),
      ],
    );
  }
}
